package com.example.reminder

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager
import android.util.Log
import androidx.core.content.ContextCompat

class ReminderAlarmReceiver : BroadcastReceiver() {
    companion object {
        private const val TAG = "ReminderAlarmReceiver"
    }

    override fun onReceive(context: Context, intent: Intent?) {
        val appCtx = context.applicationContext
        val action = intent?.action ?: return
        val alarmId = intent.getIntExtra("alarmId", -1)
        if (alarmId == -1) return

        when (action) {
            NativeAlarmScheduler.ACTION_FIRE_ALARM -> {
                acquireWakeImpulse(appCtx)
                val stored = NativeAlarmStore.getAlarm(appCtx, alarmId) ?: StoredAlarm(
                    id = alarmId,
                    triggerAtMillis = intent.getLongExtra("triggerAtMillis", System.currentTimeMillis()),
                    title = intent.getStringExtra("title") ?: "Reminder",
                    body = intent.getStringExtra("body") ?: "Scheduled reminder alert",
                    category = intent.getStringExtra("category") ?: "Personal",
                    reminderId = intent.getStringExtra("reminderId") ?: "",
                    occurrence = intent.getStringExtra("occurrence") ?: "",
                    repeat = intent.getStringExtra("repeat") ?: "None",
                    assetAudioPath = intent.getStringExtra("assetAudioPath") ?: "assets/audio/medicine_alarm.wav",
                    soundEnabled = intent.getBooleanExtra("soundEnabled", true),
                    vibrate = intent.getBooleanExtra("vibrate", true),
                    loopAudio = intent.getBooleanExtra("loopAudio", true),
                    volume = intent.getDoubleExtra("volume", 1.0),
                    isSnooze = intent.getBooleanExtra("isSnooze", false),
                    snoozeAlarmId = intent.getIntExtra("snoozeAlarmId", alarmId),
                )

                val serviceIntent = Intent(appCtx, ReminderAlarmForegroundService::class.java).apply {
                    this.action = NativeAlarmScheduler.ACTION_FIRE_ALARM
                    putExtra("alarmJson", stored.toJson().toString())
                }
                try {
                    ContextCompat.startForegroundService(appCtx, serviceIntent)
                } catch (e: Exception) {
                    Log.e(TAG, "Failed to start ReminderAlarmForegroundService for $alarmId", e)
                }
            }

            NativeAlarmScheduler.ACTION_STOP_ALARM -> {
                val reminderId = intent.getStringExtra("reminderId")
                    ?: NativeAlarmStore.getAlarm(appCtx, alarmId)?.reminderId
                    ?: ""
                NativeAlarmScheduler.cancel(appCtx, alarmId)
                ReminderAlarmForegroundService.requestStop(
                    appCtx,
                    alarmId = alarmId,
                    reminderId = reminderId,
                    notifyFlutter = true,
                )
            }

            NativeAlarmScheduler.ACTION_SNOOZE_ALARM -> {
                val baseAlarm = NativeAlarmStore.getAlarm(appCtx, alarmId)
                    ?: ReminderAlarmForegroundService.ringingAlarmData
                val reminderId = baseAlarm?.reminderId ?: (intent.getStringExtra("reminderId") ?: "")
                val rawTitle = baseAlarm?.title ?: (intent.getStringExtra("title") ?: "Reminder")
                val cleanTitle = rawTitle.replace(Regex("^(?:\\[Snoozed \\d+ min\\]\\s*)+"), "").trim()
                    .ifEmpty { "Reminder" }
                val body = baseAlarm?.body ?: (intent.getStringExtra("body") ?: "")
                val category = baseAlarm?.category ?: (intent.getStringExtra("category") ?: "Personal")
                val occurrence = baseAlarm?.occurrence ?: (intent.getStringExtra("occurrence") ?: "")
                val soundEnabled = baseAlarm?.soundEnabled ?: true
                val vibrate = baseAlarm?.vibrate ?: true

                val snoozeId = when {
                    baseAlarm != null && baseAlarm.snoozeAlarmId != 0 -> baseAlarm.snoozeAlarmId
                    reminderId.isNotEmpty() -> NativeAlarmScheduler.computeFnv1aSnoozeId(reminderId)
                    else -> alarmId
                }

                // Stop current ringing / cancel fired alarm first
                NativeAlarmScheduler.cancel(appCtx, alarmId)
                if (snoozeId != alarmId) {
                    NativeAlarmScheduler.cancel(appCtx, snoozeId)
                }
                ReminderAlarmForegroundService.requestStop(
                    appCtx,
                    alarmId = alarmId,
                    reminderId = reminderId,
                    notifyFlutter = false,
                )

                val occupied = NativeAlarmStore.getAllAlarms(appCtx)
                    .filter { it.id != alarmId && it.id != snoozeId }
                    .map { NativeAlarmScheduler.minuteKey(it.triggerAtMillis) }
                    .toSet()

                var snoozeMillis = System.currentTimeMillis() + 5 * 60_000L
                while (occupied.contains(NativeAlarmScheduler.minuteKey(snoozeMillis))) {
                    snoozeMillis += 60_000L
                }

                val snoozeAlarm = StoredAlarm(
                    id = snoozeId,
                    triggerAtMillis = snoozeMillis,
                    title = "[Snoozed 5 min] $cleanTitle",
                    body = body,
                    category = category,
                    reminderId = reminderId,
                    occurrence = occurrence,
                    repeat = "None",
                    assetAudioPath = baseAlarm?.assetAudioPath ?: "assets/audio/medicine_alarm.wav",
                    soundEnabled = soundEnabled,
                    vibrate = vibrate,
                    loopAudio = true,
                    volume = 1.0,
                    isSnooze = true,
                    snoozeAlarmId = snoozeId,
                )
                NativeAlarmScheduler.schedule(appCtx, snoozeAlarm)
                NativeAlarmBridge.notifyAlarmSnoozed(alarmId, snoozeAlarm)
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun acquireWakeImpulse(context: Context) {
        try {
            val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
            val partial = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "ReminderApp::ReceiverPartial")
            partial.acquire(10_000L)
            if (!pm.isInteractive) {
                val screenWake = pm.newWakeLock(
                    PowerManager.SCREEN_BRIGHT_WAKE_LOCK or
                        PowerManager.ACQUIRE_CAUSES_WAKEUP or
                        PowerManager.ON_AFTER_RELEASE,
                    "ReminderApp::AlarmScreenWake",
                )
                screenWake.acquire(6_000L)
            }
        } catch (e: Exception) {
            Log.w(TAG, "WakeLock impulse warning: ${e.message}")
        }
    }
}
