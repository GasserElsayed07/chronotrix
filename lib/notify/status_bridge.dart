import 'package:flutter/services.dart';

import '../states.dart';

/// Talks to the Android code that owns the sticky notification.
///
/// Flutter does not draw that notification. Android does, so it can keep
/// updating after this UI is gone. We only tell Android what the current
/// state is. Android turns that into the text `Studying · 23m`.
class StatusBridge {
  StatusBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'com.mangawy.chronotrix/status';

  final MethodChannel _channel;

  /// [onReload] runs when Android inserted a row itself (the Free button).
  /// [onOpenPicker] runs when the notification's Switch button is tapped.
  void listen({
    required Future<void> Function(String source) onReload,
    required void Function() onOpenPicker,
    required void Function() onOpenOmnitrix,
  }) {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'reload':
          final source = call.arguments is String
              ? call.arguments as String
              : 'phone';
          await onReload(source);
        case 'openPicker':
          onOpenPicker();
        case 'openOmnitrix':
          onOpenOmnitrix();
        case 'sync':
          // Used by the headless engine, not the visible app.
          await onReload('phone');
      }
    });
  }

  Future<void> push(StatusSnapshot snapshot) async {
    final payload = <String, Object>{
      'state': snapshot.state,
      'label': snapshot.label,
      'sinceMs': snapshot.sinceMs,
      'pending': snapshot.pending,
      'icon': snapshot.icon,
    };
    final enabled = snapshot.enabled;
    if (enabled != null) payload['enabled'] = enabled;
    await _channel.invokeMethod('update', payload);
  }

  Future<void> stop() => _channel.invokeMethod('stop');

  /// True once, if this launch came from the notification's Switch button.
  Future<bool> consumeOpenPicker() async {
    final value = await _channel.invokeMethod<bool>('consumeOpenPicker');
    return value ?? false;
  }

  Future<bool> notificationPreference() async {
    final value = await _channel.invokeMethod<bool>('notificationEnabled');
    return value ?? true;
  }

  Future<bool> notificationsGranted() async {
    final value = await _channel.invokeMethod<bool>('notificationsGranted');
    return value ?? false;
  }

  Future<bool> requestNotifications() async {
    final value = await _channel.invokeMethod<bool>('requestNotifications');
    return value ?? false;
  }

  Future<bool> ignoringBatteryOptimizations() async {
    final value = await _channel.invokeMethod<bool>(
      'ignoringBatteryOptimizations',
    );
    return value ?? false;
  }

  Future<void> requestIgnoreBatteryOptimizations() {
    return _channel.invokeMethod('requestIgnoreBatteryOptimizations');
  }

  Future<bool> consumeOpenOmnitrix() async {
    final value = await _channel.invokeMethod<bool>('consumeOpenOmnitrix');
    return value ?? false;
  }

  Future<bool> bubbleEnabled() async {
    final value = await _channel.invokeMethod<bool>('bubbleEnabled');
    return value ?? false;
  }

  Future<bool> canDrawOverlays() async {
    final value = await _channel.invokeMethod<bool>('canDrawOverlays');
    return value ?? false;
  }

  Future<void> requestOverlayPermission() {
    return _channel.invokeMethod('requestOverlayPermission');
  }

  /// Shows or hides the floating watch. Returns false when Android still
  /// needs the "display over other apps" permission.
  Future<bool> setBubble(bool enabled) async {
    final value = await _channel.invokeMethod<bool>('setBubble', enabled);
    return value ?? false;
  }

  Future<void> moveToBack() {
    return _channel.invokeMethod('moveToBack');
  }

  /// Closes the see-through dial the bubble opened.
  Future<void> closeDial() async {
    try {
      await _channel.invokeMethod('closeDial');
    } catch (_) {
      // The dial's window is already gone.
    }
  }
}

/// What the notification should say, computed from the local database.
class StatusSnapshot {
  const StatusSnapshot({
    required this.state,
    required this.label,
    required this.sinceMs,
    required this.pending,
    this.icon = 0,
    this.enabled,
  });

  final String state;
  final String label;
  final int sinceMs;
  final int pending;

  /// Material icon code point for a custom Other state. 0 means use the slug.
  final int icon;

  /// Null leaves the Android on/off switch alone. Sync uses that so a
  /// background upload cannot turn the notification back on.
  final bool? enabled;

  static StatusSnapshot fromCurrent({
    required String? state,
    required DateTime? since,
    required int pending,
    String? detail,
    int? icon,
    bool? enabled,
  }) {
    final slug = state ?? 'free';
    return StatusSnapshot(
      state: slug,
      label: ActivityStates.displayLabel(slug, detail),
      sinceMs: since?.millisecondsSinceEpoch ?? 0,
      pending: pending,
      icon: icon ?? 0,
      enabled: enabled,
    );
  }
}
