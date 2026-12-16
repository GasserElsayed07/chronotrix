import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// A short log the home screen shows.
///
/// Kotlin writes the same file (`databases/sync.log`) when Android itself
/// notices the network or the Free button. Keep the line shape
/// `HH:mm:ss  source  message` identical to `SyncLog.kt`.
class SyncLog {
  SyncLog({this.directory});

  /// When null, the file lives next to `chronotrix.db`.
  final String? directory;

  static const fileName = 'sync.log';
  static const maxLines = 30;

  /// One writer at a time inside this isolate. The file lock covers Kotlin.
  static Future<void> _queue = Future<void>.value();

  static String formatLine(DateTime time, String source, String message) {
    String two(int value) => value.toString().padLeft(2, '0');
    final local = time.toLocal();
    final clean = message.replaceAll('\n', ' ').trim();
    return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}  $source  $clean';
  }

  Future<void> add(String source, String message) async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      await _append(file, formatLine(DateTime.now(), source, message));
    } catch (_) {
      // The log is for the phone screen. A failure must not block the upload.
    }
  }

  Future<List<String>> read() {
    final run = _queue.then((_) async {
      try {
        final file = await _file();
        if (!file.existsSync()) return const <String>[];
        return await _readLines(file);
      } catch (_) {
        return const <String>[];
      }
    });
    _queue = run.then((_) {});
    return run;
  }

  Future<File> _file() async {
    final dir = directory ?? await getDatabasesPath();
    return File(p.join(dir, fileName));
  }

  static Future<void> _append(File file, String line) {
    final run = _queue.then((_) => _appendLocked(file, line));
    _queue = run.catchError((Object _) {});
    return run;
  }

  static Future<void> _appendLocked(File file, String line) async {
    final lock = await _lock(file);
    try {
      final existing = file.existsSync() ? await file.readAsString() : '';
      final lines = [
        ...existing
            .split('\n')
            .map((row) => row.trim())
            .where((row) => row.isNotEmpty),
        line,
      ];
      final tail = lines.length > maxLines
          ? lines.sublist(lines.length - maxLines)
          : lines;
      await file.writeAsString('${tail.join('\n')}\n');
    } finally {
      await _unlock(lock);
    }
  }

  static Future<List<String>> _readLines(File file) async {
    final lock = await _lock(file);
    try {
      if (!file.existsSync()) return const [];
      final text = await file.readAsString();
      return text
          .split('\n')
          .map((row) => row.trim())
          .where((row) => row.isNotEmpty)
          .toList();
    } finally {
      await _unlock(lock);
    }
  }

  /// Exclusive lock shared with `SyncLog.kt`. Append mode cannot rewrite
  /// the log itself, so the lock lives in a side file.
  static Future<RandomAccessFile> _lock(File file) async {
    final lockFile = File('${file.path}.lock');
    if (!lockFile.existsSync()) {
      await lockFile.create(recursive: true);
    }
    final handle = await lockFile.open(mode: FileMode.append);
    await handle.lock(FileLock.blockingExclusive);
    return handle;
  }

  static Future<void> _unlock(RandomAccessFile handle) async {
    try {
      await handle.unlock();
    } catch (_) {
      // Closing still releases the lock if unlock already failed.
    }
    await handle.close();
  }
}
