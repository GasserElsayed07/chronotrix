import 'dart:io';

import 'package:chronotrix/sync/sync_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a sync line is local time, source, then message', () {
    final line = SyncLog.formatLine(
      DateTime.utc(2026, 12, 16, 10, 5, 9),
      'dial',
      'Uploaded 1.',
    );

    final local = DateTime.utc(2026, 12, 16, 10, 5, 9).toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    expect(
      line,
      '${two(local.hour)}:${two(local.minute)}:${two(local.second)}  dial  Uploaded 1.',
    );
  });

  test('the log keeps the newest 30 lines', () async {
    final directory = await Directory.systemTemp.createTemp('chronotrix-log');
    addTearDown(() => directory.delete(recursive: true));
    final log = SyncLog(directory: directory.path);

    for (var i = 0; i < 35; i++) {
      await log.add('tap', 'line $i');
    }

    final lines = await log.read();
    expect(lines, hasLength(SyncLog.maxLines));
    expect(lines.first, endsWith('line 5'));
    expect(lines.last, endsWith('line 34'));
  });
}
