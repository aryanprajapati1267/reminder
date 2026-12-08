# Flutter Wrapper
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.**

# App
-keep class com.example.reminder.** { *; }

# Flutter Local Notifications
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep class androidx.core.app.NotificationCompat** { *; }

# OneSignal
-keep class com.onesignal.** { *; }
-dontwarn com.onesignal.**

# Firebase Core
-keep class com.google.firebase.** { *; }

# Flutter TTS
-keep class com.tundralabs.fluttertts.** { *; }

# Flutter Timezone
-keep class com.whelksoft.flutter_timezone.** { *; }

# Alarm Package
-keep class com.gdelataillade.alarm.** { *; }
