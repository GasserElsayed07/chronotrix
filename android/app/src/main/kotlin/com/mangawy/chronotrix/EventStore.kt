package com.mangawy.chronotrix

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import java.time.Instant
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.UUID

/**
 * Writes one row into the same SQLite file Flutter uses.
 *
 * This exists so the Free button still works after the Flutter screen has
 * been swiped away. Flutter normally does the writing. This class only runs
 * for that button.
 *
 * The file name, table, and columns must match lib/data/event_db.dart.
 * Timestamps use 3 millisecond digits, same as formatTimestamp() in Dart,
 * so the two writers sort the same way.
 */
object EventStore {
    const val DATABASE_NAME = "chronotrix.db"

    private val timestampFormat =
        DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'")
            .withZone(ZoneOffset.UTC)

    data class Latest(
        val state: String,
        val timestamp: String,
        val sinceMs: Long,
        val detail: String? = null,
    )

    /** Inserts [state] unless the newest row is already that state. */
    fun record(context: Context, state: String): Latest {
        val now = Instant.now()
        val stamp = timestampFormat.format(now)
        val database = open(context)
        try {
            val current = latest(database)
            if (current != null && current.state == state) return current
            val values =
                ContentValues().apply {
                    put("id", UUID.randomUUID().toString())
                    put("state", state)
                    put("timestamp", stamp)
                    put("synced", 0)
                    put("created_at", stamp)
                }
            database.insert("events", null, values)
            return Latest(state, stamp, now.toEpochMilli())
        } finally {
            database.close()
        }
    }

    fun pendingCount(context: Context): Int {
        val database = open(context)
        try {
            database.rawQuery(
                "SELECT COUNT(*) FROM events WHERE synced = 0",
                null,
            ).use { cursor ->
                return if (cursor.moveToFirst()) cursor.getInt(0) else 0
            }
        } finally {
            database.close()
        }
    }

    fun latest(context: Context): Latest? {
        val database = open(context)
        try {
            return latest(database)
        } finally {
            database.close()
        }
    }

    private fun latest(database: SQLiteDatabase): Latest? {
        database.rawQuery(
            "SELECT state, timestamp, detail FROM events ORDER BY timestamp DESC LIMIT 1",
            null,
        ).use { cursor ->
            if (!cursor.moveToFirst()) return null
            val state = cursor.getString(0)
            val timestamp = cursor.getString(1)
            val detail =
                if (cursor.columnCount > 2 && !cursor.isNull(2)) {
                    cursor.getString(2)
                } else {
                    null
                }
            val sinceMs = Instant.parse(timestamp).toEpochMilli()
            return Latest(state, timestamp, sinceMs, detail)
        }
    }

    private fun open(context: Context): SQLiteDatabase {
        val file = context.getDatabasePath(DATABASE_NAME)
        file.parentFile?.mkdirs()
        val database = SQLiteDatabase.openOrCreateDatabase(file, null)
        // WAL lets Flutter and this Free-button writer use the file together.
        // PRAGMA journal_mode returns a row, so execSQL crashes on Android.
        database.enableWriteAheadLogging()
        database.execSQL(
            """
            CREATE TABLE IF NOT EXISTS events (
              id TEXT PRIMARY KEY,
              state TEXT NOT NULL,
              timestamp TEXT NOT NULL,
              synced INTEGER NOT NULL,
              created_at TEXT NOT NULL,
              detail TEXT
            )
            """.trimIndent(),
        )
        // An older install created this table before Other existed.
        database.rawQuery("PRAGMA table_info(events)", null).use { cursor ->
            var hasDetail = false
            val nameIndex = cursor.getColumnIndex("name")
            while (cursor.moveToNext()) {
                if (cursor.getString(nameIndex) == "detail") hasDetail = true
            }
            if (!hasDetail) {
                database.execSQL("ALTER TABLE events ADD COLUMN detail TEXT")
            }
        }
        return database
    }
}
