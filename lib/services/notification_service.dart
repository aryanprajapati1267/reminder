import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../Screens/home.dart';
import '../utils/repeat_util.dart';
import 'alarm_service.dart';
import 'pref_service.dart';
import 'tts_service.dart';

/// Configuration bundle for category-specific notification channels, sounds, and vibration.
class ReminderCategoryConfig {
  final AndroidNotificationChannel channel;
  final AndroidNotificationSound? sound;
  final Int64List? vibrationPattern;
  final AudioAttributesUsage audioAttributesUsage;
  final Priority priority;
  final bool isMedicine;

  const ReminderCategoryConfig({
    required this.channel,
    this.sound,
    this.vibrationPattern,
    this.audioAttributesUsage = AudioAttributesUsage.notification,
    this.priority = Priority.high,
    this.isMedicine = false,
  });
}

/// Service responsible for scheduling, updating, and cancelling local notifications
/// for reminders, supporting category-specific notification channels, custom sounds,
/// tailored vibration patterns, and spoken medicine announcements.
class NotificationService {
  static FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static bool _isInitialized = false;

  /// Whether the notification service has been initialized
  static bool get isInitialized => _isInitialized;

  /// Builds a dynamic AndroidNotificationChannel per (categoryKey x soundEnabled x vibrationEnabled)
  static AndroidNotificationChannel buildChannel({
    required String categoryKey, // 'personal', 'work', 'study', 'health', 'medicine', 'shopping'
    required bool soundEnabled,
    required bool vibrationEnabled,
  }) {
    final sSuffix = soundEnabled ? 's1' : 's0';
    final vSuffix = vibrationEnabled ? 'v1' : 'v0';
    final channelId = 'reminder_${categoryKey}_${sSuffix}_${vSuffix}_v2';

    String catDisplayName;
    AndroidNotificationSound? notifSound;
    Int64List? vibPattern;
    AudioAttributesUsage usage = AudioAttributesUsage.notification;

    switch (categoryKey) {
      case 'medicine':
        catDisplayName = 'Medicine Reminders';
        usage = AudioAttributesUsage.alarm;
        if (soundEnabled) {
          notifSound = const RawResourceAndroidNotificationSound('medicine_alarm');
        }
        if (vibrationEnabled) {
          vibPattern = Int64List.fromList([0, 500, 200, 500, 200, 500, 200, 500]);
        }
        break;
      case 'health':
        catDisplayName = 'Health Reminders';
        usage = AudioAttributesUsage.alarm;
        if (soundEnabled) {
          notifSound = const RawResourceAndroidNotificationSound('medicine_alarm');
        }
        if (vibrationEnabled) {
          vibPattern = Int64List.fromList([0, 500, 200, 500]);
        }
        break;
      case 'work':
        catDisplayName = 'Work & Study Reminders';
        if (soundEnabled) {
          notifSound = const RawResourceAndroidNotificationSound('work_chime');
        }
        if (vibrationEnabled) {
          vibPattern = Int64List.fromList([0, 300, 150, 300, 150, 300]);
        }
        break;
      case 'study':
        catDisplayName = 'Study Reminders';
        if (soundEnabled) {
          notifSound = const RawResourceAndroidNotificationSound('work_chime');
        }
        if (vibrationEnabled) {
          vibPattern = Int64List.fromList([0, 300, 150, 300, 150, 300]);
        }
        break;
      case 'shopping':
        catDisplayName = 'Shopping Reminders';
        if (vibrationEnabled) {
          vibPattern = Int64List.fromList([0, 250, 200, 250]);
        }
        break;
      default:
        catDisplayName = 'Personal Reminders';
        if (vibrationEnabled) {
          vibPattern = Int64List.fromList([0, 250, 200, 250]);
        }
        break;
    }

    final soundDesc = soundEnabled ? 'Sound ON' : 'Sound OFF';
    final vibDesc = vibrationEnabled ? 'Vibration ON' : 'Vibration OFF';
    final channelName = '$catDisplayName ($soundDesc, $vibDesc)';

    return AndroidNotificationChannel(
      channelId,
      channelName,
      description: 'Notifications for $catDisplayName with $soundDesc and $vibDesc',
      importance: Importance.max,
      playSound: soundEnabled,
      sound: notifSound,
      enableVibration: vibrationEnabled,
      vibrationPattern: vibPattern,
      audioAttributesUsage: usage,
    );
  }

  /// Returns all combinations of category channels (6 categories x 2 sound x 2 vibration)
  static List<AndroidNotificationChannel> getAllNotificationChannels() {
    final List<AndroidNotificationChannel> channels = [];
    for (final cat in ['personal', 'work', 'study', 'health', 'medicine', 'shopping']) {
      for (final s in [false, true]) {
        for (final v in [false, true]) {
          channels.add(buildChannel(
            categoryKey: cat,
            soundEnabled: s,
            vibrationEnabled: v,
          ));
        }
      }
    }
    return channels;
  }

  /// Backwards-compatible aliases for legacy channel references
  static AndroidNotificationChannel get reminderChannel =>
      buildChannel(categoryKey: 'personal', soundEnabled: true, vibrationEnabled: true);
  static AndroidNotificationChannel get personalChannel =>
      buildChannel(categoryKey: 'personal', soundEnabled: true, vibrationEnabled: true);
  static AndroidNotificationChannel get workStudyChannel =>
      buildChannel(categoryKey: 'work', soundEnabled: true, vibrationEnabled: true);
  static AndroidNotificationChannel get medicineChannel =>
      buildChannel(categoryKey: 'medicine', soundEnabled: true, vibrationEnabled: true);
  static AndroidNotificationChannel get healthChannel =>
      buildChannel(categoryKey: 'health', soundEnabled: true, vibrationEnabled: true);
  static AndroidNotificationChannel get shoppingChannel =>
      buildChannel(categoryKey: 'shopping', soundEnabled: true, vibrationEnabled: true);

  /// Determines the channel, sound, vibration pattern, and priority based on
  /// reminder category, title, priority, and user sound/vibration preferences.
  static ReminderCategoryConfig getCategoryConfig({
    required String category,
    String title = '',
    String priority = 'Medium',
    bool soundEnabled = true,
    bool vibrationEnabled = true,
    bool alarmModeEnabled = true,
  }) {
    final catLower = category.trim().toLowerCase();
    final titleLower = title.trim().toLowerCase();

    // Medicine check: explicit category OR Health with medicine-related keywords
    final isMedicine = catLower == 'medicine' ||
        catLower == 'medical' ||
        (catLower == 'health' &&
            (titleLower.contains('medicine') ||
                titleLower.contains('pill') ||
                titleLower.contains('tablet') ||
                titleLower.contains('dose') ||
                titleLower.contains('rx') ||
                titleLower.contains('medication')));

    final isHighPriority = priority.toLowerCase() == 'high';

    String catKey;
    if (isMedicine) {
      catKey = 'medicine';
    } else if (catLower == 'health') {
      catKey = 'health';
    } else if (catLower == 'work' || catLower == 'study') {
      catKey = 'work';
    } else if (catLower == 'shopping') {
      catKey = 'shopping';
    } else {
      catKey = 'personal';
    }

    final channel = buildChannel(
      categoryKey: catKey,
      soundEnabled: soundEnabled,
      vibrationEnabled: vibrationEnabled,
    );

    // Any category falls back safely to alarm mode when alarmModeEnabled is ON
    final shouldRingAsAlarm = alarmModeEnabled;

    if (isMedicine) {
      return ReminderCategoryConfig(
        channel: channel,
        sound: soundEnabled
            ? const RawResourceAndroidNotificationSound('medicine_alarm')
            : null,
        vibrationPattern: vibrationEnabled
            ? Int64List.fromList([0, 500, 200, 500, 200, 500, 200, 500])
            : null,
        audioAttributesUsage: (isMedicine || shouldRingAsAlarm)
            ? AudioAttributesUsage.alarm
            : AudioAttributesUsage.notification,
        priority: Priority.max,
        isMedicine: true,
      );
    }

    if (catKey == 'health') {
      return ReminderCategoryConfig(
        channel: channel,
        sound: soundEnabled
            ? const RawResourceAndroidNotificationSound('medicine_alarm')
            : null,
        vibrationPattern: vibrationEnabled
            ? Int64List.fromList([0, 500, 200, 500])
            : null,
        audioAttributesUsage: shouldRingAsAlarm ? AudioAttributesUsage.alarm : AudioAttributesUsage.notification,
        priority: isHighPriority ? Priority.max : Priority.high,
        isMedicine: false,
      );
    }

    if (catKey == 'work') {
      return ReminderCategoryConfig(
        channel: channel,
        sound: soundEnabled
            ? const RawResourceAndroidNotificationSound('work_chime')
            : null,
        vibrationPattern: vibrationEnabled
            ? Int64List.fromList([0, 300, 150, 300, 150, 300])
            : null,
        audioAttributesUsage: shouldRingAsAlarm ? AudioAttributesUsage.alarm : AudioAttributesUsage.notification,
        priority: isHighPriority
            ? Priority.max
            : priority.toLowerCase() == 'low'
                ? Priority.low
                : Priority.high,
        isMedicine: false,
      );
    }

    if (catKey == 'shopping') {
      return ReminderCategoryConfig(
        channel: channel,
        sound: null, // default system notification sound
        vibrationPattern: vibrationEnabled
            ? Int64List.fromList([0, 250, 200, 250])
            : null,
        audioAttributesUsage: shouldRingAsAlarm ? AudioAttributesUsage.alarm : AudioAttributesUsage.notification,
        priority: isHighPriority
            ? Priority.max
            : priority.toLowerCase() == 'low'
                ? Priority.low
                : Priority.defaultPriority,
        isMedicine: false,
      );
    }

    // Personal & unknown categories: Safe fallback to alarm mode
    return ReminderCategoryConfig(
      channel: channel,
      sound: null, // default system notification sound
      vibrationPattern: vibrationEnabled
          ? Int64List.fromList([0, 250, 200, 250])
          : null,
      audioAttributesUsage: shouldRingAsAlarm ? AudioAttributesUsage.alarm : AudioAttributesUsage.notification,
      priority: isHighPriority
          ? Priority.max
          : priority.toLowerCase() == 'low'
              ? Priority.low
              : Priority.defaultPriority,
      isMedicine: false,
    );
  }


  /// Handles user tapping on a notification, triggering spoken medicine reminders when applicable
  static Future<void> handleNotificationTap(String? payload) async {
    if (payload == null || payload.isEmpty) return;
    try {
      final uri = Uri.tryParse('reminder://alert?$payload');
      if (uri != null) {
        final category = uri.queryParameters['category'] != null
            ? Uri.decodeComponent(uri.queryParameters['category']!)
            : '';
        final title = uri.queryParameters['title'] != null
            ? Uri.decodeComponent(uri.queryParameters['title']!)
            : '';
        await TtsService.speakReminder(category: category, title: title);
      }
    } catch (e) {
      debugPrint('DEBUG: Error handling notification tap: $e');
    }
  }

  /// Checks whether the app was cold-started from an alert or notification tap
  static Future<void> checkColdStartNotification() async {
    try {
      final details = await _localNotifications.getNotificationAppLaunchDetails();
      if (details != null && details.didNotificationLaunchApp && details.notificationResponse != null) {
        final payload = details.notificationResponse!.payload;
        if (kDebugMode) {
          debugPrint('DEBUG: [NotificationService] Cold-start from notification detected: payload=$payload');
        }
        await handleNotificationTap(payload);
      }
    } catch (e) {
      debugPrint('DEBUG: Error checking cold-start notification: $e');
    }
  }

  /// Allows tests to inject a custom or mock notifications plugin
  @visibleForTesting
  static void setMockPlugin(FlutterLocalNotificationsPlugin plugin) {
    _localNotifications = plugin;
    _isInitialized = true;
  }

  /// Reset plugin for tests
  @visibleForTesting
  static void reset() {
    _localNotifications = FlutterLocalNotificationsPlugin();
    _isInitialized = false;
    _testNow = null;
  }

  /// Ensure timezone database is initialized before any tz calculations.
  /// Never sets or leaves the location in UTC.
  static void _ensureTimeZonesInitialized() {
    try {
      final loc = tz.local;
      if (loc.name == 'UTC') {
        try {
          tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
        } catch (_) {}
      }
    } catch (_) {
      try {
        tz.initializeTimeZones();
        tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
      } catch (_) {}
    }
  }

  /// Initialize timezone database, notification channels, and flutter_local_notifications
  static Future<void> initialize({
    FlutterLocalNotificationsPlugin? plugin,
    bool requestPermissions = false,
  }) async {
    if (plugin != null) {
      _localNotifications = plugin;
    }

    // 1. Initialize Timezones using device timezone via flutter_timezone (fall back to Asia/Kolkata)
    try {
      tz.initializeTimeZones();
      final info = await FlutterTimezone.getLocalTimezone();
      final tzIdentifier = info.identifier;
      tz.setLocalLocation(tz.getLocation(tzIdentifier));
    } catch (e) {
      debugPrint('DEBUG: [NotificationService] Failed to set device timezone ($e), falling back to Asia/Kolkata');
      try {
        tz.initializeTimeZones();
        tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
      } catch (_) {}
    }
    debugPrint('DEBUG: [NotificationService] Timezone initialized. tz.local.name = ${tz.local.name}');

    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings();
      const initSettings = InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
        macOS: darwinInit,
      );

      await _localNotifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) async {
          debugPrint('DEBUG: Notification tapped: payload=${response.payload}');
          await handleNotificationTap(response.payload);
        },
      );

      if (!kIsWeb && Platform.isAndroid) {
        final androidPlugin = _localNotifications
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();

        if (androidPlugin != null) {
          // Delete old legacy channels on startup
          const oldChannels = [
            'high_importance_channel',
            'reminder_channel_personal_v1',
            'reminder_channel_work_study_v1',
            'reminder_channel_medicine_v1',
          ];
          for (final oldId in oldChannels) {
            try {
              await androidPlugin.deleteNotificationChannel(oldId);
            } catch (e) {
              debugPrint('DEBUG: [NotificationService] Error deleting old channel $oldId: $e');
            }
          }

          // Register all 12 dynamic channels upfront
          for (final channel in getAllNotificationChannels()) {
            try {
              await androidPlugin.createNotificationChannel(channel);
            } catch (e) {
              debugPrint('DEBUG: [NotificationService] Error creating channel ${channel.id}: $e');
            }
          }

          // Only request runtime permissions if explicitly requested (never before first screen)
          if (requestPermissions) {
            try {
              await androidPlugin.requestNotificationsPermission();
            } catch (_) {}
            try {
              await androidPlugin.requestExactAlarmsPermission();
            } catch (_) {}
          }
        }
      }

      // Initialize AlarmService
      try {
        await AlarmService.initialize();
      } catch (e) {
        debugPrint('DEBUG: Error initializing AlarmService: $e');
      }

      // Initialize Text-To-Speech engine
      try {
        await TtsService.initialize();
      } catch (_) {}

      _isInitialized = true;
    } catch (e) {
      debugPrint('DEBUG: Error initializing NotificationService: $e');
    }
  }

  /// Checks if notifications are enabled at the OS level
  static Future<bool> areNotificationsEnabled() async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final androidPlugin = _localNotifications
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        final enabled = await androidPlugin?.areNotificationsEnabled();
        return enabled ?? true;
      } catch (_) {}
    }
    return true;
  }

  /// Requests notification permission from Android OS
  static Future<bool> requestNotificationPermission() async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final androidPlugin = _localNotifications
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        final res = await androidPlugin?.requestNotificationsPermission();
        return res ?? false;
      } catch (_) {}
    }
    return true;
  }

  /// Requests runtime permissions (POST_NOTIFICATIONS, EXACT_ALARM) after the first screen is interactive
  static Future<void> requestAllPermissions() async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final androidPlugin = _localNotifications
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        if (androidPlugin != null) {
          final notifs = await androidPlugin.areNotificationsEnabled();
          if (notifs == false) {
            await androidPlugin.requestNotificationsPermission();
          }
          final canExact = await androidPlugin.canScheduleExactNotifications();
          if (canExact == false) {
            await androidPlugin.requestExactAlarmsPermission();
          }
        }
      } catch (e) {
        debugPrint('DEBUG: [NotificationService] requestAllPermissions error: $e');
      }
    }
  }

  /// 32-bit FNV-1a deterministic hash implementation
  static int fnv1a32(String input) {
    int hash = 0x811c9dc5;
    final bytes = utf8.encode(input);
    for (final b in bytes) {
      hash ^= b;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }

  /// Generate a deterministic base 32-bit positive integer from reminder ID
  static int getBaseNotificationId(String reminderId) {
    if (reminderId.isEmpty) return 0;
    final hash = fnv1a32(reminderId).abs();
    // Modulo 200,000,000 guarantees (baseId * 10 + 9) fits within a signed 32-bit int (<= 2,000,000,099)
    return hash % 200000000;
  }

  /// Generate a unique notification ID for a specific day slot (0..7)
  static int getNotificationId(String reminderId, int daySlot) {
    return getBaseNotificationId(reminderId) * 10 + (daySlot % 10);
  }

  static DateTime? _testNow;

  /// Optional clock override for deterministic scheduling unit tests
  @visibleForTesting
  static set testNow(DateTime? now) => _testNow = now;

  static tz.TZDateTime _nowTz() {
    _ensureTimeZonesInitialized();
    final override = _testNow;
    if (override != null) {
      return tz.TZDateTime(
        tz.local,
        override.year,
        override.month,
        override.day,
        override.hour,
        override.minute,
        override.second,
      );
    }
    return tz.TZDateTime.now(tz.local);
  }

  static tz.TZDateTime _effectiveStartAnchor(
    tz.TZDateTime now,
    DateTime? startDate,
  ) {
    if (startDate == null) return now;
    final startDay = tz.TZDateTime(
      tz.local,
      startDate.year,
      startDate.month,
      startDate.day,
    );
    return startDay.isAfter(now) ? startDay : now;
  }

  /// Calculates the next TZDateTime instance for a specific weekday (1..7) at [time],
  /// never earlier than [startDate] (if supplied).
  static tz.TZDateTime nextInstanceOfWeekdayAndTime(
    int weekday,
    TimeOfDay time, {
    DateTime? relativeTo,
    DateTime? startDate,
  }) {
    _ensureTimeZonesInitialized();
    final now = relativeTo != null
        ? tz.TZDateTime(
            tz.local,
            relativeTo.year,
            relativeTo.month,
            relativeTo.day,
            relativeTo.hour,
            relativeTo.minute,
            relativeTo.second,
          )
        : _nowTz();
    final anchor = _effectiveStartAnchor(now, startDate);

    tz.TZDateTime scheduledDate = tz.TZDateTime(
      tz.local,
      anchor.year,
      anchor.month,
      anchor.day,
      time.hour,
      time.minute,
    );

    // Advance by calendar days so wall-clock time stays consistent across DST
    while (scheduledDate.weekday != weekday || scheduledDate.isBefore(anchor)) {
      scheduledDate = tz.TZDateTime(
        tz.local,
        scheduledDate.year,
        scheduledDate.month,
        scheduledDate.day + 1,
        time.hour,
        time.minute,
      );
    }

    return scheduledDate;
  }

  /// Calculates the next TZDateTime instance for a daily time,
  /// never earlier than [startDate] (if supplied).
  static tz.TZDateTime nextInstanceOfTime(
    TimeOfDay time, {
    DateTime? relativeTo,
    DateTime? startDate,
  }) {
    _ensureTimeZonesInitialized();
    final now = relativeTo != null
        ? tz.TZDateTime(
            tz.local,
            relativeTo.year,
            relativeTo.month,
            relativeTo.day,
            relativeTo.hour,
            relativeTo.minute,
            relativeTo.second,
          )
        : _nowTz();
    final anchor = _effectiveStartAnchor(now, startDate);

    tz.TZDateTime scheduledDate = tz.TZDateTime(
      tz.local,
      anchor.year,
      anchor.month,
      anchor.day,
      time.hour,
      time.minute,
    );

    if (scheduledDate.isBefore(anchor)) {
      scheduledDate = tz.TZDateTime(
        tz.local,
        scheduledDate.year,
        scheduledDate.month,
        scheduledDate.day + 1,
        time.hour,
        time.minute,
      );
    }
    return scheduledDate;
  }

  /// Calculates the next [count] TZDateTime instances for a monthly reminder
  /// on [dayOfMonth] at [time], clamping days 29-31 to the last day of shorter
  /// months and returning to [dayOfMonth] in longer months.
  static List<tz.TZDateTime> upcomingMonthlyInstances(
    int dayOfMonth,
    TimeOfDay time, {
    DateTime? relativeTo,
    DateTime? startDate,
    int count = 6,
  }) {
    _ensureTimeZonesInitialized();
    final now = relativeTo != null
        ? tz.TZDateTime(
            tz.local,
            relativeTo.year,
            relativeTo.month,
            relativeTo.day,
            relativeTo.hour,
            relativeTo.minute,
            relativeTo.second,
          )
        : _nowTz();
    final anchor = _effectiveStartAnchor(now, startDate);

    final results = <tz.TZDateTime>[];
    int year = anchor.year;
    int month = anchor.month;
    int maxDaysInMonth(int y, int m) => DateTime(y, m + 1, 0).day;

    while (results.length < count) {
      final safeDay = dayOfMonth > maxDaysInMonth(year, month)
          ? maxDaysInMonth(year, month)
          : dayOfMonth;
      final candidate = tz.TZDateTime(
        tz.local,
        year,
        month,
        safeDay,
        time.hour,
        time.minute,
      );
      if (!candidate.isBefore(anchor)) {
        results.add(candidate);
      }
      month++;
      if (month > 12) {
        month = 1;
        year++;
      }
    }
    return results;
  }

  /// Calculates the next TZDateTime instance for a monthly reminder on [dayOfMonth] at [time],
  /// never earlier than [startDate] (if supplied).
  static tz.TZDateTime nextInstanceOfMonthly(
    int dayOfMonth,
    TimeOfDay time, {
    DateTime? relativeTo,
    DateTime? startDate,
  }) {
    return upcomingMonthlyInstances(
      dayOfMonth,
      time,
      relativeTo: relativeTo,
      startDate: startDate,
      count: 1,
    ).first;
  }

  /// Schedules notifications for a reminder based on its category, date, time, and repeat configuration.
  /// Cancels any previous notifications for this reminder first to prevent duplicates.
  static Future<void> scheduleReminder(
    Reminder reminder, {
    Set<String>? pendingIds,
  }) async {
    _ensureTimeZonesInitialized();
    final id = reminder.id;
    if (id == null || id.isEmpty) {
      debugPrint('WARNING: [NotificationService] Cannot schedule reminder with null or empty ID (title: "${reminder.title}")');
      return;
    }

    // Requirement: When completed, cancel any scheduled notifications
    if (reminder.completed) {
      await cancelReminderNotifications(id);
      return;
    }

    // Pending completions must not re-arm alarms/notifications (applies to non-repeating reminders only)
    final rpt = reminder.repeat.trim().toLowerCase();
    final isNonRepeating = rpt.isEmpty || rpt == 'none';
    final effectivePendingIds = isNonRepeating
        ? (pendingIds ?? await PrefService.getPendingCompletionIds())
        : null;
    if (isNonRepeating && effectivePendingIds!.contains(id)) {
      await cancelReminderNotifications(id);
      return;
    }

    bool enabled = true;
    bool soundEnabled = true;
    bool vibrationEnabled = true;
    bool alarmModeEnabled = true;
    String timingPref = 'At time of event';
    try {
      enabled = await PrefService.getNotificationsEnabled();
      soundEnabled = await PrefService.getSoundEnabled();
      vibrationEnabled = await PrefService.getVibrationEnabled();
      alarmModeEnabled = await PrefService.getAlarmModeEnabled();
      timingPref = await PrefService.getReminderTiming();
    } catch (_) {}

    if (!enabled) {
      await cancelReminderNotifications(id);
      return;
    }

    int leadMinutes = 0;
    if (timingPref.contains('5 minutes')) {
      leadMinutes = 5;
    } else if (timingPref.contains('10 minutes')) {
      leadMinutes = 10;
    } else if (timingPref.contains('30 minutes')) {
      leadMinutes = 30;
    } else if (timingPref.contains('1 hour')) {
      leadMinutes = 60;
    } else if (timingPref.contains('1 day')) {
      leadMinutes = 1440;
    }

    // Check runtime permissions and exact alarm capability before scheduling
    AndroidScheduleMode scheduleMode = AndroidScheduleMode.alarmClock;
    if (!kIsWeb && Platform.isAndroid) {
      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        try {
          bool? canExact = await androidPlugin.canScheduleExactNotifications();
          if (canExact != true) {
            scheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;
          }
        } catch (e, stack) {
          debugPrint('DEBUG: [NotificationService] Error checking exact notifications permission: $e\n$stack');
          scheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;
        }
      }
    }

    // Prevent duplicate alerts: cancel local notification slots (0..8) and scheduled alarm occurrences (0..89) only.
    // Never cancel snooze (slot 99) or a ringing alarm here.
    try {
      final base = getBaseNotificationId(id);
      for (int slot = 0; slot <= 8; slot++) {
        await _localNotifications.cancel(base * 10 + slot);
      }
    } catch (e) {
      debugPrint('DEBUG: Error cancelling local notification slots for $id: $e');
    }
    await AlarmService.cancelScheduledOccurrences(id);

    final rawTitle = reminder.fullTitle.isNotEmpty ? reminder.fullTitle : reminder.title;
    final title = rawTitle.trim().isNotEmpty ? rawTitle.trim() : 'Reminder';
    final body = reminder.description.isNotEmpty
        ? reminder.description
        : (reminder.category.toLowerCase() == 'medicine'
            ? 'Time to take your scheduled medication'
            : 'Scheduled reminder alert');

    // Retrieve category-tailored configuration (channels, custom sound, vibration pattern)
    final catConfig = getCategoryConfig(
      category: reminder.category,
      title: reminder.title,
      priority: reminder.priority,
      soundEnabled: soundEnabled,
      vibrationEnabled: vibrationEnabled,
      alarmModeEnabled: alarmModeEnabled,
    );

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        catConfig.channel.id,
        catConfig.channel.name,
        channelDescription: catConfig.channel.description,
        importance: catConfig.channel.importance,
        priority: catConfig.priority,
        playSound: soundEnabled,
        sound: catConfig.sound,
        enableVibration: vibrationEnabled,
        vibrationPattern: catConfig.vibrationPattern,
        audioAttributesUsage: catConfig.audioAttributesUsage,
        visibility: NotificationVisibility.public,
        category: (catConfig.isMedicine ||
                alarmModeEnabled ||
                reminder.priority.toLowerCase() == 'high')
            ? AndroidNotificationCategory.alarm
            : AndroidNotificationCategory.reminder,
        additionalFlags: (catConfig.isMedicine || (alarmModeEnabled && reminder.priority.toLowerCase() == 'high'))
            ? Int32List.fromList(<int>[4]) // FLAG_INSISTENT: sound repeats until user responds
            : null,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: soundEnabled,
        sound: catConfig.isMedicine
            ? 'medicine_alarm.wav'
            : catConfig.sound != null
                ? 'work_chime.wav'
                : null,
      ),
    );

    final encodedTitle = Uri.encodeComponent(title);
    final encodedDesc = Uri.encodeComponent(body);
    final encodedCat = Uri.encodeComponent(reminder.category);
    final basePayload =
        'reminder_id=$id&category=$encodedCat&title=$encodedTitle&description=$encodedDesc&is_medicine=${catConfig.isMedicine}';

    Future<void> logScheduled(int notifId, tz.TZDateTime scheduledDate, String repeatType) async {
      try {
        final pending = await _localNotifications.pendingNotificationRequests();
        debugPrint(
          'DEBUG: [NotificationService] Scheduled notification (id: $notifId, repeat: $repeatType) for "$title" at $scheduledDate (offset: ${scheduledDate.timeZoneOffset}). Total pending requests: ${pending.length}',
        );
      } catch (err) {
        debugPrint(
          'DEBUG: [NotificationService] Scheduled notification (id: $notifId, repeat: $repeatType) for "$title" at $scheduledDate (offset: ${scheduledDate.timeZoneOffset})',
        );
      }
    }

    Future<void> scheduleEarlyAlert(tz.TZDateTime scheduledDate, int earlySlot) async {
      if (leadMinutes <= 0) return;
      final earlyDate = scheduledDate.subtract(Duration(minutes: leadMinutes));
      final tzNow = _nowTz();
      if (earlyDate.isAfter(tzNow)) {
        final earlyNotifId = getNotificationId(id, earlySlot);
        final earlyTitle = '[Upcoming in $leadMinutes min] $title';
        await _localNotifications.zonedSchedule(
          earlyNotifId,
          earlyTitle,
          body,
          earlyDate,
          details,
          androidScheduleMode: scheduleMode,
          payload: '$basePayload&early=true',
        );
        await logScheduled(earlyNotifId, earlyDate, 'Early(lead=$leadMinutes min)');
      }
    }

    final tzNow = _nowTz();
    final todayDay = tz.TZDateTime(tz.local, tzNow.year, tzNow.month, tzNow.day);
    final startDay = tz.TZDateTime(
      tz.local,
      reminder.date.year,
      reminder.date.month,
      reminder.date.day,
    );
    final startsInFuture = startDay.isAfter(todayDay);

    // If Alarm Mode is ON: schedule full-screen looping alarm via AlarmService
    if (alarmModeEnabled) {
      await AlarmService.scheduleReminderAlarm(reminder, pendingIds: effectivePendingIds);

      // Cancel local notifications main-time slots (0..7) to avoid duplicate alerts at main time
      try {
        final base = getBaseNotificationId(id);
        for (int slot = 0; slot <= 7; slot++) {
          await _localNotifications.cancel(base * 10 + slot);
        }
      } catch (e) {
        debugPrint('DEBUG: [NotificationService] Note cancelling local slots for $id: $e');
      }

      // Schedule companion "before" lead-time notification if configured (slot 8)
      if (leadMinutes > 0) {
        if (RepeatUtil.isCustomRepeat(reminder.repeat)) {
          final days = RepeatUtil.parseCustomRepeatDays(reminder.repeat);
          for (final day in days) {
            final scheduledDate = nextInstanceOfWeekdayAndTime(
              day,
              reminder.time,
              startDate: reminder.date,
            );
            await scheduleEarlyAlert(scheduledDate, day);
          }
        } else if (reminder.repeat == 'Daily') {
          final scheduledDate = nextInstanceOfTime(
            reminder.time,
            startDate: reminder.date,
          );
          await scheduleEarlyAlert(scheduledDate, 8);
        } else if (reminder.repeat == 'Weekly') {
          final day = reminder.date.weekday;
          final scheduledDate = nextInstanceOfWeekdayAndTime(
            day,
            reminder.time,
            startDate: reminder.date,
          );
          await scheduleEarlyAlert(scheduledDate, 8);
        } else if (reminder.repeat == 'Monthly') {
          final scheduledDate = nextInstanceOfMonthly(
            reminder.date.day,
            reminder.time,
            startDate: reminder.date,
          );
          await scheduleEarlyAlert(scheduledDate, 8);
        } else {
          final scheduledDate = tz.TZDateTime(
            tz.local,
            reminder.date.year,
            reminder.date.month,
            reminder.date.day,
            reminder.time.hour,
            reminder.time.minute,
          );
          if (scheduledDate.isAfter(tzNow)) {
            await scheduleEarlyAlert(scheduledDate, 7);
          }
        }
      }
      return;
    }

    // Alarm mode is OFF -> cancel any existing alarms and schedule normal notifications
    await AlarmService.cancelAllForReminder(id);

    try {
      if (RepeatUtil.isCustomRepeat(reminder.repeat)) {
        final days = RepeatUtil.parseCustomRepeatDays(reminder.repeat);
        if (!startsInFuture) {
          // Active now or already started: register weekly repeating per day
          for (final day in days) {
            final notifId = getNotificationId(id, day);
            final scheduledDate = nextInstanceOfWeekdayAndTime(
              day,
              reminder.time,
              startDate: reminder.date,
            );

            await _localNotifications.zonedSchedule(
              notifId,
              title,
              body,
              scheduledDate,
              details,
              androidScheduleMode: scheduleMode,
              matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
              payload: '$basePayload&day=$day',
            );
            await logScheduled(notifId, scheduledDate, 'Custom(day=$day)');
            await scheduleEarlyAlert(scheduledDate, day);
          }
        } else if (days.isNotEmpty) {
          // Starts in the future: schedule concrete dates across slots 0..7 so OS
          // does not fire before startDate using matchDateTimeComponents.
          final anchor = _effectiveStartAnchor(tzNow, reminder.date);
          final selectedSet = days.toSet();
          final futureOccurrences = <tz.TZDateTime>[];
          for (int i = 0; i < 56 && futureOccurrences.length < 8; i++) {
            final candidate = tz.TZDateTime(
              tz.local,
              anchor.year,
              anchor.month,
              anchor.day + i,
              reminder.time.hour,
              reminder.time.minute,
            );
            if (!candidate.isBefore(anchor) &&
                selectedSet.contains(candidate.weekday)) {
              futureOccurrences.add(candidate);
            }
          }
          for (int i = 0; i < futureOccurrences.length; i++) {
            final occ = futureOccurrences[i];
            final notifId = getNotificationId(id, i);
            await _localNotifications.zonedSchedule(
              notifId,
              title,
              body,
              occ,
              details,
              androidScheduleMode: scheduleMode,
              payload: '$basePayload&day=${occ.weekday}',
            );
            await logScheduled(notifId, occ, 'CustomFuture(slot=$i)');
          }
          if (futureOccurrences.isNotEmpty) {
            await scheduleEarlyAlert(futureOccurrences.first, 8);
          }
        }
      } else if (reminder.repeat == 'Daily') {
        final firstDate = nextInstanceOfTime(
          reminder.time,
          startDate: reminder.date,
        );
        if (!startsInFuture) {
          final notifId = getNotificationId(id, 0);
          await _localNotifications.zonedSchedule(
            notifId,
            title,
            body,
            firstDate,
            details,
            androidScheduleMode: scheduleMode,
            matchDateTimeComponents: DateTimeComponents.time,
            payload: '$basePayload&repeat=Daily',
          );
          await logScheduled(notifId, firstDate, 'Daily');
          await scheduleEarlyAlert(firstDate, 8);
        } else {
          // Future start date: schedule first 8 daily slots without matchDateTimeComponents
          for (int i = 0; i < 8; i++) {
            final occ = tz.TZDateTime(
              tz.local,
              firstDate.year,
              firstDate.month,
              firstDate.day + i,
              reminder.time.hour,
              reminder.time.minute,
            );
            final notifId = getNotificationId(id, i);
            await _localNotifications.zonedSchedule(
              notifId,
              title,
              body,
              occ,
              details,
              androidScheduleMode: scheduleMode,
              payload: '$basePayload&repeat=Daily',
            );
            await logScheduled(notifId, occ, 'DailyFuture(slot=$i)');
          }
          await scheduleEarlyAlert(firstDate, 8);
        }
      } else if (reminder.repeat == 'Weekly') {
        final day = reminder.date.weekday;
        final firstDate = nextInstanceOfWeekdayAndTime(
          day,
          reminder.time,
          startDate: reminder.date,
        );
        if (!startsInFuture) {
          final notifId = getNotificationId(id, day);
          await _localNotifications.zonedSchedule(
            notifId,
            title,
            body,
            firstDate,
            details,
            androidScheduleMode: scheduleMode,
            matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
            payload: '$basePayload&repeat=Weekly',
          );
          await logScheduled(notifId, firstDate, 'Weekly');
          await scheduleEarlyAlert(firstDate, 8);
        } else {
          // Future start date: schedule first 8 weekly slots without matchDateTimeComponents
          for (int i = 0; i < 8; i++) {
            final occ = tz.TZDateTime(
              tz.local,
              firstDate.year,
              firstDate.month,
              firstDate.day + (i * 7),
              reminder.time.hour,
              reminder.time.minute,
            );
            final notifId = getNotificationId(id, i);
            await _localNotifications.zonedSchedule(
              notifId,
              title,
              body,
              occ,
              details,
              androidScheduleMode: scheduleMode,
              payload: '$basePayload&repeat=Weekly',
            );
            await logScheduled(notifId, occ, 'WeeklyFuture(slot=$i)');
          }
          await scheduleEarlyAlert(firstDate, 8);
        }
      } else if (reminder.repeat == 'Monthly') {
        // Months shorter than 29/30/31 days cannot use DateTimeComponents.dayOfMonthAndTime
        // because OS repeat locks a fixed day-of-month or skips shorter months.
        // Future start dates also require concrete schedules to prevent firing early.
        if (reminder.date.day >= 29 || startsInFuture) {
          final occurrences = upcomingMonthlyInstances(
            reminder.date.day,
            reminder.time,
            startDate: reminder.date,
            count: 6,
          );
          for (int i = 0; i < occurrences.length; i++) {
            final occ = occurrences[i];
            final notifId = getNotificationId(id, i);
            await _localNotifications.zonedSchedule(
              notifId,
              title,
              body,
              occ,
              details,
              androidScheduleMode: scheduleMode,
              payload: '$basePayload&repeat=Monthly',
            );
            await logScheduled(notifId, occ, 'MonthlyClamped(slot=$i)');
          }
          if (occurrences.isNotEmpty) {
            await scheduleEarlyAlert(occurrences.first, 8);
          }
        } else {
          final notifId = getNotificationId(id, 0);
          final scheduledDate = nextInstanceOfMonthly(
            reminder.date.day,
            reminder.time,
            startDate: reminder.date,
          );

          await _localNotifications.zonedSchedule(
            notifId,
            title,
            body,
            scheduledDate,
            details,
            androidScheduleMode: scheduleMode,
            matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
            payload: '$basePayload&repeat=Monthly',
          );
          await logScheduled(notifId, scheduledDate, 'Monthly');
          await scheduleEarlyAlert(scheduledDate, 8);
        }
      } else {
        // One-time reminder ('None' or specific date)
        final scheduledDate = tz.TZDateTime(
          tz.local,
          reminder.date.year,
          reminder.date.month,
          reminder.date.day,
          reminder.time.hour,
          reminder.time.minute,
        );

        if (scheduledDate.isAfter(tzNow)) {
          final notifId = getNotificationId(id, 0);
          await _localNotifications.zonedSchedule(
            notifId,
            title,
            body,
            scheduledDate,
            details,
            androidScheduleMode: scheduleMode,
            payload: '$basePayload&repeat=None',
          );
          await logScheduled(notifId, scheduledDate, 'None');
          await scheduleEarlyAlert(scheduledDate, 7);
        } else {
          debugPrint('WARNING: [NotificationService] One-time reminder "$title" (id: $id) is in the past ($scheduledDate vs now: $tzNow); not scheduling.');
        }
      }
    } catch (e, stackTrace) {
      debugPrint('ERROR: [NotificationService] Failed to schedule reminder "$title" (id: $id): $e\n$stackTrace');
    }
  }

  /// Cancels all scheduled notification slots (0 through 8) and alarms (0..99) for a given reminder ID.
  static Future<void> cancelReminderNotifications(String reminderId) async {
    if (reminderId.isEmpty) return;
    try {
      final base = getBaseNotificationId(reminderId);
      for (int slot = 0; slot <= 8; slot++) {
        await _localNotifications.cancel(base * 10 + slot);
      }
      await AlarmService.cancelAllForReminder(reminderId);
    } catch (e) {
      debugPrint('DEBUG: Error cancelling notifications for $reminderId: $e');
    }
  }

  /// Top-up for a single reminder by ID.
  /// Looks up the reminder in cache / backend, and re-arms it if active.
  static Future<void> rescheduleReminderById(String reminderId) async {
    if (reminderId.isEmpty) return;
    try {
      final pendingIds = await PrefService.getPendingCompletionIds();
      final uid = await PrefService.getUserId();
      if (uid == null || uid.isEmpty) return;
      final cached = await PrefService.getCachedRemindersRaw(uid);
      bool found = false;
      for (final item in cached) {
        final itemId = (item['id'] ?? item['reminderId'] ?? '').toString();
        if (itemId == reminderId) {
          found = true;
          final r = Reminder.fromMap(item);
          final rpt = r.repeat.trim().toLowerCase();
          final isNonRepeating = rpt.isEmpty || rpt == 'none';
          if (isNonRepeating && pendingIds.contains(reminderId)) {
            await cancelReminderNotifications(reminderId);
            return;
          }
          if (!r.completed) {
            await scheduleReminder(r, pendingIds: pendingIds);
          } else {
            await cancelReminderNotifications(reminderId);
          }
          break;
        }
      }
      if (!found && pendingIds.contains(reminderId)) {
        final pendingList = await PrefService.getPendingCompletions();
        final match = pendingList.firstWhere(
          (p) => p['reminderId']?.toString() == reminderId,
          orElse: () => <String, dynamic>{},
        );
        final payload = match['payload'] is Map
            ? Map<String, dynamic>.from(match['payload'] as Map)
            : <String, dynamic>{};
        final rpt = (payload['repeat'] ?? 'None').toString().trim().toLowerCase();
        if (rpt.isEmpty || rpt == 'none') {
          await cancelReminderNotifications(reminderId);
        }
      }
    } catch (e) {
      debugPrint('DEBUG: Error in rescheduleReminderById for $reminderId: $e');
    }
  }

  /// Cancel all active notifications and alarms on the device
  static Future<void> cancelAll() async {
    try {
      await _localNotifications.cancelAll();
      await AlarmService.cancelAll();
    } catch (e) {
      debugPrint('DEBUG: Error cancelling all notifications and alarms: $e');
    }
  }

  /// Reschedules all active reminders for the current logged-in user with current sound/vibration preferences.
  /// Must be idempotent and must never cancel a pending snooze or a ringing alarm.
  /// Only reminders with completed == false are scheduled.
  static Future<void> rescheduleAllActiveReminders() async {
    try {
      final uid = await PrefService.getUserId();
      if (uid == null || uid.isEmpty) {
        debugPrint('DEBUG: [NotificationService] rescheduleAllActiveReminders: No active user session');
        return;
      }

      // Take pending completions set ONCE per run
      final pendingIds = await PrefService.getPendingCompletionIds();

      List<dynamic> items = [];
      bool fetchedAuthoritatively = false;
      try {
        final fetchResult = await PrefService.fetchRemindersWithStatus(userId: uid);
        fetchedAuthoritatively = fetchResult.success;
        if (fetchResult.success) {
          items = fetchResult.reminders;
        }
      } catch (e) {
        debugPrint('DEBUG: [NotificationService] Could not fetch reminders from API: $e. Falling back to cache.');
      }
      if (!fetchedAuthoritatively && items.isEmpty) {
        items = await PrefService.getCachedRemindersRaw(uid);
      }

      int count = 0;
      final Set<String> validActiveIds = {};
      for (final item in items) {
        Reminder? reminder;
        bool isCompleted = false;
        String itemId = '';
        String repeatStr = 'None';

        if (item is Reminder) {
          reminder = item;
          isCompleted = reminder.completed;
          itemId = reminder.id ?? '';
          repeatStr = reminder.repeat;
        } else if (item is Map<String, dynamic>) {
          reminder = Reminder.fromMap(item);
          isCompleted = reminder.completed;
          itemId = reminder.id ?? '';
          repeatStr = reminder.repeat;
        } else {
          // BackendReminder object
          itemId = item.id;
          isCompleted = item.completed;
          repeatStr = item.repeat;
          if (!isCompleted && itemId.isNotEmpty) {
            reminder = Reminder(
              id: item.id,
              userId: item.userId,
              title: item.title,
              description: item.description,
              category: item.category,
              priority: item.priority,
              date: HomeScreen.parseDate(item.date),
              time: HomeScreen.parseTime(item.time),
              repeat: item.repeat,
              completed: item.completed,
              createdAt: item.createdAt,
              updatedAt: item.updatedAt,
            );
          }
        }

        final rpt = repeatStr.trim().toLowerCase();
        final isNonRepeating = rpt.isEmpty || rpt == 'none';
        if (isNonRepeating && itemId.isNotEmpty && pendingIds.contains(itemId)) {
          await cancelReminderNotifications(itemId);
          continue;
        }

        if (reminder != null && !isCompleted && itemId.isNotEmpty) {
          validActiveIds.add(itemId);
          await scheduleReminder(reminder, pendingIds: pendingIds);
          count++;
        } else if (isCompleted && itemId.isNotEmpty) {
          await cancelReminderNotifications(itemId);
        }
      }

      if (fetchedAuthoritatively || items.isNotEmpty) {
        await AlarmService.pruneOrphanedAlarms(validActiveIds);
      }
      if (kDebugMode) {
        debugPrint('[Settings] Rescheduled $count active reminders');
      }
    } catch (e, stack) {
      debugPrint('ERROR: [NotificationService] Error in rescheduleAllActiveReminders: $e\n$stack');
    }
  }

  /// Triggers an immediate local notification (useful for testing category sounds, vibration, and TTS)
  static Future<void> showImmediateNotification(Reminder reminder) async {
    final title = reminder.title.isNotEmpty ? reminder.title : 'Reminder';
    final body = reminder.description.isNotEmpty
        ? reminder.description
        : (reminder.category.toLowerCase() == 'medicine'
            ? 'Medicine alert: Please take your scheduled medicine'
            : 'Immediate reminder alert');

    bool enabled = true;
    bool soundEnabled = true;
    bool vibrationEnabled = true;
    bool alarmModeEnabled = true;
    try {
      enabled = await PrefService.getNotificationsEnabled();
      soundEnabled = await PrefService.getSoundEnabled();
      vibrationEnabled = await PrefService.getVibrationEnabled();
      alarmModeEnabled = await PrefService.getAlarmModeEnabled();
    } catch (_) {}

    if (!enabled) {
      return;
    }

    final catConfig = getCategoryConfig(
      category: reminder.category,
      title: reminder.title,
      priority: reminder.priority,
      soundEnabled: soundEnabled,
      vibrationEnabled: vibrationEnabled,
      alarmModeEnabled: alarmModeEnabled,
    );

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        catConfig.channel.id,
        catConfig.channel.name,
        channelDescription: catConfig.channel.description,
        importance: catConfig.channel.importance,
        priority: catConfig.priority,
        playSound: soundEnabled,
        sound: catConfig.sound,
        enableVibration: vibrationEnabled,
        vibrationPattern: catConfig.vibrationPattern,
        audioAttributesUsage: catConfig.audioAttributesUsage,
        visibility: NotificationVisibility.public,
        category: (catConfig.isMedicine ||
                alarmModeEnabled ||
                reminder.priority.toLowerCase() == 'high')
            ? AndroidNotificationCategory.alarm
            : AndroidNotificationCategory.reminder,
        additionalFlags: (catConfig.isMedicine || (alarmModeEnabled && reminder.priority.toLowerCase() == 'high'))
            ? Int32List.fromList(<int>[4]) // FLAG_INSISTENT: repeat until dismissed
            : null,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: soundEnabled,
        sound: catConfig.isMedicine
            ? 'medicine_alarm.wav'
            : catConfig.sound != null
                ? 'work_chime.wav'
                : null,
      ),
    );

    final encodedTitle = Uri.encodeComponent(title);
    final encodedCat = Uri.encodeComponent(reminder.category);
    final payload =
        'reminder_id=${reminder.id ?? "test"}&category=$encodedCat&title=$encodedTitle&is_medicine=${catConfig.isMedicine}';

    await _localNotifications.show(
      getBaseNotificationId(reminder.id ?? 'test_id'),
      title,
      body,
      details,
      payload: payload,
    );

    // If spoken reminder is enabled for this category, speak
    await TtsService.speakReminder(category: reminder.category, title: title);
  }

  /// Displays an immediate local notification using the dynamic Work & Study channel matching user settings.
  static Future<bool> showTestWorkStudyNotification() async {
    try {
      if (!_isInitialized) {
        debugPrint('DEBUG: [NotificationService] Service not initialized, initializing now...');
        await initialize();
      }

      bool soundEnabled = true;
      bool vibrationEnabled = true;
      try {
        soundEnabled = await PrefService.getSoundEnabled();
        vibrationEnabled = await PrefService.getVibrationEnabled();
      } catch (_) {}

      final catConfig = getCategoryConfig(
        category: 'Work',
        title: 'Notification Test',
        soundEnabled: soundEnabled,
        vibrationEnabled: vibrationEnabled,
      );

      const int testNotificationId = 888888;
      const String title = 'Notification Test';
      const String body = 'Smart Reminder notification test';

      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          catConfig.channel.id,
          catConfig.channel.name,
          channelDescription: catConfig.channel.description,
          importance: catConfig.channel.importance,
          priority: Priority.high,
          playSound: soundEnabled,
          sound: catConfig.sound,
          enableVibration: vibrationEnabled,
          vibrationPattern: catConfig.vibrationPattern,
          audioAttributesUsage: catConfig.audioAttributesUsage,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: soundEnabled,
          sound: catConfig.sound != null ? 'work_chime.wav' : null,
        ),
      );

      final encodedTitle = Uri.encodeComponent(title);
      final encodedCat = Uri.encodeComponent('Work');
      final payload = 'reminder_id=dev_test&category=$encodedCat&title=$encodedTitle&is_medicine=false';

      await _localNotifications.show(
        testNotificationId,
        title,
        body,
        details,
        payload: payload,
      );

      debugPrint('DEBUG: [NotificationService] Immediate test notification displayed successfully (id: $testNotificationId, channel: ${catConfig.channel.id})');
      return true;
    } catch (e, stackTrace) {
      debugPrint('DEBUG: [NotificationService] Exception displaying test notification: $e\n$stackTrace');
      return false;
    }
  }

  /// Schedules a test reminder 1 minute in the future using the real zonedSchedule path with a fixed ID
  static Future<bool> scheduleTestNotificationInOneMinute() async {
    try {
      if (!_isInitialized) {
        await initialize();
      }
      _ensureTimeZonesInitialized();
      final now = tz.TZDateTime.now(tz.local);
      final target = now.add(const Duration(minutes: 1));

      // Fixed ID prevents leftover duplicates when scheduling repeated tests
      final reminder = Reminder(
        id: 'fixed_test_1min',
        title: '1-Min Test Reminder',
        description: 'Scheduled zoned notification test for Smart Reminder',
        category: 'Work',
        priority: 'High',
        date: DateTime(target.year, target.month, target.day),
        time: TimeOfDay(hour: target.hour, minute: target.minute),
        repeat: 'None',
        completed: false,
      );

      await scheduleReminder(reminder);
      debugPrint('DEBUG: [NotificationService] Test reminder scheduled in 1 minute at $target');
      return true;
    } catch (e, stackTrace) {
      debugPrint('ERROR: [NotificationService] Exception scheduling 1-min test notification: $e\n$stackTrace');
      return false;
    }
  }

  /// Fetches system debug information for diagnostics:
  /// tz.local.name, canScheduleExactNotifications, areNotificationsEnabled, and pendingNotificationRequests length
  static Future<Map<String, dynamic>> getDebugNotificationStatus() async {
    _ensureTimeZonesInitialized();
    final tzName = tz.local.name;
    bool? canExact;
    bool? notifsEnabled;
    int pendingCount = 0;

    if (!kIsWeb && Platform.isAndroid) {
      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        try {
          canExact = await androidPlugin.canScheduleExactNotifications();
        } catch (_) {}
        try {
          notifsEnabled = await androidPlugin.areNotificationsEnabled();
        } catch (_) {}
      }
    }

    bool fullScreenAllowed = true;
    try {
      final pending = await _localNotifications.pendingNotificationRequests();
      pendingCount = pending.length;
      final alarms = await AlarmService.getAlarms();
      pendingCount += alarms.length;
      fullScreenAllowed = await AlarmService.canUseFullScreenIntent();
    } catch (_) {}

    return {
      'timezone': tzName,
      'canExact': canExact,
      'notificationsEnabled': notifsEnabled,
      'fullScreenAllowed': fullScreenAllowed,
      'pendingCount': pendingCount,
    };
  }
}
