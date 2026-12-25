import 'dart:async';
import 'dart:io';

import 'package:chronotrix/app_controller.dart';
import 'package:chronotrix/data/activity_event.dart';
import 'package:chronotrix/data/event_db.dart';
import 'package:chronotrix/data/settings_store.dart';
import 'package:chronotrix/notify/status_bridge.dart';
import 'package:chronotrix/sync/me_api.dart';
import 'package:chronotrix/sync/sync_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemorySettings extends SettingsStore {
  _MemorySettings(this.value);

  final AppSettings value;

  @override
  Future<AppSettings> read() async => value;
}

class _SlowApi extends MeApi {
  _SlowApi(this.gate);

  final Completer<void> gate;
  var calls = 0;

  @override
  Future<UploadResult> upload(
    AppSettings settings,
    List<ActivityEvent> events,
  ) async {
    calls += 1;
    await gate.future;
    return UploadResult.accepted(events.map((event) => event.id).toList());
  }
}

void main() {
  late EventDb database;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final directory = await getDatabasesPath();
    for (final name in [
      EventDb.fileName,
      '${EventDb.fileName}-wal',
      '${EventDb.fileName}-shm',
    ]) {
      final file = File(p.join(directory, name));
      if (file.existsSync()) file.deleteSync();
    }
    database = await EventDb.open();
  });

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(StatusBridge.channelName),
          (call) async => null,
        );
  });

  test('a switch returns while the upload is still in flight', () async {
    await database.insertLocal('work');
    final gate = Completer<void>();
    final api = _SlowApi(gate);
    final settings = _MemorySettings(
      const AppSettings(baseUrl: 'https://example.com', apiKey: 'secret-key'),
    );
    final controller = AppController(
      database: database,
      settingsStore: settings,
      sync: SyncService(
        database: database,
        settings: settings,
        api: api,
        looksOnline: () async => true,
        scheduleRetry: () async {},
      ),
    );
    await controller.reloadFromPhone();

    final started = DateTime.now();
    await controller.switchTo('studying', source: 'dial');
    final elapsed = DateTime.now().difference(started);

    expect(elapsed, lessThan(const Duration(seconds: 1)));
    expect(controller.current?.state, 'studying');
    expect(await database.pendingCount(), greaterThan(0));
    expect(gate.isCompleted, isFalse);

    // The upload starts after the switch returns. Give it a moment to
    // reach the server call, then let that call finish.
    for (var i = 0; i < 40 && api.calls == 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    expect(api.calls, 1);
    expect(gate.isCompleted, isFalse);

    gate.complete();
    for (var i = 0; i < 40 && await database.pendingCount() > 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    expect(await database.pendingCount(), 0);
    controller.dispose();
  });
}
