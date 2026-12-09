package com.example.reminder

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel

object NativeAlarmBridge {
    @Volatile
    private var channel: MethodChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    fun attach(methodChannel: MethodChannel?) {
        channel = methodChannel
    }

    fun hasChannel(): Boolean = channel != null

    fun notifyAlarmRang(alarm: StoredAlarm) {
        val ch = channel ?: return
        mainHandler.post {
            try {
                ch.invokeMethod("onAlarmRang", alarm.toMap())
            } catch (_: Exception) {}
        }
    }

    fun notifyAlarmStopped(alarmId: Int, reminderId: String) {
        val ch = channel ?: return
        mainHandler.post {
            try {
                ch.invokeMethod(
                    "onAlarmStopped",
                    hashMapOf(
                        "alarmId" to alarmId,
                        "reminderId" to reminderId,
                    ),
                )
            } catch (_: Exception) {}
        }
    }

    fun notifyAlarmSnoozed(stoppedAlarmId: Int, snoozeAlarm: StoredAlarm) {
        val ch = channel ?: return
        val payload = HashMap<String, Any?>(snoozeAlarm.toMap())
        payload["stoppedAlarmId"] = stoppedAlarmId
        mainHandler.post {
            try {
                ch.invokeMethod("onAlarmSnoozed", payload)
            } catch (_: Exception) {}
        }
    }
}
