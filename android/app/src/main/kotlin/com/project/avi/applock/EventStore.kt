package com.project.avi.applock

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * Activity log persisted as JSON inside `applock_prefs`.
 *
 * The lock screen runs in a separate Flutter engine, so events must be written
 * to a shared native store instead of Flutter memory.
 */
object EventStore {

    private const val PREFS_NAME = AppPrefs.PREFS_NAME
    private const val KEY_EVENTS = "security_events"
    private const val MAX_EVENTS = 400

    @Synchronized
    fun add(
        context: Context,
        type: String,
        packageName: String? = null,
        appLabel: String? = null,
        details: String? = null,
        timestamp: Long = System.currentTimeMillis(),
    ) {
        val events = readArray(context)
        val event = JSONObject().apply {
            put("id", "${timestamp}_$type")
            put("type", type)
            put("timestamp", timestamp)
            if (packageName != null) put("packageName", packageName)
            if (appLabel != null) put("appLabel", appLabel)
            if (details != null) put("details", details)
        }
        events.put(event)

        val trimmed = JSONArray()
        val start = (events.length() - MAX_EVENTS).coerceAtLeast(0)
        for (index in start until events.length()) {
            trimmed.put(events.opt(index))
        }
        writeRaw(context, trimmed.toString())
    }

    @Synchronized
    fun getAll(context: Context): List<Map<String, Any?>> {
        val events = readArray(context)
        val result = ArrayList<Map<String, Any?>>(events.length())
        for (index in 0 until events.length()) {
            val json = events.optJSONObject(index) ?: continue
            result.add(
                mapOf(
                    "id" to json.optString("id"),
                    "type" to json.optString("type"),
                    "timestamp" to json.optLong("timestamp"),
                    "packageName" to json.optString("packageName"),
                    "appLabel" to json.optString("appLabel"),
                    "details" to json.optString("details"),
                ),
            )
        }
        return result
    }

    @Synchronized
    fun clear(context: Context) {
        writeRaw(context, "[]")
    }

    private fun readArray(context: Context): JSONArray {
        val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_EVENTS, null)
            ?: return JSONArray()
        return try {
            JSONArray(raw)
        } catch (_: Exception) {
            JSONArray()
        }
    }

    private fun writeRaw(context: Context, raw: String) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_EVENTS, raw)
            .apply()
    }
}
