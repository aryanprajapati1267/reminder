package com.example.reminder

import android.content.Context
import org.json.JSONObject

data class StoredAlarm(
    val id: Int,
    val triggerAtMillis: Long,
    val title: String,
    val body: String,
    val category: String,
    val reminderId: String,
    val occurrence: String,
    val repeat: String,
    val assetAudioPath: String,
    val soundEnabled: Boolean,
    val vibrate: Boolean,
    val loopAudio: Boolean,
    val volume: Double,
    val isSnooze: Boolean,
    val snoozeAlarmId: Int,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id)
        put("triggerAtMillis", triggerAtMillis)
        put("title", title)
        put("body", body)
        put("category", category)
        put("reminderId", reminderId)
        put("occurrence", occurrence)
        put("repeat", repeat)
        put("assetAudioPath", assetAudioPath)
        put("soundEnabled", soundEnabled)
        put("vibrate", vibrate)
        put("loopAudio", loopAudio)
        put("volume", volume)
        put("isSnooze", isSnooze)
        put("snoozeAlarmId", snoozeAlarmId)
    }

    fun toMap(): Map<String, Any?> = hashMapOf(
        "id" to id,
        "triggerAtMillis" to triggerAtMillis,
        "title" to title,
        "body" to body,
        "category" to category,
        "reminderId" to reminderId,
        "occurrence" to occurrence,
        "repeat" to repeat,
        "assetAudioPath" to assetAudioPath,
        "soundEnabled" to soundEnabled,
        "vibrate" to vibrate,
        "loopAudio" to loopAudio,
        "volume" to volume,
        "isSnooze" to isSnooze,
        "snoozeAlarmId" to snoozeAlarmId,
    )

    companion object {
        fun fromJson(json: JSONObject): StoredAlarm = StoredAlarm(
            id = json.optInt("id"),
            triggerAtMillis = json.optLong("triggerAtMillis"),
            title = json.optString("title", "Reminder"),
            body = json.optString("body", "Scheduled reminder alert"),
            category = json.optString("category", "Personal"),
            reminderId = json.optString("reminderId", ""),
            occurrence = json.optString("occurrence", ""),
            repeat = json.optString("repeat", "None"),
            assetAudioPath = json.optString("assetAudioPath", "assets/audio/medicine_alarm.wav"),
            soundEnabled = json.optBoolean("soundEnabled", true),
            vibrate = json.optBoolean("vibrate", true),
            loopAudio = json.optBoolean("loopAudio", true),
            volume = json.optDouble("volume", 1.0),
            isSnooze = json.optBoolean("isSnooze", false),
            snoozeAlarmId = json.optInt("snoozeAlarmId", json.optInt("id")),
        )

        fun fromMap(args: Map<String, Any?>): StoredAlarm {
            val id = (args["id"] as Number).toInt()
            return StoredAlarm(
                id = id,
                triggerAtMillis = (args["triggerAtMillis"] as Number).toLong(),
                title = (args["title"] as? String)?.takeIf { it.isNotBlank() } ?: "Reminder",
                body = (args["body"] as? String) ?: "Scheduled reminder alert",
                category = (args["category"] as? String)?.takeIf { it.isNotBlank() } ?: "Personal",
                reminderId = (args["reminderId"] as? String) ?: "",
                occurrence = (args["occurrence"] as? String) ?: "",
                repeat = (args["repeat"] as? String) ?: "None",
                assetAudioPath = (args["assetAudioPath"] as? String) ?: "assets/audio/medicine_alarm.wav",
                soundEnabled = (args["soundEnabled"] as? Boolean) ?: true,
                vibrate = (args["vibrate"] as? Boolean) ?: true,
                loopAudio = (args["loopAudio"] as? Boolean) ?: true,
                volume = (args["volume"] as? Number)?.toDouble() ?: 1.0,
                isSnooze = (args["isSnooze"] as? Boolean) ?: false,
                snoozeAlarmId = (args["snoozeAlarmId"] as? Number)?.toInt() ?: id,
            )
        }
    }
}

object NativeAlarmStore {
    private const val PREFS_NAME = "reminder_native_alarm_store"
    private const val KEY_PREFIX = "native_alarm_"

    @Synchronized
    fun saveAlarm(context: Context, alarm: StoredAlarm) {
        val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString("$KEY_PREFIX${alarm.id}", alarm.toJson().toString()).apply()
    }

    @Synchronized
    fun getAlarm(context: Context, id: Int): StoredAlarm? {
        val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString("$KEY_PREFIX$id", null) ?: return null
        return try {
            StoredAlarm.fromJson(JSONObject(raw))
        } catch (_: Exception) {
            null
        }
    }

    @Synchronized
    fun removeAlarm(context: Context, id: Int) {
        val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().remove("$KEY_PREFIX$id").apply()
    }

    @Synchronized
    fun getAllAlarms(context: Context): List<StoredAlarm> {
        val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val result = mutableListOf<StoredAlarm>()
        for ((key, value) in prefs.all) {
            if (key.startsWith(KEY_PREFIX) && value is String) {
                try {
                    result.add(StoredAlarm.fromJson(JSONObject(value)))
                } catch (_: Exception) {}
            }
        }
        return result
    }

    @Synchronized
    fun clearAll(context: Context) {
        val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().clear().apply()
    }
}
