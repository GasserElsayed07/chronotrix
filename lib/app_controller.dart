import 'dart:async';

import 'package:flutter/foundation.dart';

import 'custom_state.dart';
import 'data/activity_event.dart';
import 'data/event_db.dart';
import 'data/settings_store.dart';
import 'notify/status_bridge.dart';
import 'states.dart';
import 'sync/me_api.dart';
import 'sync/sync_log.dart';
import 'sync/sync_service.dart';

/// The object the screen talks to.
///
/// A widget is the visual part. This class is the behavior: switch state,
/// read the database, ask Android to update the notification, then sync.
/// The screen listens with [addListener] and rebuilds when [notifyListeners]
/// runs.
class AppController extends ChangeNotifier {
  AppController({
    EventDb? database,
    SettingsStore? settingsStore,
    SyncService? sync,
    StatusBridge? bridge,
    MeApi? api,
  }) : _settingsStore = settingsStore ?? SettingsStore(),
       _bridge = bridge ?? StatusBridge(),
       _api = api ?? MeApi() {
    _sync = sync ?? SyncService(database: database, settings: _settingsStore);
  }

  final SettingsStore _settingsStore;
  late final SyncService _sync;
  final StatusBridge _bridge;
  final MeApi _api;

  EventDb? _database;
  Future<void> _writes = Future<void>.value();
  Future<void> _syncs = Future<void>.value();
  bool _closePickerWithApp = false;
  bool _omnitrixOverApps = false;
  bool _bubbleWanted = false;

  bool ready = false;
  bool syncing = false;
  bool notificationEnabled = true;
  bool notificationsGranted = false;
  bool ignoringBatteryOptimizations = false;
  bool bubbleEnabled = false;
  bool overlayGranted = false;
  int pending = 0;
  int pickerRequest = 0;
  int omnitrixRequest = 0;
  String? note;
  AppSettings settings = const AppSettings(baseUrl: '', apiKey: '');
  ActivityEvent? current;
  List<ActivityEvent> recent = const [];
  List<CustomState> customs = const [];
  List<String> syncLog = const [];

  Future<EventDb> _db() async {
    return _database ??= await EventDb.open();
  }

  /// Runs [action] after earlier taps have finished writing.
  /// Two fast taps would otherwise read the current state at the same time.
  Future<void> _write(Future<void> Function() action) {
    final run = _writes.then((_) => action());
    _writes = run.catchError((Object _) {});
    return run;
  }

  /// Called once from the app widget, after the first frame exists.
  Future<void> start() async {
    _bridge.listen(
      onReload: (source) => onNativeChange(source),
      onOpenPicker: openPickerFromNotification,
      onOpenOmnitrix: openOmnitrixFromBubble,
    );
    final openPicker = await _bridge.consumeOpenPicker();
    final openOmnitrix = await _bridge.consumeOpenOmnitrix();
    settings = await _settingsStore.read();
    notificationEnabled = await _bridge.notificationPreference();
    notificationsGranted = await _bridge.notificationsGranted();
    if (!notificationsGranted) {
      notificationsGranted = await _bridge.requestNotifications();
    }
    ignoringBatteryOptimizations = await _bridge.ignoringBatteryOptimizations();
    bubbleEnabled = await _bridge.bubbleEnabled();
    overlayGranted = await _bridge.canDrawOverlays();
    await reloadFromPhone();
    ready = true;
    notifyListeners();
    if (openPicker) openPickerFromNotification();
    if (openOmnitrix) openOmnitrixFromBubble();
    await _sync.pullIfCaughtUp();
    await reloadFromPhone();
    unawaited(flush(interactive: false, source: 'open'));
  }

  /// Android changed something while this screen was in front.
  ///
  /// [source] is who asked: the Free button, the network callback, or the
  /// dial closing. It is only used in the on-phone sync log.
  Future<void> onNativeChange(String source) async {
    await reloadFromPhone();
    await flush(source: source);
  }

  /// Re-reads SQLite. Used after our own taps and after Android inserts one.
  Future<void> reloadFromPhone() async {
    final db = await _db();
    current = await db.latest();
    recent = await db.recent();
    customs = await db.customStates();
    pending = await db.pendingCount();
    syncLog = await SyncLog().read();
    await _pushNotification();
    notifyListeners();
  }

  /// Saves the switch locally and returns as soon as the screen and the
  /// notification show it. Uploading happens after that, and the caller
  /// does not wait for the server. The dial can close while that upload
  /// is still in flight: Android starts a background upload for any row
  /// that is still pending when the dial window goes away.
  Future<void> switchTo(
    String slug, {
    String source = 'tap',
    String? detail,
  }) async {
    var changed = false;
    await _write(() async {
      if (!ActivityStates.isKnown(slug)) return;
      final title = detail?.trim() ?? '';
      // Other is a vessel. A bare Other tap has no title to save.
      if (slug == ActivityStates.other && title.isEmpty) return;
      final sameState = current?.state == slug;
      final sameDetail = (current?.detail ?? '') == title;
      if (sameState && (slug != ActivityStates.other || sameDetail)) return;
      final db = await _db();
      await db.insertLocal(
        slug,
        detail: slug == ActivityStates.other ? title : null,
      );
      await reloadFromPhone();
      changed = true;
    });
    if (changed) unawaited(flush(source: source));
  }

  /// Adds a state to the Other wheel. Returns null when the title is empty
  /// or already on that wheel.
  Future<CustomState?> addCustomState({
    required String title,
    required int icon,
  }) async {
    CustomState? created;
    await _write(() async {
      final db = await _db();
      created = await db.addCustomState(title: title, icon: icon);
      if (created != null) await reloadFromPhone();
    });
    return created;
  }

  CustomState? customFor(String? title) {
    final cleaned = title?.trim().toLowerCase() ?? '';
    if (cleaned.isEmpty) return null;
    for (final state in customs) {
      if (state.title.toLowerCase() == cleaned) return state;
    }
    return null;
  }

  Future<void> flush({bool interactive = false, String source = 'tap'}) {
    final run = _syncs.then((_) async {
      syncing = true;
      if (interactive) notifyListeners();
      await _flushBody(source);
    });
    _syncs = run.catchError((Object _) {});
    return run;
  }

  Future<void> _flushBody(String source) async {
    final result = await _sync.flush(source: source);
    note = _noteFor(result);
    syncing = false;
    await reloadFromPhone();
  }

  Future<String> testConnection(AppSettings candidate) {
    return _api.testConnection(candidate);
  }

  Future<void> saveSettings({
    required String baseUrl,
    required String apiKey,
  }) async {
    settings = AppSettings(
      baseUrl: AppSettings.normalizeBaseUrl(baseUrl),
      apiKey: apiKey.trim(),
    );
    await _settingsStore.write(settings);
    notifyListeners();
    await _sync.pullIfCaughtUp(source: 'settings');
    await flush(interactive: true, source: 'settings');
  }

  Future<void> setNotificationEnabled(bool enabled) async {
    notificationEnabled = enabled;
    if (!enabled && bubbleEnabled) {
      bubbleEnabled = false;
      await _bridge.setBubble(false);
    }
    if (enabled) {
      if (!notificationsGranted) {
        notificationsGranted = await _bridge.requestNotifications();
      }
      await _pushNotification(enabled: true);
    } else {
      await _bridge.stop();
    }
    notifyListeners();
  }

  Future<void> askToIgnoreBatteryOptimizations() async {
    await _bridge.requestIgnoreBatteryOptimizations();
    ignoringBatteryOptimizations = await _bridge.ignoringBatteryOptimizations();
    notifyListeners();
  }

  /// The floating watch needs the notification service, because Android
  /// kills a normal app the moment you leave it.
  Future<void> setBubbleEnabled(bool enabled) async {
    if (!enabled) {
      bubbleEnabled = false;
      _bubbleWanted = false;
      await _bridge.setBubble(false);
      notifyListeners();
      return;
    }
    if (!notificationEnabled) {
      await setNotificationEnabled(true);
    }
    overlayGranted = await _bridge.canDrawOverlays();
    if (!overlayGranted) {
      _bubbleWanted = true;
      bubbleEnabled = false;
      notifyListeners();
      await _bridge.requestOverlayPermission();
      return;
    }
    bubbleEnabled = true;
    await _bridge.setBubble(true);
    notifyListeners();
  }

  /// Called when the user comes back from another screen, including after
  /// the bubble's dial closes. Re-reads the database so a choice made on
  /// that dial shows up here.
  Future<void> onAppResumed() async {
    if (ready) {
      await reloadFromPhone();
      await flush(source: 'resume');
    }
    overlayGranted = await _bridge.canDrawOverlays();
    if (_bubbleWanted && overlayGranted) {
      bubbleEnabled = true;
      await _bridge.setBubble(true);
    } else if (bubbleEnabled && !overlayGranted) {
      bubbleEnabled = false;
      await _bridge.setBubble(false);
    }
    _bubbleWanted = false;
    notifyListeners();
  }

  void openOmnitrixFromBubble() {
    _omnitrixOverApps = true;
    omnitrixRequest += 1;
    notifyListeners();
  }

  void openOmnitrixPreview() {
    _omnitrixOverApps = false;
    omnitrixRequest += 1;
    notifyListeners();
  }

  bool get omnitrixOverApps => _omnitrixOverApps;

  Future<void> leaveToPreviousApp() => _bridge.moveToBack();

  /// Loads just enough to draw the dial. Does not ask for permissions,
  /// because this runs on top of whatever app is already open.
  Future<void> startDial() async {
    _omnitrixOverApps = true;
    await reloadFromPhone();
    ready = true;
    notifyListeners();
  }

  Future<void> closeDial() => _bridge.closeDial();

  void openPickerFromNotification() {
    _closePickerWithApp = true;
    pickerRequest += 1;
    notifyListeners();
  }

  bool get closePickerWithApp => _closePickerWithApp;

  String get pillLabel {
    if (syncing) return 'Syncing';
    if (pending == 1) return '1 pending';
    if (pending > 1) return '$pending pending';
    if (!settings.isComplete) return 'No server';
    return 'Synced';
  }

  Future<void> _pushNotification({bool? enabled}) async {
    try {
      await _bridge.push(
        StatusSnapshot.fromCurrent(
          state: current?.state,
          detail: current?.detail,
          icon: customFor(current?.detail)?.icon,
          since: current?.time,
          pending: pending,
          enabled: enabled,
        ),
      );
    } catch (_) {
      // Opening the app on a platform without the Android channel.
    }
  }

  String? _noteFor(SyncResult result) {
    switch (result) {
      case SyncResult.synced:
      case SyncResult.nothingToDo:
        return null;
      case SyncResult.notConfigured:
        return pending == 0 ? null : 'Add the server in settings to sync.';
      case SyncResult.queued:
        return 'Saved on the phone. Will sync when online.';
      case SyncResult.rejected:
        return 'The API key was rejected.';
    }
  }
}
