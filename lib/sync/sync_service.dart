import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:workmanager/workmanager.dart';

import '../data/activity_event.dart';
import '../data/event_db.dart';
import '../data/settings_store.dart';
import '../notify/status_bridge.dart';
import 'me_api.dart';

/// Copies unsynced rows to Mind Extension, then refreshes the notification.
///
/// Called from three places, all of which end up here:
/// 1. The screen, right after a tap.
/// 2. The headless Dart entry (`backgroundSync` in main.dart) after the
///    Free button runs while the screen is closed.
/// 3. WorkManager, which retries later if the phone was offline.
///
/// A failure never throws to the notification. The row simply stays unsynced.
class SyncService {
  SyncService({
    this.database,
    SettingsStore? settings,
    MeApi? api,
    StatusBridge? bridge,
    Connectivity? connectivity,
  }) : _settingsStore = settings ?? SettingsStore(),
       _api = api ?? MeApi(),
       _bridge = bridge ?? StatusBridge(),
       _connectivity = connectivity ?? Connectivity();

  final EventDb? database;
  final SettingsStore _settingsStore;
  final MeApi _api;
  final StatusBridge _bridge;
  final Connectivity _connectivity;

  static const taskName = 'sync';
  static const uniqueName = 'chronotrix-sync';

  Future<EventDb> _db() async => database ?? await EventDb.open();

  Future<SyncResult> flush() async {
    final db = await _db();
    final settings = await _settingsStore.read();
    final waiting = await db.unsynced();

    if (waiting.isEmpty) {
      await _refreshNotification(db);
      return SyncResult.nothingToDo;
    }
    if (!settings.isComplete) {
      await _refreshNotification(db);
      return SyncResult.notConfigured;
    }
    if (!await _looksOnline()) {
      await scheduleRetry();
      await _refreshNotification(db);
      return SyncResult.queued;
    }

    final upload = await _tryUpload(settings, waiting);
    if (upload.ok) {
      await db.markSynced(upload.acceptedIds!);
      await _refreshNotification(db);
      return SyncResult.synced;
    }
    if (upload.shouldRetry) {
      await scheduleRetry();
      await _refreshNotification(db);
      return SyncResult.queued;
    }
    await _refreshNotification(db);
    return SyncResult.rejected;
  }

  /// Pulls the server state when the phone has nothing waiting.
  ///
  /// This is how a switch made on the website shows up on the phone.
  /// If the phone still has unsynced taps, those win and we do not pull.
  Future<void> pullIfCaughtUp() async {
    final db = await _db();
    if (await db.pendingCount() > 0) return;
    final settings = await _settingsStore.read();
    if (!settings.isComplete || !await _looksOnline()) return;

    final StatusPull pull;
    try {
      pull = await _api.fetchStatus(settings);
    } catch (_) {
      return;
    }
    final state = pull.state;
    final since = pull.since;
    if (state == null || since == null) return;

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

    await db.insertFromServer(state: state, timestamp: since);
    await _refreshNotification(db);
  }

  Future<UploadResult> _tryUpload(
    AppSettings settings,
    List<ActivityEvent> waiting,
  ) async {
    try {
      return await _api.upload(settings, waiting);
    } catch (_) {
      return UploadResult.failed(0);
    }
  }

  Future<bool> _looksOnline() async {
    try {
      final results = await _connectivity.checkConnectivity();
      return results.any((result) => result != ConnectivityResult.none);
    } catch (_) {
      // If we can't tell, try the request. A failure just stays queued.
      return true;
    }
  }

  Future<void> _refreshNotification(EventDb db) async {
    final latest = await db.latest();
    final pending = await db.pendingCount();
    try {
      await _bridge.push(
        StatusSnapshot.fromCurrent(
          state: latest?.state,
          since: latest?.time,
          pending: pending,
        ),
      );
    } catch (_) {
      // The notification bridge only exists on Android. Tests can skip it.
    }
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
