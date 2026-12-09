package com.example.reminder

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.util.Log
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import kotlin.math.roundToInt

class ReminderAlarmForegroundService : Service() {
    companion object {
        private const val TAG = "ReminderAlarmFgService"
        private const val CHANNEL_ID = "reminder_alarm_clock_v1"
        private const val CHANNEL_NAME = "Reminder Alarms"
        private const val ACTION_INTERNAL_STOP = "com.example.reminder.ACTION_INTERNAL_STOP"

        @Volatile
        var ringingAlarmId: Int? = null

        @Volatile
        var ringingAlarmData: StoredAlarm? = null

        fun isRinging(alarmId: Int): Boolean = ringingAlarmId == alarmId

        fun isAnyRinging(): Boolean = ringingAlarmId != null

        fun requestStop(
            context: Context,
            alarmId: Int? = null,
            reminderId: String = "",
            notifyFlutter: Boolean = true,
        ) {
            val currentId = ringingAlarmId
            if (currentId == null) {
                if (notifyFlutter && alarmId != null) {
                    NativeAlarmBridge.notifyAlarmStopped(alarmId, reminderId)
                }
                return
            }
            if (alarmId != null && currentId != alarmId) {
                return
            }
            val stopIntent = Intent(context.applicationContext, ReminderAlarmForegroundService::class.java).apply {
                action = ACTION_INTERNAL_STOP
                putExtra("alarmId", currentId)
                putExtra("reminderId", reminderId)
                putExtra("notifyFlutter", notifyFlutter)
            }
            try {
                context.applicationContext.startService(stopIntent)
            } catch (_: Exception) {
                ringingAlarmId = null
                ringingAlarmData = null
            }
        }
    }

    private var mediaPlayer: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var audioManager: AudioManager? = null
    private var focusRequest: AudioFocusRequest? = null
    private var previousAlarmVolume: Int? = null

    override fun onCreate() {
        super.onCreate()
        audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
        createAlarmNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) {
            stopSelf()
            return START_NOT_STICKY
        }

        if (intent.action == ACTION_INTERNAL_STOP) {
            val stopId = intent.getIntExtra("alarmId", ringingAlarmId ?: -1)
            val remId = intent.getStringExtra("reminderId") ?: ringingAlarmData?.reminderId ?: ""
            val notifyFlutter = intent.getBooleanExtra("notifyFlutter", true)
            stopRingingResources()
            if (stopId != -1) {
                NativeAlarmStore.removeAlarm(this, stopId)
            }
            ringingAlarmId = null
            ringingAlarmData = null
            if (notifyFlutter && stopId != -1) {
                NativeAlarmBridge.notifyAlarmStopped(stopId, remId)
            }
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }

        val rawJson = intent.getStringExtra("alarmJson") ?: run {
            stopSelf()
            return START_NOT_STICKY
        }
        val alarm = try {
            StoredAlarm.fromJson(JSONObject(rawJson))
        } catch (e: Exception) {
            Log.e(TAG, "Failed to parse alarmJson", e)
            stopSelf()
            return START_NOT_STICKY
        }

        // Clean up any previous ringing resources so the new alarm is never ignored
        stopRingingResources()

        ringingAlarmId = alarm.id
        ringingAlarmData = alarm

        val fullScreenIntent = Intent(this, MainActivity::class.java).apply {
            this.flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_NO_USER_ACTION
            putExtra("nativeAlarmId", alarm.id)
            putExtra("reminderId", alarm.reminderId)
            putExtra("title", alarm.title)
            putExtra("body", alarm.body)
            putExtra("category", alarm.category)
            putExtra("occurrence", alarm.occurrence)
        }
        val fullScreenPendingIntent = PendingIntent.getActivity(
            this,
            alarm.id,
            fullScreenIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val stopBroadcast = Intent(this, ReminderAlarmReceiver::class.java).apply {
            this.action = NativeAlarmScheduler.ACTION_STOP_ALARM
            putExtra("alarmId", alarm.id)
            putExtra("reminderId", alarm.reminderId)
        }
        val stopPendingIntent = PendingIntent.getBroadcast(
            this,
            alarm.id xor 0x10101,
            stopBroadcast,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val snoozeBroadcast = Intent(this, ReminderAlarmReceiver::class.java).apply {
            this.action = NativeAlarmScheduler.ACTION_SNOOZE_ALARM
            putExtra("alarmId", alarm.id)
            putExtra("reminderId", alarm.reminderId)
            putExtra("title", alarm.title)
            putExtra("body", alarm.body)
            putExtra("category", alarm.category)
            putExtra("occurrence", alarm.occurrence)
        }
        val snoozePendingIntent = PendingIntent.getBroadcast(
            this,
            alarm.id xor 0x20202,
            snoozeBroadcast,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val iconResId = packageManager.getApplicationInfo(packageName, 0).icon
        val notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(iconResId)
            .setContentTitle(alarm.title)
            .setContentText(alarm.body.ifBlank { "Scheduled reminder alert" })
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setSound(null)
            .setContentIntent(fullScreenPendingIntent)
            .setFullScreenIntent(fullScreenPendingIntent, true)
            .addAction(0, "Snooze 5 min", snoozePendingIntent)
            .addAction(0, "Stop", stopPendingIntent)
            .build()

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(alarm.id, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
            } else {
                startForeground(alarm.id, notification)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Failed startForeground for alarm ${alarm.id}", e)
            ringingAlarmId = null
            ringingAlarmData = null
            stopSelf()
            return START_NOT_STICKY
        }

        acquireRingingWakeLock()

        if (alarm.soundEnabled) {
            startAlarmAudio(alarm)
        }
        if (alarm.vibrate) {
            startAlarmVibration()
        }

        // Notify live Flutter UI immediately
        NativeAlarmBridge.notifyAlarmRang(alarm)

        // When screen is off or overlay permission is granted, also launch/bring MainActivity forward
        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
        val isScreenOff = pm?.isInteractive == false
        val canDrawOverlays = Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this)
        if (isScreenOff || canDrawOverlays) {
            try {
                startActivity(fullScreenIntent)
            } catch (e: Exception) {
                Log.w(TAG, "Background activity start blocked (relying on fullScreenIntent): ${e.message}")
            }
        }

        return START_NOT_STICKY
    }

    private fun createAlarmNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "Full-screen reminder alarm alerts"
                setSound(null, null)
                enableVibration(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setBypassDnd(true)
            }
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.createNotificationChannel(channel)
        }
    }

    private fun startAlarmAudio(alarm: StoredAlarm) {
        try {
            val am = audioManager
            if (am != null) {
                val maxVol = am.getStreamMaxVolume(AudioManager.STREAM_ALARM)
                previousAlarmVolume = am.getStreamVolume(AudioManager.STREAM_ALARM)
                val targetVol = (alarm.volume * maxVol).roundToInt().coerceIn(1, maxVol)
                am.setStreamVolume(AudioManager.STREAM_ALARM, targetVol, 0)

                val focusAttrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                        .setAudioAttributes(focusAttrs)
                        .build()
                    focusRequest = req
                    am.requestAudioFocus(req)
                } else {
                    @Suppress("DEPRECATION")
                    am.requestAudioFocus(null, AudioManager.STREAM_ALARM, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                }
            }

            val path = alarm.assetAudioPath
            val adjustedPath = if (path.startsWith("assets/")) "flutter_assets/$path" else path
            val player = MediaPlayer().apply {
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                setAudioAttributes(attrs)
                if (adjustedPath.startsWith("flutter_assets/")) {
                    assets.openFd(adjustedPath).use { afd ->
                        setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                    }
                } else {
                    setDataSource(adjustedPath)
                }
                prepare()
                isLooping = alarm.loopAudio
                start()
            }
            mediaPlayer = player
        } catch (e: Exception) {
            Log.e(TAG, "Error starting alarm audio", e)
        }
    }

    private fun startAlarmVibration() {
        try {
            val vib = vibrator ?: return
            if (!vib.hasVibrator()) return
            val pattern = longArrayOf(0, 500, 500)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val effect = VibrationEffect.createWaveform(pattern, 0)
                val attrs = VibrationAttributes.Builder()
                    .setUsage(VibrationAttributes.USAGE_ALARM)
                    .build()
                vib.vibrate(effect, attrs)
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val effect = VibrationEffect.createWaveform(pattern, 0)
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                @Suppress("DEPRECATION")
                vib.vibrate(effect, attrs)
            } else {
                @Suppress("DEPRECATION")
                vib.vibrate(pattern, 0)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error starting USAGE_ALARM vibration", e)
        }
    }

    private fun acquireRingingWakeLock() {
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
            if (wakeLock == null) {
                wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "ReminderApp::AlarmRingingWakeLock")
            }
            if (wakeLock?.isHeld == false) {
                wakeLock?.acquire(5 * 60 * 1000L)
            }
        } catch (_: Exception) {}
    }

    private fun stopRingingResources() {
        try {
            mediaPlayer?.let {
                if (it.isPlaying) {
                    it.stop()
                }
                it.reset()
                it.release()
            }
        } catch (_: Exception) {}
        mediaPlayer = null

        try {
            vibrator?.cancel()
        } catch (_: Exception) {}

        try {
            val am = audioManager
            if (am != null) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    focusRequest?.let { am.abandonAudioFocusRequest(it) }
                } else {
                    @Suppress("DEPRECATION")
                    am.abandonAudioFocus(null)
                }
                previousAlarmVolume?.let { prev ->
                    am.setStreamVolume(AudioManager.STREAM_ALARM, prev, 0)
                }
            }
        } catch (_: Exception) {}
        focusRequest = null
        previousAlarmVolume = null

        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (_: Exception) {}
    }

    override fun onDestroy() {
        stopRingingResources()
        ringingAlarmId = null
        ringingAlarmData = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
