import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../time_format.dart';
import 'activity_event.dart';

/// The phone's source of truth.
///
/// The notification and the screen both read this table. A tap writes here
/// first and returns. The network is a later copy, not the thing the UI waits on.
///
/// Kotlin writes the same file when the Free notification button is tapped
/// while Flutter is closed. The file name and the columns below must stay
/// identical to `EventStore.kt`.
class EventDb {
  EventDb._();

  static const fileName = 'chronotrix.db';
  static const table = 'events';

  static const createTableSql = '''
CREATE TABLE IF NOT EXISTS events (
  id TEXT PRIMARY KEY,
  state TEXT NOT NULL,
  timestamp TEXT NOT NULL,
  synced INTEGER NOT NULL,
  created_at TEXT NOT NULL
)
''';

  static EventDb? _instance;
  Database? _db;

  static Future<EventDb> open() async {
    final existing = _instance;
    if (existing != null) return existing;
    final created = EventDb._();
    final path = p.join(await getDatabasesPath(), fileName);
    created._db = await openDatabase(
      path,
      version: 1,
      onConfigure: (db) async {
        // Lets Kotlin insert a row while this connection is open.
        await db.execute('PRAGMA journal_mode=WAL');
      },
      onCreate: (db, version) async {
        await db.execute(createTableSql);
      },
    );
    _instance = created;
    return created;
  }

  Database get _database {
    final db = _db;
    if (db == null) {
      throw StateError('EventDb.open() was not called.');
    }
    return db;
  }

  Future<ActivityEvent?> latest() async {
    final rows = await _database.query(
      table,
      orderBy: 'timestamp DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  Future<List<ActivityEvent>> recent({int limit = 10}) async {
    final rows = await _database.query(
      table,
      orderBy: 'timestamp DESC',
      limit: limit,
    );
    return rows.map(_fromRow).toList();
  }

  /// Oldest unsynced event first, which is the order the server should apply.
  Future<List<ActivityEvent>> unsynced() async {
    final rows = await _database.query(
      table,
      where: 'synced = 0',
      orderBy: 'timestamp ASC',
    );
    return rows.map(_fromRow).toList();
  }

  Future<int> pendingCount() async {
    final rows = await _database.rawQuery(
      'SELECT COUNT(*) AS count FROM $table WHERE synced = 0',
    );
    return (rows.first['count'] as int?) ?? 0;
  }

  /// Records a switch that happened on this phone. [synced] stays false.
  Future<ActivityEvent> insertLocal(String state, {DateTime? at}) async {
    final now = at ?? DateTime.now();
    final stamp = formatTimestamp(now);
    final event = ActivityEvent(
      id: const Uuid().v4(),
      state: state,
      timestamp: stamp,
      synced: false,
      createdAt: stamp,
    );
    await _insert(event);
    return event;
  }

  /// Records a switch we learned from the server. Already synced, so we
  /// never upload it back. The id is derived from the server time, so asking
  /// twice does not create two rows.
  Future<void> insertFromServer({
    required String state,
    required String timestamp,
  }) async {
    final event = ActivityEvent(
      id: 'server:$timestamp:$state',
      state: state,
      timestamp: timestamp,
      synced: true,
      createdAt: formatTimestamp(DateTime.now()),
    );
    await _insert(event, ignoreIfExists: true);
  }

  Future<void> markSynced(List<String> ids) async {
    if (ids.isEmpty) return;
    final batch = _database.batch();
    for (final id in ids) {
      batch.update(table, {'synced': 1}, where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
  }

  Future<void> _insert(
    ActivityEvent event, {
    bool ignoreIfExists = false,
  }) async {
    await _database.insert(
      table,
      {
        'id': event.id,
        'state': event.state,
        'timestamp': event.timestamp,
        'synced': event.synced ? 1 : 0,
        'created_at': event.createdAt,
      },
      conflictAlgorithm: ignoreIfExists
          ? ConflictAlgorithm.ignore
          : ConflictAlgorithm.abort,
    );
  }

  static ActivityEvent _fromRow(Map<String, Object?> row) {
    return ActivityEvent(
      id: row['id']! as String,
      state: row['state']! as String,
      timestamp: row['timestamp']! as String,
      synced: (row['synced'] as int) == 1,
      createdAt: row['created_at']! as String,
    );
  }
}
