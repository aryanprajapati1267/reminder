import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:alarm/alarm.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../Screens/alarm_ring_screen.dart';
import '../Screens/home.dart';
import '../main.dart' show navigatorKey;
import '../utils/repeat_util.dart';
import 'notification_service.dart';
import 'pref_service.dart';
import 'tts_service.dart';

class AlarmService {
  static bool _isInitialized = false;
  static bool get isInitialized => _isInitialized;
  static Completer<void>? _initCompleter;

  static bool isMockMode = false;
  static final List<AlarmSettings> mockScheduledAlarms = [];
  static final List<int> mockCancelledAlarmIds = [];
  @visibleForTesting
  static final Set<int> mockRingingAlarmIds = {};

  static bool isRingScreenShowing = false;
  static int? activeRingAlarmId;

  static const MethodChannel _nativeAlarmChannel =
      MethodChannel('com.example.reminder/native_alarm');

  @visibleForTesting
  static bool? debugForceNativeAndroid;

  static bool get _useNativeAndroid =>
      !isMockMode && (debugForceNativeAndroid ?? (!kIsWeb && Platform.isAndroid));

  /// Enables mock mode for unit tests without native Alarm channels
  static void enableMockMode() {
    isMockMode = true;
    _isInitialized = true;
    _initCompleter = Completer<void>()..complete();
    mockScheduledAlarms.clear();
    mockCancelledAlarmIds.clear();
    mockRingingAlarmIds.clear();
    _recentInternalAlarmOps.clear();
    _activeAlarmReminderMap.clear();
    isRingScreenShowing = false;
    activeRingAlarmId = null;
    debugForceNativeAndroid = null;
  }

  /// Resets mock mode
  static void resetMock() {
    isMockMode = false;
    _isInitialized = false;
    _initCompleter = null;
    mockScheduledAlarms.clear();
    mockCancelledAlarmIds.clear();
    mockRingingAlarmIds.clear();
    _recentInternalAlarmOps.clear();
    _activeAlarmReminderMap.clear();
    isRingScreenShowing = false;
    activeRingAlarmId = null;
    debugForceNativeAndroid = null;
  }

  static const String _keyAlarmMetaPrefix = 'alarm_meta_';
  static StreamSubscription<AlarmSettings>? _ringSubscription;
  static StreamSubscription<int>? _updateSubscription;
  static final Map<int, DateTime> _recentInternalAlarmOps = {};
  static final Map<int, String> _activeAlarmReminderMap = {};

  static void _markInternalOp(int alarmId) {
    _recentInternalAlarmOps[alarmId] = DateTime.now();
  }

  static String _minuteKey(DateTime dt) =>
      '${dt.year}-${dt.month}-${dt.day}-${dt.hour}-${dt.minute}';

  /// Alarm ID calculation scheme fitting inside standard signed 32-bit integer.
  /// Slots 0..89 = scheduled occurrences, Slot 99 = the ONE snooze alarm of the reminder.
  static int alarmId(String reminderId, int slot) {
    final base = (NotificationService.getBaseNotificationId(reminderId).abs() % 20000000);
    return base * 100 + slot;
  }

  /// Ensures AlarmService is initialized before scheduling or snoozing
  static Future<void> ensureInitialized() async {
    if (_isInitialized) return;
    if (_initCompleter != null) {
      return _initCompleter!.future;
    }
    return initialize();
  }

  /// Initializes the Alarm plugin, listens to ringStream, and verifies cold-start alarms.
  static Future<void> initialize() async {
    if (_isInitialized) return;
    if (_initCompleter != null) return _initCompleter!.future;
    final completer = Completer<void>();
    _initCompleter = completer;

    try {
      if (_useNativeAndroid) {
        _nativeAlarmChannel.setMethodCallHandler(_handleNativeAlarmCall);
        await _cleanupLegacyPluginAlarms();
      } else if (!isMockMode) {
        await Alarm.init();
      }
      _isInitialized = true;
      debugPrint('[AlarmService] Initialized successfully');

      if (!_useNativeAndroid) {
        // Listen to alarm ring stream (iOS / macOS / mock)
        _ringSubscription?.cancel();
        _ringSubscription = Alarm.ringStream.stream.listen((alarmSettings) async {
          await _onAlarmRinging(alarmSettings);
        });

        // Listen to external stop / auto-stop events from native AlarmService (e.g. notification Stop action)
        _updateSubscription?.cancel();
        _updateSubscription = Alarm.updateStream.stream.listen((alarmId) {
          unawaited(_onAlarmUpdated(alarmId));
        });
      }

      // Check if any alarm is currently ringing on launch
      await checkActiveAlarms();

      // Top-up repeats after AlarmService initializes
      unawaited(NotificationService.rescheduleAllActiveReminders());

      completer.complete();
    } catch (e, stack) {
      debugPrint('ERROR: [AlarmService] Initialization failed: $e\n$stack');
      completer.completeError(e, stack);
      _initCompleter = null;
    }
  }

  static Future<void> _cleanupLegacyPluginAlarms() async {
    try {
      await Alarm.init();
      final legacyAlarms = await Alarm.getAlarms();
      if (legacyAlarms.isNotEmpty) {
        await Alarm.stopAll();
        debugPrint(
          '[AlarmService] Cleaned up ${legacyAlarms.length} legacy alarm plugin entries',
        );
      }
    } catch (e) {
      debugPrint('DEBUG: [AlarmService] Legacy cleanup skipped: $e');
    }
  }

  static AlarmSettings _alarmSettingsFromNativeMap(Map<String, dynamic> map) {
    final id = (map['id'] as num?)?.toInt() ?? 0;
    final millis = (map['triggerAtMillis'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;
    final title = (map['title']?.toString().trim().isNotEmpty == true)
        ? map['title'].toString().trim()
        : 'Reminder';
    final body = map['body']?.toString() ?? 'Scheduled reminder alert';
    final vibrate = map['vibrate'] as bool? ?? true;
    final loopAudio = map['loopAudio'] as bool? ?? true;
    final soundEnabled = map['soundEnabled'] as bool? ?? true;
    final volume = soundEnabled
        ? ((map['volume'] as num?)?.toDouble() ?? 1.0)
        : 0.0;
    final assetPath =
        map['assetAudioPath']?.toString() ?? 'assets/audio/medicine_alarm.wav';

    return AlarmSettings(
      id: id,
      dateTime: DateTime.fromMillisecondsSinceEpoch(millis),
      assetAudioPath: assetPath,
      loopAudio: loopAudio,
      vibrate: vibrate,
      volume: volume,
      fadeDuration: 0.0,
      warningNotificationOnKill: false,
      androidFullScreenIntent: true,
      notificationSettings: NotificationSettings(
        title: title,
        body: body,
        stopButton: 'Stop',
      ),
    );
  }

  static Future<void> _dismissRingScreenIfOpen(int stoppedId) async {
    if (stoppedId != -1 &&
        isRingScreenShowing &&
        activeRingAlarmId == stoppedId) {
      isRingScreenShowing = false;
      activeRingAlarmId = null;
      final nav = navigatorKey.currentState;
      if (nav != null && nav.canPop()) {
        nav.pop();
      }
      await TtsService.stop();
    }
  }

  static Future<dynamic> _handleNativeAlarmCall(MethodCall call) async {
    switch (call.method) {
      case 'onAlarmRang':
        final args = call.arguments;
        if (args is Map) {
          final map = Map<String, dynamic>.from(args);
          final id = (map['id'] as num?)?.toInt() ?? 0;
          final remId = map['reminderId']?.toString() ?? '';
          if (id != 0 && remId.isNotEmpty) {
            _activeAlarmReminderMap[id] = remId;
            await saveAlarmMetadata(id, {
              'reminderId': remId,
              'title': map['title']?.toString() ?? 'Reminder',
              'description': map['body']?.toString() ?? '',
              'category': map['category']?.toString() ?? 'Personal',
              'repeat': map['repeat']?.toString() ?? 'None',
              'isSnooze': map['isSnooze'] as bool? ?? false,
              if ((map['occurrence']?.toString() ?? '').isNotEmpty)
                'occurrence': map['occurrence'].toString(),
            });
          }
          await _onAlarmRinging(_alarmSettingsFromNativeMap(map));
        }
        return true;

      case 'onAlarmStopped':
        final args = call.arguments;
        if (args is Map) {
          final map = Map<String, dynamic>.from(args);
          final stoppedId = (map['alarmId'] as num?)?.toInt() ?? -1;
          String remId = map['reminderId']?.toString() ?? '';
          if (remId.isEmpty && stoppedId != -1) {
            remId = _activeAlarmReminderMap[stoppedId] ?? '';
            if (remId.isEmpty) {
              final meta = await getAlarmMetadata(stoppedId);
              remId = meta['reminderId']?.toString() ?? '';
            }
          }
          await _dismissRingScreenIfOpen(stoppedId);
          if (stoppedId != -1) {
            await clearAlarmMetadata(stoppedId);
          }
          if (remId.isNotEmpty) {
            unawaited(NotificationService.rescheduleReminderById(remId));
          }
        }
        return true;

      case 'onAlarmSnoozed':
        final args = call.arguments;
        if (args is Map) {
          final map = Map<String, dynamic>.from(args);
          final stoppedId = (map['stoppedAlarmId'] as num?)?.toInt() ?? -1;
          final snoozeId = (map['id'] as num?)?.toInt() ?? 0;
          final remId = map['reminderId']?.toString() ?? '';
          if (snoozeId != 0) {
            if (remId.isNotEmpty) {
              _activeAlarmReminderMap[snoozeId] = remId;
            }
            await saveAlarmMetadata(snoozeId, {
              'reminderId': remId,
              'title': (map['title']?.toString() ?? 'Reminder')
                  .replaceFirst(RegExp(r'^(?:\[Snoozed \d+ min\]\s*)+'), '')
                  .trim(),
              'description': map['body']?.toString() ?? '',
              'category': map['category']?.toString() ?? 'Personal',
              'isSnooze': true,
              if ((map['occurrence']?.toString() ?? '').isNotEmpty)
                'occurrence': map['occurrence'].toString(),
            });
          }
          await _dismissRingScreenIfOpen(stoppedId);
          if (remId.isNotEmpty) {
            unawaited(NotificationService.rescheduleReminderById(remId));
          }
        }
        return true;
    }
    return null;
  }

  /// Checks whether Android 14+ full-screen lock-screen alarm alerts are permitted.
  static Future<bool> canUseFullScreenIntent() async {
    if (!_useNativeAndroid) return true;
    try {
      final allowed = await _nativeAlarmChannel.invokeMethod<bool>('canUseFullScreenIntent');
      return allowed ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Opens the system settings screen for full-screen lock-screen alerts on Android 14+.
  static Future<void> openFullScreenIntentSettings() async {
    if (!_useNativeAndroid) return;
    try {
      await _nativeAlarmChannel.invokeMethod('openFullScreenIntentSettings');
    } catch (_) {}
  }

  /// Checks if any alarm is currently ringing or scheduled
  static Future<void> checkActiveAlarms() async {
    try {
      if (_useNativeAndroid) {
        final ringingMap =
            await _nativeAlarmChannel.invokeMapMethod<String, dynamic>('getRingingAlarm');
        if (ringingMap != null && ringingMap.isNotEmpty) {
          final settings = _alarmSettingsFromNativeMap(ringingMap);
          debugPrint('[AlarmService] Found actively ringing native alarm on launch: ${settings.id}');
          await _onAlarmRinging(settings);
          return;
        }
      }
      final alarms = await getAlarms();
      debugPrint('[AlarmService] Currently registered alarms: ${alarms.length}');
      for (final a in alarms) {
        if (await isRinging(a.id)) {
          debugPrint('[AlarmService] Found actively ringing alarm on launch: ${a.id}');
          await _onAlarmRinging(a);
          break;
        }
      }
    } catch (e) {
      debugPrint('DEBUG: [AlarmService] Error checking active alarms: $e');
    }
  }

  /// Handles external alarm stop / auto-stop notifications from native updateStream
  static Future<void> _onAlarmUpdated(int alarmId) async {
    try {
      final recent = _recentInternalAlarmOps[alarmId];
      if (recent != null && DateTime.now().difference(recent).inMilliseconds < 600) {
        return;
      }

      await Future.delayed(const Duration(milliseconds: 250));

      // Re-check recent internal ops after brief settle delay
      final recentAfter = _recentInternalAlarmOps[alarmId];
      if (recentAfter != null && DateTime.now().difference(recentAfter).inMilliseconds < 800) {
        return;
      }

      if (await isRinging(alarmId)) {
        return;
      }
      final alarms = await getAlarms();
      if (alarms.any((a) => a.id == alarmId)) {
        // Still scheduled/active, not stopped
        return;
      }

      String remId = _activeAlarmReminderMap[alarmId] ?? '';
      if (remId.isEmpty) {
        final meta = await getAlarmMetadata(alarmId);
        remId = meta['reminderId']?.toString() ?? '';
      }
      if (remId.isNotEmpty) {
        if (kDebugMode) {
          debugPrint('[AlarmFlow] external stop detected for alarm $alarmId (reminderId: $remId); running top-up');
        }
        await NotificationService.rescheduleReminderById(remId);
      }
    } catch (e) {
      debugPrint('DEBUG: [AlarmService] Error handling alarm update for $alarmId: $e');
    }
  }

  /// Handles an alarm ringing event
  static Future<void> _onAlarmRinging(AlarmSettings alarmSettings) async {
    try {
      if (kDebugMode) {
        debugPrint('[AlarmFlow] alarm rang: id=${alarmSettings.id}, time=${alarmSettings.dateTime}');
      }

      // Must not push a second ring screen for the same alarm (ringStream + checkActiveAlarms)
      if (isRingScreenShowing && activeRingAlarmId == alarmSettings.id) {
        debugPrint('[AlarmService] Ring screen already showing for alarm ${alarmSettings.id}; skipping duplicate push');
        return;
      }
      activeRingAlarmId = alarmSettings.id;

      // Read alarm metadata BEFORE anything else so occurrence DateTime is captured immediately
      final metadata = await getAlarmMetadata(alarmSettings.id);
      final reminderId = metadata['reminderId']?.toString() ?? '';
      if (reminderId.isNotEmpty) {
        _activeAlarmReminderMap[alarmSettings.id] = reminderId;
      }
      final DateTime? occurrenceAt = metadata['occurrence'] != null
          ? DateTime.tryParse(metadata['occurrence'].toString())
          : null;

      final category = metadata['category']?.toString() ?? 'Medicine';
      final title = metadata['title']?.toString().isNotEmpty == true
          ? metadata['title'].toString()
          : (alarmSettings.notificationSettings.title.isNotEmpty
              ? alarmSettings.notificationSettings.title
              : 'Reminder');
      final desc = metadata['description']?.toString() ??
          alarmSettings.notificationSettings.body;

      final isMedicine = category.trim().toLowerCase() == 'medicine' ||
          category.trim().toLowerCase() == 'medical';

      // Spoken medicine reminder TTS announcement (stays for Medicine only)
      if (isMedicine) {
        final ttsEnabled = await PrefService.getMedicineTtsEnabled();
        if (ttsEnabled) {
          await TtsService.speakMedicineReminder(medicineTitle: title);
        }
      }

      // If navigatorKey.currentState is null, retry every 250 ms for up to 5 s
      int waited = 0;
      while (navigatorKey.currentState == null && waited < 5000) {
        await Future.delayed(const Duration(milliseconds: 250));
        waited += 250;
      }

      if (navigatorKey.currentState == null) {
        debugPrint('ERROR: [AlarmService] navigatorKey.currentState is null after 5 s; cannot push ring screen');
        return;
      }

      // Guard splash navigation while push is happening
      isRingScreenShowing = true;

      // Open the AlarmRingScreen
      navigatorKey.currentState?.push(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (context) => AlarmRingScreen(
            alarmSettings: alarmSettings,
            title: title,
            description: desc,
            category: category,
            reminderId: reminderId,
            occurrenceAt: occurrenceAt,
          ),
        ),
      );
    } catch (e, stack) {
      isRingScreenShowing = false;
      debugPrint('ERROR: [AlarmService] Error handling ringing alarm: $e\n$stack');
    }
  }

  /// Pure function calculating upcoming occurrences for a reminder at or after [now]
  /// and at or after the reminder's own start (r.date + r.time).
  /// Uses calendar arithmetic (DateTime(y, m, d + i, h, min)), never Duration(days: i).
  static List<DateTime> upcomingOccurrences(Reminder r, {DateTime? now}) {
    final effectiveNow = now ?? DateTime.now();
    final reminderStart = DateTime(
      r.date.year,
      r.date.month,
      r.date.day,
      r.time.hour,
      r.time.minute,
    );

    final repeat = r.repeat.trim();
    final lowerRepeat = repeat.toLowerCase();

    // One-time reminder ('None')
    if (lowerRepeat == 'none' || repeat.isEmpty) {
      if (!reminderStart.isBefore(effectiveNow)) {
        return [reminderStart];
      }
      return [];
    }

    // Daily: next 14 occurrences, starting on the first day whose time is still ahead and that is on/after the start date.
    if (lowerRepeat == 'daily') {
      final occurrences = <DateTime>[];
      final startDay = DateTime(r.date.year, r.date.month, r.date.day);
      final currentDay = DateTime(effectiveNow.year, effectiveNow.month, effectiveNow.day);

      DateTime firstDay;
      if (currentDay.isAfter(startDay)) {
        final todayCandidate = DateTime(
          effectiveNow.year,
          effectiveNow.month,
          effectiveNow.day,
          r.time.hour,
          r.time.minute,
        );
        if (todayCandidate.isBefore(effectiveNow)) {
          firstDay = DateTime(effectiveNow.year, effectiveNow.month, effectiveNow.day + 1);
        } else {
          firstDay = currentDay;
        }
      } else {
        // startDay is today or in the future
        final startCandidate = DateTime(
          startDay.year,
          startDay.month,
          startDay.day,
          r.time.hour,
          r.time.minute,
        );
        if (startCandidate.isBefore(effectiveNow)) {
          firstDay = DateTime(startDay.year, startDay.month, startDay.day + 1);
        } else {
          firstDay = startDay;
        }
      }

      for (int i = 0; i < 14; i++) {
        occurrences.add(
          DateTime(firstDay.year, firstDay.month, firstDay.day + i, r.time.hour, r.time.minute),
        );
      }
      return occurrences;
    }

    // Weekly: weekday of r.date, next 8 occurrences, 7 calendar days apart.
    if (lowerRepeat == 'weekly') {
      final occurrences = <DateTime>[];
      final targetWeekday = r.date.weekday;
      final startDay = r.date.isAfter(effectiveNow)
          ? DateTime(r.date.year, r.date.month, r.date.day)
          : DateTime(effectiveNow.year, effectiveNow.month, effectiveNow.day);

      int diff = targetWeekday - startDay.weekday;
      if (diff < 0) diff += 7;
      DateTime candidateDay = DateTime(startDay.year, startDay.month, startDay.day + diff);
      DateTime candidate = DateTime(
        candidateDay.year,
        candidateDay.month,
        candidateDay.day,
        r.time.hour,
        r.time.minute,
      );

      if (candidate.isBefore(effectiveNow) || candidate.isBefore(reminderStart)) {
        candidateDay = DateTime(candidateDay.year, candidateDay.month, candidateDay.day + 7);
      }

      for (int i = 0; i < 8; i++) {
        occurrences.add(
          DateTime(
            candidateDay.year,
            candidateDay.month,
            candidateDay.day + (i * 7),
            r.time.hour,
            r.time.minute,
          ),
        );
      }
      return occurrences;
    }

    // Monthly: next 6 months using day-of-month r.date.day, clamped to the month length each month
    // (31 -> 28/29/30 in short months, back to 31 afterwards).
    if (lowerRepeat == 'monthly') {
      final occurrences = <DateTime>[];
      final targetDay = r.date.day;

      final startRef = effectiveNow.isAfter(reminderStart) ? effectiveNow : reminderStart;
      int year = startRef.year;
      int month = startRef.month;

      while (occurrences.length < 6) {
        final lastDayOfMonth = DateTime(year, month + 1, 0).day;
        final clampedDay = targetDay > lastDayOfMonth ? lastDayOfMonth : targetDay;
        final candidate = DateTime(year, month, clampedDay, r.time.hour, r.time.minute);

        if (!candidate.isBefore(effectiveNow) && !candidate.isBefore(reminderStart)) {
          occurrences.add(candidate);
        }

        month++;
        if (month > 12) {
          year++;
          month = 1;
        }
      }
      return occurrences;
    }

    // Custom: parse days with RepeatUtil.parseCustomRepeatDays;
    // include every date in the next 28 days whose weekday is selected; cap 60.
    // If no day can be parsed, log a WARNING and schedule nothing.
    if (RepeatUtil.isCustomRepeat(repeat)) {
      final selectedWeekdays = RepeatUtil.parseCustomRepeatDays(repeat);
      if (selectedWeekdays.isEmpty) {
        debugPrint('WARNING: [AlarmService] No valid weekdays parsed for custom repeat "$repeat"');
        return [];
      }
      final selectedSet = selectedWeekdays.toSet();
      final occurrences = <DateTime>[];

      final startDay = effectiveNow.isAfter(reminderStart)
          ? DateTime(effectiveNow.year, effectiveNow.month, effectiveNow.day)
          : DateTime(r.date.year, r.date.month, r.date.day);

      final todayCand = DateTime(
        startDay.year,
        startDay.month,
        startDay.day,
        r.time.hour,
        r.time.minute,
      );
      final int startOffset = todayCand.isBefore(effectiveNow) || todayCand.isBefore(reminderStart) ? 1 : 0;

      for (int i = startOffset; i < startOffset + 28; i++) {
        final candDay = DateTime(startDay.year, startDay.month, startDay.day + i);
        if (selectedSet.contains(candDay.weekday)) {
          final cand = DateTime(
            candDay.year,
            candDay.month,
            candDay.day,
            r.time.hour,
            r.time.minute,
          );
          if (!cand.isBefore(effectiveNow) && !cand.isBefore(reminderStart)) {
            occurrences.add(cand);
            if (occurrences.length >= 60) break;
          }
        }
      }
      return occurrences;
    }

    return [];
  }

  /// Schedules a full-screen looping alarm for a reminder.
  /// Calls cancelScheduledOccurrences first, skips ringing alarm IDs, and never touches slot 99.
  static Future<void> scheduleReminderAlarm(
    Reminder reminder, {
    Set<String>? pendingIds,
  }) async {
    final id = reminder.id;
    if (id == null || id.isEmpty) return;

    // Do not schedule alarms if master notifications switch is disabled or reminder is completed
    final notifsEnabled = await PrefService.getNotificationsEnabled();
    if (!notifsEnabled || reminder.completed) {
      await cancelAllForReminder(id);
      return;
    }

    // Pending completions must not re-arm alarms (applies to non-repeating reminders only)
    final rpt = reminder.repeat.trim().toLowerCase();
    final isNonRepeating = rpt.isEmpty || rpt == 'none';
    if (isNonRepeating) {
      final effectivePending = pendingIds ?? await PrefService.getPendingCompletionIds();
      if (effectivePending.contains(id)) {
        await cancelAllForReminder(id);
        if (kDebugMode) {
          debugPrint('[AlarmFlow] skip alarm schedule for pending-completed reminder $id');
        }
        return;
      }
    }

    final alarmMode = await PrefService.getAlarmModeEnabled();
    if (!alarmMode) {
      await cancelAllForReminder(id);
      return;
    }

    try {
      await ensureInitialized();
    } catch (e) {
      debugPrint('ERROR: [AlarmService] ensureInitialized failed: $e');
    }

    if (!_isInitialized && !isMockMode) {
      debugPrint('ERROR: [AlarmService] Cannot schedule alarms: AlarmService failed to initialize');
      return;
    }

    // First cancel scheduled occurrences only (0..89); never touch slot 99 or ringing alarms
    await cancelScheduledOccurrences(id);

    // Collect IDs of this reminder's alarms (range alarmId(r, 0)..alarmId(r, 99)) that are currently ringing
    final minId = alarmId(id, 0);
    final maxId = alarmId(id, 99);
    final Set<int> ringingIds = {};
    final alarmsBeforeSet = await getAlarms();
    for (final a in alarmsBeforeSet) {
      if (a.id >= minId && a.id <= maxId) {
        if (await isRinging(a.id)) {
          ringingIds.add(a.id);
        }
      }
    }
    if (activeRingAlarmId != null &&
        activeRingAlarmId! >= minId &&
        activeRingAlarmId! <= maxId &&
        await isRinging(activeRingAlarmId!)) {
      ringingIds.add(activeRingAlarmId!);
    }
    if (isMockMode) {
      for (final mId in mockRingingAlarmIds) {
        if (mId >= minId && mId <= maxId) {
          ringingIds.add(mId);
        }
      }
    }

    final occurrences = upcomingOccurrences(reminder);
    if (occurrences.isEmpty) return;

    // Track occupied minutes across all remaining scheduled/ringing alarms (prevents alarm 4.1.1 same-second replacement)
    final Set<String> occupiedMinutes =
        alarmsBeforeSet.map((a) => _minuteKey(a.dateTime)).toSet();

    final vibrationEnabled = await PrefService.getVibrationEnabled();
    final soundEnabled = await PrefService.getSoundEnabled();
    final rawTitle = reminder.fullTitle.isNotEmpty ? reminder.fullTitle : reminder.title;
    final title = rawTitle.trim().isNotEmpty ? rawTitle.trim() : 'Reminder';
    final desc = reminder.description.isNotEmpty
        ? reminder.description
        : (reminder.category.toLowerCase() == 'medicine'
            ? 'Time to take your scheduled medication'
            : 'Scheduled reminder alert');

    final category = reminder.category.isNotEmpty ? reminder.category : 'Personal';
    final snoozeId = alarmId(id, 99);

    int nextSlot = 0;
    for (int i = 0; i < occurrences.length; i++) {
      while (nextSlot < 90 && ringingIds.contains(alarmId(id, nextSlot))) {
        nextSlot++;
      }
      if (nextSlot >= 90) {
        debugPrint('WARNING: [AlarmService] Reached slot limit (89) while skipping ringing IDs for $id');
        break;
      }

      final slot = nextSlot++;
      final occ = occurrences[i];
      final aId = alarmId(id, slot);
      if (ringingIds.contains(aId)) continue;

      // Avoid same-minute collision with another alarm by shifting alarm time +1 minute
      DateTime alarmDateTime = occ;
      bool shifted = false;
      while (occupiedMinutes.contains(_minuteKey(alarmDateTime))) {
        alarmDateTime = DateTime(
          alarmDateTime.year,
          alarmDateTime.month,
          alarmDateTime.day,
          alarmDateTime.hour,
          alarmDateTime.minute + 1,
        );
        shifted = true;
      }
      if (shifted) {
        debugPrint(
          'WARNING: [AlarmService] Same-minute alarm collision at $occ for reminder "$title" ($id); moving alarm by +1 min to $alarmDateTime',
        );
      }
      occupiedMinutes.add(_minuteKey(alarmDateTime));

      final double alarmVolume = soundEnabled ? 1.0 : 0.0;
      final settings = AlarmSettings(
        id: aId,
        dateTime: alarmDateTime,
        assetAudioPath: 'assets/audio/medicine_alarm.wav',
        loopAudio: true,
        vibrate: vibrationEnabled,
        volume: alarmVolume,
        fadeDuration: 0.0,
        warningNotificationOnKill: false,
        androidFullScreenIntent: true,
        notificationSettings: NotificationSettings(
          title: title,
          body: desc,
          stopButton: 'Stop',
        ),
      );

      bool setSucceeded = false;
      try {
        _markInternalOp(aId);
        if (isMockMode) {
          mockScheduledAlarms.removeWhere((a) => a.id == aId);
          mockScheduledAlarms.add(settings);
          setSucceeded = true;
        } else if (_useNativeAndroid) {
          setSucceeded = await _nativeAlarmChannel.invokeMethod<bool>(
                'scheduleAlarm',
                {
                  'id': aId,
                  'triggerAtMillis': alarmDateTime.millisecondsSinceEpoch,
                  'title': title,
                  'body': desc,
                  'category': category,
                  'reminderId': id,
                  'occurrence': occ.toIso8601String(),
                  'repeat': reminder.repeat,
                  'assetAudioPath': 'assets/audio/medicine_alarm.wav',
                  'soundEnabled': soundEnabled,
                  'vibrate': vibrationEnabled,
                  'loopAudio': true,
                  'volume': alarmVolume,
                  'isSnooze': false,
                  'snoozeAlarmId': snoozeId,
                },
              ) ??
              false;
          _markInternalOp(aId);
        } else if (_isInitialized) {
          setSucceeded = await Alarm.set(alarmSettings: settings);
          _markInternalOp(aId);
        }
      } catch (e, stack) {
        debugPrint('ERROR: [AlarmService] Failed to set alarm $aId: $e\n$stack');
      }

      if (setSucceeded) {
        await saveAlarmMetadata(aId, {
          'reminderId': id,
          'title': title,
          'description': desc,
          'category': category,
          'repeat': reminder.repeat,
          'repeatSlot': slot,
          'occurrence': occ.toIso8601String(),
          'time': '${reminder.time.hour}:${reminder.time.minute}',
        });
        if (kDebugMode) {
          debugPrint('[AlarmFlow] alarm scheduled: id=$aId, slot=$slot, time=$alarmDateTime');
        }
        debugPrint(
          'DEBUG: [AlarmService] Scheduled alarm (id: $aId, slot: $slot) for "$title" at $alarmDateTime',
        );
      } else {
        debugPrint('ERROR: [AlarmService] Alarm.set was not executed or failed for alarm $aId');
      }
    }

    // Enforce global cap 300 alarms for the whole app (soonest first)
    await _enforceGlobalAlarmCap();
  }

  /// Global cap of 300 alarms for the whole app (soonest first)
  static Future<void> _enforceGlobalAlarmCap() async {
    try {
      final allAlarms = await getAlarms();
      if (allAlarms.length <= 300) return;

      final sorted = List<AlarmSettings>.from(allAlarms)
        ..sort((a, b) => a.dateTime.compareTo(b.dateTime));

      final excess = sorted.sublist(300);
      for (final a in excess) {
        final isSnooze = a.id % 100 == 99;
        if (isSnooze) continue;
        final ringing = await isRinging(a.id);
        if (ringing) continue;

        _markInternalOp(a.id);
        if (isMockMode) {
          mockScheduledAlarms.removeWhere((item) => item.id == a.id);
          mockCancelledAlarmIds.add(a.id);
        } else if (_useNativeAndroid) {
          await _nativeAlarmChannel.invokeMethod('stopAlarm', {'alarmId': a.id});
          _markInternalOp(a.id);
        } else if (_isInitialized) {
          await Alarm.stop(a.id);
          _markInternalOp(a.id);
        }
        await clearAlarmMetadata(a.id);
      }
    } catch (e) {
      debugPrint('DEBUG: [AlarmService] Error enforcing global alarm cap: $e');
    }
  }

  /// Cancels slots 0..89 only. It must NOT cancel snooze slot 99 and must NOT stop an alarm
  /// that is currently ringing (check Alarm.isRinging(id) first and skip it).
  static Future<void> cancelScheduledOccurrences(String reminderId) async {
    if (reminderId.isEmpty) return;
    try {
      final minId = alarmId(reminderId, 0);
      final maxId = alarmId(reminderId, 89);

      if (isMockMode) {
        mockScheduledAlarms.removeWhere((a) {
          if (a.id >= minId && a.id <= maxId && !mockRingingAlarmIds.contains(a.id)) {
            mockCancelledAlarmIds.add(a.id);
            return true;
          }
          return false;
        });
      } else {
        final alarms = await getAlarms();
        for (final a in alarms) {
          if (a.id >= minId && a.id <= maxId) {
            final ringing = await isRinging(a.id);
            if (!ringing) {
              _markInternalOp(a.id);
              if (_useNativeAndroid) {
                await _nativeAlarmChannel.invokeMethod('stopAlarm', {'alarmId': a.id});
              } else {
                await Alarm.stop(a.id);
              }
              _markInternalOp(a.id);
            }
          }
        }
      }

      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((k) => k.startsWith(_keyAlarmMetaPrefix)).toList();
      for (final k in keys) {
        final idStr = k.substring(_keyAlarmMetaPrefix.length);
        final aId = int.tryParse(idStr);
        if (aId != null && aId >= minId && aId <= maxId) {
          final ringing = await isRinging(aId);
          if (ringing) continue;
          await prefs.remove(k);
        }
      }
    } catch (e) {
      debugPrint('DEBUG: [AlarmService] Error in cancelScheduledOccurrences for $reminderId: $e');
    }
  }

  /// Cancels slots 0..99 including snooze and ringing;
  /// Use it for delete, completing a NON-repeating reminder, master Notifications OFF,
  /// Alarm mode OFF, and logout.
  static Future<void> cancelAllForReminder(String reminderId) async {
    if (reminderId.isEmpty) return;
    try {
      final minId = alarmId(reminderId, 0);
      final maxId = alarmId(reminderId, 99);

      if (isMockMode) {
        mockRingingAlarmIds.removeWhere((aId) => aId >= minId && aId <= maxId);
        mockScheduledAlarms.removeWhere((a) {
          if (a.id >= minId && a.id <= maxId) {
            mockCancelledAlarmIds.add(a.id);
            return true;
          }
          return false;
        });
      } else {
        final alarms = await getAlarms();
        for (final a in alarms) {
          if (a.id >= minId && a.id <= maxId) {
            _markInternalOp(a.id);
            if (_useNativeAndroid) {
              await _nativeAlarmChannel.invokeMethod('stopAlarm', {'alarmId': a.id});
            } else {
              await Alarm.stop(a.id);
            }
            _markInternalOp(a.id);
          }
        }
      }

      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((k) => k.startsWith(_keyAlarmMetaPrefix)).toList();
      for (final k in keys) {
        final idStr = k.substring(_keyAlarmMetaPrefix.length);
        final aId = int.tryParse(idStr);
        if (aId != null && aId >= minId && aId <= maxId) {
          await prefs.remove(k);
        }
      }
      if (kDebugMode) {
        debugPrint('[AlarmFlow] snooze cancelled for reminder $reminderId');
      }
    } catch (e) {
      debugPrint('DEBUG: [AlarmService] Error in cancelAllForReminder for $reminderId: $e');
    }
  }

  /// Compatibility alias for cancelAllForReminder
  static Future<void> cancelAlarm(String reminderId) async {
    await cancelAllForReminder(reminderId);
  }

  /// Stops snooze and any ringing alarm for a repeating reminder when an occurrence is completed.
  static Future<void> stopSnoozeAndRinging(String reminderId) async {
    if (reminderId.isEmpty) return;
    try {
      final snoozeId = alarmId(reminderId, 99);
      await stop(snoozeId, topUp: false);
      await clearAlarmMetadata(snoozeId);

      final minId = alarmId(reminderId, 0);
      final maxId = alarmId(reminderId, 89);
      final alarms = await getAlarms();
      for (final a in alarms) {
        if (a.id >= minId && a.id <= maxId) {
          final ringing = await isRinging(a.id);
          if (ringing) {
            await stop(a.id, topUp: false);
          }
        }
      }
      if (isMockMode) {
        final mockRingCopy = List<int>.from(mockRingingAlarmIds);
        for (final rId in mockRingCopy) {
          if (rId >= minId && rId <= maxId) {
            await stop(rId, topUp: false);
          }
        }
      }
      if (kDebugMode) {
        debugPrint('[AlarmFlow] snooze cancelled for reminder $reminderId');
      }
    } catch (e) {
      debugPrint('DEBUG: [AlarmService] Error in stopSnoozeAndRinging for $reminderId: $e');
    }
  }

  /// Stops all alarms associated with a specific reminderId immediately.
  static Future<void> stopByReminderId(String reminderId) async {
    await cancelAllForReminder(reminderId);
  }

  /// Cancels all alarms on the device.
  static Future<void> cancelAll() async {
    try {
      if (isMockMode) {
        mockRingingAlarmIds.clear();
        mockCancelledAlarmIds.addAll(mockScheduledAlarms.map((a) => a.id));
        mockScheduledAlarms.clear();
      } else if (_useNativeAndroid) {
        final alarms = await getAlarms();
        for (final a in alarms) {
          _markInternalOp(a.id);
        }
        await _nativeAlarmChannel.invokeMethod('stopAll');
        await _cleanupLegacyPluginAlarms();
      } else if (_isInitialized) {
        final alarms = await getAlarms();
        for (final a in alarms) {
          _markInternalOp(a.id);
        }
        await Alarm.stopAll();
      }
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((k) => k.startsWith(_keyAlarmMetaPrefix)).toList();
      for (final k in keys) {
        await prefs.remove(k);
      }
    } catch (e) {
      debugPrint('DEBUG: [AlarmService] Error in cancelAll: $e');
    }
  }

  /// Cancels any scheduled/leftover alarms whose reminderId is not in [validActiveReminderIds].
  /// Never stops an alarm that is currently actively ringing.
  static Future<void> pruneOrphanedAlarms(Set<String> validActiveReminderIds) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((k) => k.startsWith(_keyAlarmMetaPrefix)).toList();
      final alarms = await getAlarms();
      final scheduledIds = alarms.map((a) => a.id).toSet();

      final orphanReminderIds = <String>{};
      for (final k in keys) {
        final idStr = k.substring(_keyAlarmMetaPrefix.length);
        final aId = int.tryParse(idStr);
        final raw = prefs.getString(k);
        if (raw == null || raw.isEmpty) continue;
        try {
          final meta = jsonDecode(raw) as Map<String, dynamic>;
          final remId = meta['reminderId']?.toString() ?? '';
          if (remId.isNotEmpty && !validActiveReminderIds.contains(remId)) {
            orphanReminderIds.add(remId);
          } else if (aId != null && !scheduledIds.contains(aId)) {
            if (!await isRinging(aId)) {
              await prefs.remove(k);
            }
          }
        } catch (_) {}
      }

      if (orphanReminderIds.isNotEmpty) {
        debugPrint(
          '[AlarmService] Pruning ${orphanReminderIds.length} orphaned reminder alarm groups',
        );
      }

      for (final orphanId in orphanReminderIds) {
        final minId = alarmId(orphanId, 0);
        final maxId = alarmId(orphanId, 99);
        for (final a in alarms) {
          if (a.id >= minId && a.id <= maxId && !await isRinging(a.id)) {
            _markInternalOp(a.id);
            if (isMockMode) {
              mockScheduledAlarms.removeWhere((item) => item.id == a.id);
              mockCancelledAlarmIds.add(a.id);
            } else if (_useNativeAndroid) {
              await _nativeAlarmChannel.invokeMethod('stopAlarm', {'alarmId': a.id});
            } else if (_isInitialized) {
              await Alarm.stop(a.id);
            }
            await clearAlarmMetadata(a.id);
          }
        }
        // Clear orphaned metadata keys in that reminder's range
        for (final k in keys) {
          final aId = int.tryParse(k.substring(_keyAlarmMetaPrefix.length));
          if (aId != null && aId >= minId && aId <= maxId && !await isRinging(aId)) {
            await prefs.remove(k);
          }
        }
      }
    } catch (e) {
      debugPrint('DEBUG: [AlarmService] Error pruning orphaned alarms: $e');
    }
  }

  /// Stops a specific alarm by ID.
  /// When [topUp] is true (standalone/auto-stop), re-arms repeating reminders after stopping.
  static Future<void> stop(int alarmId, {bool topUp = true}) async {
    try {
      String remId = '';
      if (topUp) {
        remId = _activeAlarmReminderMap[alarmId] ?? '';
        if (remId.isEmpty) {
          final meta = await getAlarmMetadata(alarmId);
          remId = meta['reminderId']?.toString() ?? '';
        }
      }

      _markInternalOp(alarmId);
      if (isMockMode) {
        mockRingingAlarmIds.remove(alarmId);
        mockScheduledAlarms.removeWhere((a) => a.id == alarmId);
        mockCancelledAlarmIds.add(alarmId);
      } else if (_useNativeAndroid) {
        await _nativeAlarmChannel.invokeMethod('stopAlarm', {'alarmId': alarmId});
        _markInternalOp(alarmId);
      } else if (_isInitialized) {
        await Alarm.stop(alarmId);
        _markInternalOp(alarmId);
      }
      await TtsService.stop();

      if (topUp && remId.isNotEmpty) {
        unawaited(NotificationService.rescheduleReminderById(remId));
      }
    } catch (e) {
      debugPrint('DEBUG: [AlarmService] Error stopping alarm $alarmId: $e');
    }
  }

  /// Snoozes an alarm by [minutes] (default 5 minutes).
  /// Stops the ringing alarm, resolves reminderId, preserves original occurrence in snooze metadata,
  /// avoids same-minute collisions with other alarms, and sets snooze alarm with id alarmId(reminderId, 99).
  /// Returns true when the snooze alarm was scheduled successfully.
  static Future<bool> snooze(
    int alarmIdParam,
    int minutes, {
    String reminderId = '',
    String title = 'Reminder',
    String description = '',
    String category = 'Medicine',
    DateTime? occurrenceAt,
  }) async {
    try {
      await ensureInitialized();
    } catch (e) {
      debugPrint('ERROR: [AlarmService] ensureInitialized failed: $e');
    }

    if (!_isInitialized && !isMockMode) {
      debugPrint('ERROR: [AlarmService] Cannot snooze: AlarmService failed to initialize');
      return false;
    }

    try {
      // Read original metadata BEFORE stopping anything
      final originalMeta = await getAlarmMetadata(alarmIdParam);
      String realReminderId = reminderId.isNotEmpty
          ? reminderId
          : (originalMeta['reminderId']?.toString() ?? '');

      if (realReminderId.isEmpty) {
        realReminderId = alarmIdParam.toString();
      }

      final originalOccurrenceStr = occurrenceAt?.toIso8601String() ??
          originalMeta['occurrence']?.toString();

      // (1) Stop the ringing alarm immediately (skip intermediate top-up; top-up runs after snooze is set)
      await stop(alarmIdParam, topUp: false);

      final snoozeAlarmId = alarmId(realReminderId, 99);
      // Stop any pre-existing snooze alarm for this reminder if different from alarmIdParam
      if (snoozeAlarmId != alarmIdParam) {
        await stop(snoozeAlarmId, topUp: false);
      }

      final vibrationEnabled = await PrefService.getVibrationEnabled();
      final soundEnabled = await PrefService.getSoundEnabled();
      final existingAlarms = await getAlarms();
      final Set<String> occupiedMinutes = existingAlarms
          .where((a) => a.id != alarmIdParam && a.id != snoozeAlarmId)
          .map((a) => _minuteKey(a.dateTime))
          .toSet();

      DateTime snoozeTime = DateTime.now().add(Duration(minutes: minutes));
      bool shifted = false;
      while (occupiedMinutes.contains(_minuteKey(snoozeTime))) {
        snoozeTime = DateTime(
          snoozeTime.year,
          snoozeTime.month,
          snoozeTime.day,
          snoozeTime.hour,
          snoozeTime.minute + 1,
          snoozeTime.second,
        );
        shifted = true;
      }
      if (shifted) {
        debugPrint(
          'WARNING: [AlarmService] Same-minute collision when snoozing $realReminderId; moved snooze alarm to $snoozeTime',
        );
      }

      final rawTitle = title.isNotEmpty
          ? title
          : (originalMeta['title']?.toString() ?? 'Reminder');
      final cleanTitle = rawTitle
          .replaceFirst(RegExp(r'^(?:\[Snoozed \d+ min\]\s*)+'), '')
          .trim();
      final titleToUse = cleanTitle.isNotEmpty ? cleanTitle : 'Reminder';
      final descToUse = description.isNotEmpty
          ? description
          : (originalMeta['description']?.toString() ?? '');
      final catToUse = category.isNotEmpty
          ? category
          : (originalMeta['category']?.toString() ?? 'Medicine');

      final double alarmVolume = soundEnabled ? 1.0 : 0.0;
      final settings = AlarmSettings(
        id: snoozeAlarmId,
        dateTime: snoozeTime,
        assetAudioPath: 'assets/audio/medicine_alarm.wav',
        loopAudio: true,
        vibrate: vibrationEnabled,
        volume: alarmVolume,
        fadeDuration: 0.0,
        warningNotificationOnKill: false,
        androidFullScreenIntent: true,
        notificationSettings: NotificationSettings(
          title: '[Snoozed $minutes min] $titleToUse',
          body: descToUse,
          stopButton: 'Stop',
        ),
      );

      bool setSucceeded = false;
      try {
        _markInternalOp(snoozeAlarmId);
        if (isMockMode) {
          mockScheduledAlarms.removeWhere((a) => a.id == snoozeAlarmId);
          mockScheduledAlarms.add(settings);
          setSucceeded = true;
        } else if (_useNativeAndroid) {
          setSucceeded = await _nativeAlarmChannel.invokeMethod<bool>(
                'scheduleAlarm',
                {
                  'id': snoozeAlarmId,
                  'triggerAtMillis': snoozeTime.millisecondsSinceEpoch,
                  'title': '[Snoozed $minutes min] $titleToUse',
                  'body': descToUse,
                  'category': catToUse,
                  'reminderId': realReminderId,
                  if (originalOccurrenceStr != null && originalOccurrenceStr.isNotEmpty)
                    'occurrence': originalOccurrenceStr,
                  'repeat': 'None',
                  'assetAudioPath': 'assets/audio/medicine_alarm.wav',
                  'soundEnabled': soundEnabled,
                  'vibrate': vibrationEnabled,
                  'loopAudio': true,
                  'volume': alarmVolume,
                  'isSnooze': true,
                  'snoozeAlarmId': snoozeAlarmId,
                },
              ) ??
              false;
          _markInternalOp(snoozeAlarmId);
        } else if (_isInitialized) {
          setSucceeded = await Alarm.set(alarmSettings: settings);
          _markInternalOp(snoozeAlarmId);
        }
      } catch (e, stack) {
        debugPrint('ERROR: [AlarmService] Failed to set snooze alarm $snoozeAlarmId: $e\n$stack');
      }

      if (setSucceeded) {
        _activeAlarmReminderMap[snoozeAlarmId] = realReminderId;
        await saveAlarmMetadata(snoozeAlarmId, {
          'reminderId': realReminderId,
          'title': titleToUse,
          'description': descToUse,
          'category': catToUse,
          'isSnooze': true,
          if (originalOccurrenceStr != null && originalOccurrenceStr.isNotEmpty)
            'occurrence': originalOccurrenceStr,
        });
        if (kDebugMode) {
          debugPrint('[AlarmFlow] snooze set: id=$snoozeAlarmId at $snoozeTime');
        }
        debugPrint(
          'DEBUG: [AlarmService] Snoozed reminder $realReminderId for $minutes minutes until $snoozeTime (alarmId: $snoozeAlarmId)',
        );
      } else {
        debugPrint('ERROR: [AlarmService] Alarm.set returned false or failed for snooze alarm $snoozeAlarmId');
      }

      // Top-up repeats for the single affected reminder after snooze
      unawaited(NotificationService.rescheduleReminderById(realReminderId));
      return setSucceeded;
    } catch (e, stack) {
      debugPrint('ERROR: [AlarmService] Failed to snooze alarm $alarmIdParam: $e\n$stack');
      return false;
    }
  }

  /// Checks if an alarm is currently ringing
  static Future<bool> isRinging(int alarmId) async {
    if (isMockMode) {
      return mockRingingAlarmIds.contains(alarmId);
    }
    if (_useNativeAndroid) {
      try {
        return await _nativeAlarmChannel.invokeMethod<bool>('isRinging', {'alarmId': alarmId}) ??
            false;
      } catch (_) {
        return false;
      }
    }
    if (!_isInitialized) {
      return false;
    }
    try {
      return await Alarm.isRinging(alarmId);
    } catch (_) {
      return false;
    }
  }

  /// Returns all active alarms
  static Future<List<AlarmSettings>> getAlarms() async {
    if (isMockMode) {
      return List.unmodifiable(mockScheduledAlarms);
    }
    if (_useNativeAndroid) {
      try {
        final rawList = await _nativeAlarmChannel.invokeListMethod<dynamic>('getAlarms');
        if (rawList == null) return [];
        return rawList
            .whereType<Map>()
            .map((m) => _alarmSettingsFromNativeMap(Map<String, dynamic>.from(m)))
            .toList();
      } catch (_) {
        return [];
      }
    }
    if (!_isInitialized) {
      return [];
    }
    try {
      return await Alarm.getAlarms();
    } catch (_) {
      return [];
    }
  }

  // ===========================================================================
  // METADATA PERSISTENCE
  // ===========================================================================

  static Future<void> saveAlarmMetadata(int alarmId, Map<String, dynamic> data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_keyAlarmMetaPrefix$alarmId', jsonEncode(data));
    } catch (e) {
      debugPrint('DEBUG: Error saving alarm metadata: $e');
    }
  }

  static Future<Map<String, dynamic>> getAlarmMetadata(int alarmId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final str = prefs.getString('$_keyAlarmMetaPrefix$alarmId');
      if (str != null && str.isNotEmpty) {
        return jsonDecode(str) as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('DEBUG: Error reading alarm metadata: $e');
    }
    return {};
  }

  static Future<void> clearAlarmMetadata(int alarmId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_keyAlarmMetaPrefix$alarmId');
    } catch (_) {}
  }
}
