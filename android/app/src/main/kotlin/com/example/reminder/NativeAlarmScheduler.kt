package com.example.reminder

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import java.util.Calendar

object NativeAlarmScheduler {
    private const val TAG = "NativeAlarmScheduler"
    const val ACTION_FIRE_ALARM = "com.example.reminder.ACTION_FIRE_ALARM"
    const val ACTION_STOP_ALARM = "com.example.reminder.ACTION_STOP_ALARM"
    const val ACTION_SNOOZE_ALARM = "com.example.reminder.ACTION_SNOOZE_ALARM"

    fun buildFirePendingIntent(context: Context, alarmId: Int, alarm: StoredAlarm? = null): PendingIntent {
        val intent = Intent(context.applicationContext, ReminderAlarmReceiver::class.java).apply {
            action = ACTION_FIRE_ALARM
            putExtra("alarmId", alarmId)
            if (alarm != null) {
                putExtra("triggerAtMillis", alarm.triggerAtMillis)
                putExtra("title", alarm.title)
                putExtra("body", alarm.body)
                putExtra("category", alarm.category)
                putExtra("reminderId", alarm.reminderId)
                putExtra("occurrence", alarm.occurrence)
                putExtra("repeat", alarm.repeat)
                putExtra("assetAudioPath", alarm.assetAudioPath)
                putExtra("soundEnabled", alarm.soundEnabled)
                putExtra("vibrate", alarm.vibrate)
                putExtra("loopAudio", alarm.loopAudio)
                putExtra("volume", alarm.volume)
                putExtra("isSnooze", alarm.isSnooze)
                putExtra("snoozeAlarmId", alarm.snoozeAlarmId)
            }
        }
        return PendingIntent.getBroadcast(
            context.applicationContext,
            alarmId,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun buildShowIntent(context: Context, alarmId: Int): PendingIntent {
        val launchIntent = (context.packageManager.getLaunchIntentForPackage(context.packageName)
            ?: Intent(context.applicationContext, MainActivity::class.java)).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("nativeAlarmId", alarmId)
        }
        return PendingIntent.getActivity(
            context.applicationContext,
            alarmId,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun schedule(context: Context, alarm: StoredAlarm): Boolean {
        val appCtx = context.applicationContext
        val alarmManager = appCtx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return false
        NativeAlarmStore.saveAlarm(appCtx, alarm)

        val pendingIntent = buildFirePendingIntent(appCtx, alarm.id, alarm)
        val showIntent = buildShowIntent(appCtx, alarm.id)
        val triggerAt = alarm.triggerAtMillis

        return try {
            val info = AlarmManager.AlarmClockInfo(triggerAt, showIntent)
            alarmManager.setAlarmClock(info, pendingIntent)
            Log.d(TAG, "Scheduled setAlarmClock id=${alarm.id} at=$triggerAt title=${alarm.title}")
            true
        } catch (se: SecurityException) {
            Log.w(TAG, "Exact alarm clock denied, falling back to setAndAllowWhileIdle for ${alarm.id}: ${se.message}")
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent)
                } else {
                    alarmManager.set(AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent)
                }
                true
            } catch (e: Exception) {
                Log.e(TAG, "Fallback schedule failed for ${alarm.id}", e)
                false
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error scheduling alarm ${alarm.id}", e)
            false
        }
    }

    fun cancel(context: Context, alarmId: Int) {
        val appCtx = context.applicationContext
        val alarmManager = appCtx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
        val pendingIntent = buildFirePendingIntent(appCtx, alarmId)
        try {
            alarmManager?.cancel(pendingIntent)
            pendingIntent.cancel()
        } catch (_: Exception) {}
        NativeAlarmStore.removeAlarm(appCtx, alarmId)
    }

    fun stopAll(context: Context) {
        val appCtx = context.applicationContext
        val stored = NativeAlarmStore.getAllAlarms(appCtx)
        for (alarm in stored) {
            cancel(appCtx, alarm.id)
        }
        NativeAlarmStore.clearAll(appCtx)
        ReminderAlarmForegroundService.requestStop(appCtx, notifyFlutter = false)
    }

    fun rescheduleAllFromStore(context: Context) {
        val appCtx = context.applicationContext
        val now = System.currentTimeMillis()
        val stored = NativeAlarmStore.getAllAlarms(appCtx)
        for (alarm in stored) {
            if (alarm.triggerAtMillis > now - 5_000L) {
                val adjusted = if (alarm.triggerAtMillis < now) {
                    alarm.copy(triggerAtMillis = now + 500L)
                } else {
                    alarm
                }
                schedule(appCtx, adjusted)
            } else {
                NativeAlarmStore.removeAlarm(appCtx, alarm.id)
            }
        }
    }

    fun minuteKey(millis: Long): String {
        val cal = Calendar.getInstance().apply { timeInMillis = millis }
        return "${cal.get(Calendar.YEAR)}-${cal.get(Calendar.MONTH)}-${cal.get(Calendar.DAY_OF_MONTH)}-${cal.get(Calendar.HOUR_OF_DAY)}-${cal.get(Calendar.MINUTE)}"
    }

    fun computeFnv1aSnoozeId(reminderId: String): Int {
        var hash = 0x811c9dc5L
        val bytes = reminderId.toByteArray(Charsets.UTF_8)
        for (b in bytes) {
            hash = hash xor (b.toInt() and 0xFF).toLong()
            hash = (hash * 0x01000193L) and 0xFFFFFFFFL
        }
        val baseNotif = (kotlin.math.abs(hash) % 200000000L).toInt()
        val alarmBase = kotlin.math.abs(baseNotif) % 20000000
        return alarmBase * 100 + 99
    }
}
