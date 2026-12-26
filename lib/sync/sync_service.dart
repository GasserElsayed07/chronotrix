import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:workmanager/workmanager.dart';

import '../data/activity_event.dart';
import '../data/event_db.dart';
import '../data/settings_store.dart';
import '../notify/status_bridge.dart';
import 'me_api.dart';
import 'sync_log.dart';

/// Copies unsynced rows to Mind Extension, then refreshes the notification.
///
/// Called from:
/// 1. The screen, right after a tap, and again when the app comes forward.
/// 2. The dial, as soon as the switch is saved. Closing the dial does not
///    wait for that upload. If the window is gone first, Android uploads
///    whatever is still pending.
/// 3. The headless Dart entry (`backgroundSync` in main.dart) when the
///    screen is not in front. Android starts that when the network comes
///    back, when the dial closes, and after the Free button.
/// 4. WorkManager, which retries later if the upload itself failed.
///
/// A connectivity reading of "offline" does not skip the upload. That
/// reading is often wrong while the phone can still reach the server, and
/// skipping it left the row pending until the app was opened.
///
/// A failure never throws to the notification. The row simply stays unsynced.
class SyncService {
  SyncService({
    this.database,
    SettingsStore? settings,
    MeApi? api,
    StatusBridge? bridge,
    Connectivity? connectivity,
    SyncLog? log,
    this.looksOnline,
    Future<void> Function()? scheduleRetry,
  }) : _settingsStore = settings ?? SettingsStore(),
       _api = api ?? MeApi(),
       _bridge = bridge ?? StatusBridge(),
       _connectivity = connectivity ?? Connectivity(),
       _log = log ?? SyncLog(),
       _scheduleRetry = scheduleRetry ?? SyncService.scheduleRetry;

  final EventDb? database;
  final SettingsStore _settingsStore;
  final MeApi _api;
  final StatusBridge _bridge;
  final Connectivity _connectivity;
  final SyncLog _log;

  /// Test seam. Null uses the real connectivity plugin.
  final Future<bool> Function()? looksOnline;

  final Future<void> Function() _scheduleRetry;

  static const taskName = 'sync';
  static const uniqueName = 'chronotrix-sync';

  Future<EventDb> _db() async => database ?? await EventDb.open();

  Future<SyncResult> flush({String source = 'sync'}) async {
    try {
      return await _flush(source);
    } catch (error) {
      await _log.add(source, 'Sync stopped (${_safeError(error)}).');
      await _queueRetry(source);
      return SyncResult.queued;
    }
  }

  Future<SyncResult> _flush(String source) async {
    final db = await _db();
    final settings = await _settingsStore.read();
    final waiting = await db.unsynced();

    if (waiting.isEmpty) {
      await _refreshNotification(db);
      return SyncResult.nothingToDo;
    }
    if (!settings.isComplete) {
      await _log.add(
        source,
        'Not uploaded. Server settings are missing. ${waiting.length} waiting.',
      );
      await _refreshNotification(db);
      return SyncResult.notConfigured;
    }

    final link = await _linkLabel();
    await _log.add(
      source,
      'Trying upload. ${waiting.length} waiting. Link check: $link.',
    );

    final upload = await _tryUpload(settings, waiting);
    if (upload.ok) {
      await db.markSynced(upload.acceptedIds!);
      final note = upload.note;
      await _log.add(
        source,
        note == null
            ? 'Uploaded ${upload.acceptedIds!.length}.'
            : 'Uploaded ${upload.acceptedIds!.length}. $note',
      );
      await _refreshNotification(db);
      return SyncResult.synced;
    }

    final why = upload.note ?? 'status ${upload.statusCode}';
    if (upload.shouldRetry) {
      await _log.add(
        source,
        'Upload failed ($why). ${waiting.length} still waiting.',
      );
      await _queueRetry(source);
      await _refreshNotification(db);
      return SyncResult.queued;
    }
    await _log.add(
      source,
      'Server rejected the upload ($why). ${waiting.length} still waiting.',
    );
    await _refreshNotification(db);
    return SyncResult.rejected;
  }

  /// Pulls the server state when the phone has nothing waiting.
  ///
  /// This is how a switch made on the website shows up on the phone.
  /// If the phone still has unsynced taps, those win and we do not pull.
  Future<void> pullIfCaughtUp({String source = 'open'}) async {
    final db = await _db();
    if (await db.pendingCount() > 0) return;
    final settings = await _settingsStore.read();
    if (!settings.isComplete) return;

    final link = await _linkLabel();
    final StatusPull pull;
    try {
      pull = await _api.fetchStatus(settings);
    } catch (error) {
      if (link != 'offline') {
        await _log.add(
          source,
          'Could not pull server state (${_safeError(error)}).',
        );
      }
      return;
    }
    final state = pull.state;
    final since = pull.since;
    if (state == null || since == null) {
      if (link != 'offline' &&
          pull.statusCode != null &&
          pull.statusCode != 200) {
        await _log.add(
          source,
          'Could not pull server state (status ${pull.statusCode}).',
        );
      }
      return;
    }

    DateTime serverSince;
    try {
      serverSince = DateTime.parse(since);
    } catch (_) {
      return;
    }
    final skew = serverSince.difference(DateTime.now());
    if (skew > const Duration(minutes: 5)) return;

    final local = await db.latest();
    if (local != null && !serverSince.isAfter(local.time)) return;

    await db.insertFromServer(
      state: state,
      timestamp: since,
      detail: pull.detail,
    );
    await _log.add(source, 'Pulled server state.');
    await _refreshNotification(db);
  }

  Future<UploadResult> _tryUpload(
    AppSettings settings,
    List<ActivityEvent> waiting,
  ) async {
    try {
      return await _api.upload(settings, waiting);
    } catch (error) {
      return UploadResult.failed(0, note: _safeError(error));
    }
  }

  /// A label for the log. Never decides whether to upload.
  Future<String> _linkLabel() async {
    final override = looksOnline;
    if (override != null) {
      return await override() ? 'up' : 'offline';
    }
    try {
      final results = await _connectivity.checkConnectivity();
      if (results.isEmpty) return 'unknown';
      final names = results.map((result) => result.name).toSet();
      final online = names.where((name) => name != 'none').toList();
      if (online.isEmpty) return 'offline';
      return online.join(', ');
    } catch (error) {
      return 'unknown (${error.runtimeType})';
    }
  }

  Future<void> _queueRetry(String source) async {
    try {
      await _scheduleRetry();
      await _log.add(source, 'Will retry when internet is back.');
    } catch (error) {
      await _log.add(
        source,
        'Could not schedule a retry (${error.runtimeType}).',
      );
    }
  }

  Future<void> _refreshNotification(EventDb db) async {
    final latest = await db.latest();
    final pending = await db.pendingCount();
    try {
      await _bridge.push(
        StatusSnapshot.fromCurrent(
          state: latest?.state,
          detail: latest?.detail,
          icon: latest?.detail == null
              ? null
              : (await db.customByTitle(latest!.detail!))?.icon,
          since: latest?.time,
          pending: pending,
        ),
      );
    } catch (_) {
      // The notification bridge only exists on Android. Tests can skip it.
    }
  }

  static String _safeError(Object error) {
    final type = error.runtimeType.toString();
    final text = error
        .toString()
        .replaceAll(RegExp(r'https?://\S+'), 'server')
        .replaceAll('\n', ' ')
        .trim();
    if (text.isEmpty || text == type) return type;
    final trimmed = text.length > 120 ? '${text.substring(0, 120)}…' : text;
    return '$type: $trimmed';
  }

  static Future<void> scheduleRetry() {
    return Workmanager().registerOneOffTask(
      uniqueName,
      taskName,
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingWorkPolicy.keep,
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(seconds: 30),
    );
  }
}

enum SyncResult { synced, nothingToDo, notConfigured, queued, rejected }
