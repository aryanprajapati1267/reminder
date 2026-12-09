package com.example.reminder

import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.view.KeyEvent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val BATTERY_CHANNEL = "com.example.reminder/battery"
    private val ALARM_CONTROL_CHANNEL = "com.example.reminder/alarm_control"
    private val NATIVE_ALARM_CHANNEL = "com.example.reminder/native_alarm"

    private var alarmControlChannel: MethodChannel? = null
    private var nativeAlarmChannel: MethodChannel? = null
    private var isRingScreenActive: Boolean = false
    private var wakeLock: PowerManager.WakeLock? = null
    private var screenOffReceiver: BroadcastReceiver? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        syncLockScreenFlags()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        syncLockScreenFlags()
        val ringing = ReminderAlarmForegroundService.ringingAlarmData
        if (ringing != null) {
            NativeAlarmBridge.notifyAlarmRang(ringing)
        }
    }

    override fun onResume() {
        super.onResume()
        syncLockScreenFlags()
    }

    private fun syncLockScreenFlags() {
        val active = isRingScreenActive || ReminderAlarmForegroundService.isAnyRinging()
        if (active) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                setShowWhenLocked(true)
                setTurnScreenOn(true)
                val km = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
                km?.requestDismissKeyguard(this, null)
            }
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_ALLOW_LOCK_WHILE_SCREEN_ON,
            )
        } else {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                setShowWhenLocked(false)
                setTurnScreenOn(false)
            }
            @Suppress("DEPRECATION")
            window.clearFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_ALLOW_LOCK_WHILE_SCREEN_ON,
            )
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Battery optimization channel
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BATTERY_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isBatteryOptimizationIgnored" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val powerManager = getSystemService(Context.POWER_SERVICE) as? PowerManager
                            val isIgnoring = powerManager?.isIgnoringBatteryOptimizations(packageName) ?: false
                            result.success(isIgnoring)
                        } else {
                            result.success(true)
                        }
                    } catch (e: Exception) {
                        result.error("ERROR", e.localizedMessage, null)
                    }
                }
                "openBatteryOptimizationSettings" -> {
                    try {
                        var intentOpened = false
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
                            val isIgnoring = pm?.isIgnoringBatteryOptimizations(packageName) ?: false
                            if (!isIgnoring) {
                                try {
                                    val reqIntent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                                        data = Uri.parse("package:$packageName")
                                    }
                                    startActivity(reqIntent)
                                    intentOpened = true
                                } catch (_: Exception) {}
                            }
                            if (!intentOpened) {
                                try {
                                    val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                                    startActivity(intent)
                                    intentOpened = true
                                } catch (_: Exception) {}
                            }
                        }
                        if (!intentOpened) {
                            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = Uri.parse("package:$packageName")
                            }
                            startActivity(intent)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ERROR", e.localizedMessage, null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // Native AlarmClock + background + screen-off channel
        nativeAlarmChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NATIVE_ALARM_CHANNEL)
        NativeAlarmBridge.attach(nativeAlarmChannel)
        nativeAlarmChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "scheduleAlarm" -> {
                    try {
                        @Suppress("UNCHECKED_CAST")
                        val args = call.arguments as? Map<String, Any?>
                        if (args == null) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val alarm = StoredAlarm.fromMap(args)
                        val ok = NativeAlarmScheduler.schedule(applicationContext, alarm)
                        result.success(ok)
                    } catch (e: Exception) {
                        result.error("SCHEDULE_ERROR", e.localizedMessage, null)
                    }
                }
                "stopAlarm" -> {
                    val alarmId = (call.argument<Number>("alarmId") ?: call.arguments as? Number)?.toInt() ?: -1
                    if (alarmId != -1) {
                        NativeAlarmScheduler.cancel(applicationContext, alarmId)
                        ReminderAlarmForegroundService.requestStop(
                            applicationContext,
                            alarmId = alarmId,
                            notifyFlutter = false,
                        )
                    }
                    result.success(true)
                }
                "stopAll" -> {
                    NativeAlarmScheduler.stopAll(applicationContext)
                    result.success(true)
                }
                "isRinging" -> {
                    val alarmId = (call.argument<Number>("alarmId") ?: call.arguments as? Number)?.toInt()
                    val ringing = if (alarmId != null) {
                        ReminderAlarmForegroundService.isRinging(alarmId)
                    } else {
                        ReminderAlarmForegroundService.isAnyRinging()
                    }
                    result.success(ringing)
                }
                "getAlarms" -> {
                    val alarms = NativeAlarmStore.getAllAlarms(applicationContext).map { it.toMap() }
                    result.success(alarms)
                }
                "getRingingAlarm" -> {
                    result.success(ReminderAlarmForegroundService.ringingAlarmData?.toMap())
                }
                "canUseFullScreenIntent" -> {
                    val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                        nm?.canUseFullScreenIntent() ?: true
                    } else {
                        true
                    }
                    result.success(allowed)
                }
                "openFullScreenIntentSettings" -> {
                    try {
                        var opened = false
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                            try {
                                val intent = Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT).apply {
                                    data = Uri.parse("package:$packageName")
                                }
                                startActivity(intent)
                                opened = true
                            } catch (_: Exception) {}
                        }
                        if (!opened) {
                            val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = Uri.parse("package:$packageName")
                            }
                            startActivity(fallback)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ERROR", e.localizedMessage, null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // Alarm control channel (hardware keys, screen off wake lock, keep screen on, haptics)
        alarmControlChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ALARM_CONTROL_CHANNEL)
        alarmControlChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "setRingScreenActive" -> {
                    val active = call.argument<Boolean>("active") ?: false
                    setRingScreenActive(active)
                    result.success(true)
                }
                "releaseWakeLock" -> {
                    releaseWakeLock()
                    result.success(true)
                }
                "vibrateFeedback" -> {
                    val type = call.argument<String>("type") ?: "complete"
                    triggerHapticFeedback(type)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun setRingScreenActive(active: Boolean) {
        runOnUiThread {
            isRingScreenActive = active
            syncLockScreenFlags()
            if (active) {
                registerScreenOffReceiver()
            } else {
                unregisterScreenOffReceiver()
                // Do not release wake lock here; Flutter releases wake lock after backend sync completes or times out
            }
        }
    }

    private fun registerScreenOffReceiver() {
        if (screenOffReceiver == null) {
            screenOffReceiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    if (intent?.action == Intent.ACTION_SCREEN_OFF && isRingScreenActive) {
                        acquireWakeLock(20000L) // 20 s timeout as required by B6
                        alarmControlChannel?.invokeMethod("onScreenOff", null)
                    }
                }
            }
            val filter = IntentFilter(Intent.ACTION_SCREEN_OFF)
            registerReceiver(screenOffReceiver, filter)
        }
    }

    private fun unregisterScreenOffReceiver() {
        screenOffReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: Exception) {}
            screenOffReceiver = null
        }
    }

    private fun acquireWakeLock(timeoutMs: Long) {
        try {
            if (wakeLock == null) {
                val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
                wakeLock = powerManager.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "ReminderApp::ScreenOffWakeLock")
            }
            if (wakeLock?.isHeld == false) {
                wakeLock?.acquire(timeoutMs)
            }
        } catch (_: Exception) {}
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (_: Exception) {}
    }

    private fun triggerHapticFeedback(type: String) {
        try {
            val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val manager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                manager.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            }
            if (type == "complete") {
                // One short vibration (about 120 ms) for Complete
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator.vibrate(VibrationEffect.createOneShot(120L, VibrationEffect.DEFAULT_AMPLITUDE))
                } else {
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(120L)
                }
            } else {
                // Two short pulses for Snooze (e.g., 80ms on, 80ms off, 80ms on)
                val timings = longArrayOf(0, 80, 80, 80)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    val amplitudes = intArrayOf(0, VibrationEffect.DEFAULT_AMPLITUDE, 0, VibrationEffect.DEFAULT_AMPLITUDE)
                    vibrator.vibrate(VibrationEffect.createWaveform(timings, amplitudes, -1))
                } else {
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(timings, -1)
                }
            }
        } catch (_: Exception) {}
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (isRingScreenActive) {
            val keyCode = event.keyCode
            if (keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN) {
                if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
                    alarmControlChannel?.invokeMethod("onVolumePressed", null)
                }
                return true // Consume key event so Android volume slider does not appear
            }
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onDestroy() {
        NativeAlarmBridge.attach(null)
        unregisterScreenOffReceiver()
        releaseWakeLock()
        super.onDestroy()
    }
}
