package com.mangawy.chronotrix

import android.content.Context

/**
 * The small set of facts the notification can draw without starting Flutter:
 * which state, when it started, how many rows are still waiting to upload,
 * and whether the user wants the notification at all.
 *
 * Nothing secret lives here. The API key stays in Flutter secure storage.
 */
object StatusPrefs {
    private const val FILE = "chronotrix_status"
    private const val ENABLED = "enabled"
    private const val STATE = "state"
    private const val LABEL = "label"
    private const val SINCE_MS = "since_ms"
    private const val PENDING = "pending"
    private const val ICON = "icon"
    private const val BUBBLE = "bubble"
    private const val BUBBLE_X = "bubble_x"
    private const val BUBBLE_Y = "bubble_y"

    data class Snapshot(
        val state: String,
        val label: String,
        val sinceMs: Long,
        val pending: Int,
        val enabled: Boolean,
        val icon: Int,
    )

    fun read(context: Context): Snapshot {
        val prefs = context.getSharedPreferences(FILE, Context.MODE_PRIVATE)
        return Snapshot(
            state = prefs.getString(STATE, "free") ?: "free",
            label = prefs.getString(LABEL, "Free") ?: "Free",
            sinceMs = prefs.getLong(SINCE_MS, 0L),
            pending = prefs.getInt(PENDING, 0),
            enabled = prefs.getBoolean(ENABLED, true),
            icon = prefs.getInt(ICON, 0),
        )
    }

    fun isEnabled(context: Context): Boolean = read(context).enabled

    fun write(
        context: Context,
        state: String,
        label: String,
        sinceMs: Long,
        pending: Int,
        enabled: Boolean? = null,
        icon: Int = 0,
    ) {
        val editor =
            context
                .getSharedPreferences(FILE, Context.MODE_PRIVATE)
                .edit()
                .putString(STATE, state)
                .putString(LABEL, label)
                .putLong(SINCE_MS, sinceMs)
                .putInt(PENDING, pending)
                .putInt(ICON, icon)
        if (enabled != null) editor.putBoolean(ENABLED, enabled)
        editor.apply()
    }

    fun isBubbleEnabled(context: Context): Boolean {
        return context
            .getSharedPreferences(FILE, Context.MODE_PRIVATE)
            .getBoolean(BUBBLE, false)
    }

    fun setBubbleEnabled(context: Context, enabled: Boolean) {
        context
            .getSharedPreferences(FILE, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(BUBBLE, enabled)
            .apply()
    }

    fun bubblePosition(context: Context): Pair<Int, Int> {
        val prefs = context.getSharedPreferences(FILE, Context.MODE_PRIVATE)
        return prefs.getInt(BUBBLE_X, 24) to prefs.getInt(BUBBLE_Y, 240)
    }

    fun setBubblePosition(context: Context, x: Int, y: Int) {
        context
            .getSharedPreferences(FILE, Context.MODE_PRIVATE)
            .edit()
            .putInt(BUBBLE_X, x)
            .putInt(BUBBLE_Y, y)
            .apply()
    }

    fun setEnabled(context: Context, enabled: Boolean) {
        context
            .getSharedPreferences(FILE, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(ENABLED, enabled)
            .apply()
    }

    /** Labels for the notification. Keep in sync with lib/states.dart. */
    fun labelFor(state: String): String =
        when (state) {
            "work" -> "Work"
            "personal_projects" -> "Personal Projects"
            "praying" -> "Praying"
            "eating" -> "Eating"
            "with_friends" -> "With Friends"
            "mashawer" -> "Mashawer"
            "studying" -> "Studying"
            "college" -> "College"
            "training" -> "Training"
            "sleep" -> "Sleep"
            "free" -> "Free"
            "other" -> "Other"
            else ->
                state
                    .split('_')
                    .filter { it.isNotEmpty() }
                    .joinToString(" ") { word ->
                        word.replaceFirstChar { it.uppercase() }
                    }
        }
}
