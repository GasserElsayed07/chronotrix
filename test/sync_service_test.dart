import 'dart:io';

import 'package:chronotrix/data/activity_event.dart';
import 'package:chronotrix/data/event_db.dart';
import 'package:chronotrix/data/settings_store.dart';
import 'package:chronotrix/notify/status_bridge.dart';
import 'package:chronotrix/sync/me_api.dart';
import 'package:chronotrix/sync/sync_log.dart';
import 'package:chronotrix/sync/sync_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Settings without the encrypted-storage plugin.
class _MemorySettings extends SettingsStore {
  _MemorySettings(this.value);

  final AppSettings value;

  @override
  Future<AppSettings> read() async => value;
}

class _FakeApi extends MeApi {
  _FakeApi(this.onUpload);

  final Future<UploadResult> Function(List<ActivityEvent> events) onUpload;
  int calls = 0;

  @override
  Future<UploadResult> upload(
    AppSettings settings,
    List<ActivityEvent> events,
  ) {
    calls += 1;
    return onUpload(events);
  }
}

void main() {
  late EventDb database;
  late Directory logDirectory;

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
    logDirectory = await Directory.systemTemp.createTemp('chronotrix-sync');
  });

  tearDownAll(() async {
    if (logDirectory.existsSync()) {
      await logDirectory.delete(recursive: true);
    }
  });

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(StatusBridge.channelName),
          (call) async => null,
        );
  });

  test('an offline link check still uploads', () async {
    final event = await database.insertLocal('studying');
    final api = _FakeApi(
      (events) async => UploadResult.accepted(
        events.map((event) => event.id).toList(),
        note: 'Server answered 200 on sync.',
      ),
    );
    var retries = 0;
    final log = SyncLog(directory: logDirectory.path);
    final service = SyncService(
      database: database,
      settings: _MemorySettings(
        const AppSettings(baseUrl: 'https://example.com', apiKey: 'secret-key'),
      ),
      api: api,
      log: log,
      looksOnline: () async => false,
      scheduleRetry: () async {
        retries += 1;
      },
    );

    final result = await service.flush(source: 'dial');

    expect(result, SyncResult.synced);
    expect(api.calls, 1);
    expect(retries, 0);
    expect(
      await database.unsynced(),
      isNot(contains(predicate((ActivityEvent row) => row.id == event.id))),
    );
    final lines = await log.read();
    expect(lines, anyElement(contains('Link check: offline')));
    expect(lines, anyElement(contains('Uploaded 1')));
    expect(lines.join('\n'), isNot(contains('secret-key')));
  });

  test('a failed upload stays pending and asks for a retry', () async {
    final event = await database.insertLocal('sleep');
    final api = _FakeApi(
      (events) async => UploadResult.failed(0, note: 'SocketException'),
    );
    var retries = 0;
    final log = SyncLog(directory: logDirectory.path);
    final service = SyncService(
      database: database,
      settings: _MemorySettings(
        const AppSettings(baseUrl: 'https://example.com', apiKey: 'secret-key'),
      ),
      api: api,
      log: log,
      looksOnline: () async => true,
      scheduleRetry: () async {
        retries += 1;
      },
    );

    final result = await service.flush(source: 'background');

    expect(result, SyncResult.queued);
    expect(api.calls, 1);
    expect(retries, 1);
    expect(
      await database.unsynced(),
      contains(
        predicate((ActivityEvent row) => row.id == event.id && !row.synced),
      ),
    );
    final lines = await log.read();
    expect(
      lines.any((line) => line.contains('Upload failed (SocketException)')),
      isTrue,
    );
    expect(
      lines.any((line) => line.contains('Will retry when internet is back')),
      isTrue,
    );
  });
}
