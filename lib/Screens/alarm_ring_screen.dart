import 'dart:async';
import 'package:alarm/alarm.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../main.dart' show navigatorKey;
import '../services/alarm_service.dart';
import '../services/notification_service.dart';
import '../services/pref_service.dart';
import '../services/tts_service.dart';
import '../theme/app_theme.dart';
import 'home.dart';
import 'login.dart';

class AlarmRingScreen extends StatefulWidget {
  final AlarmSettings alarmSettings;
  final String title;
  final String description;
  final String category;
  final String reminderId;
  final DateTime? occurrenceAt;
  final bool enableClockTimer;
  final bool? isColdStart;

  const AlarmRingScreen({
    super.key,
    required this.alarmSettings,
    required this.title,
    this.description = '',
    this.category = 'Medicine',
    this.reminderId = '',
    this.occurrenceAt,
    this.enableClockTimer = true,
    this.isColdStart,
  });

  @override
  State<AlarmRingScreen> createState() => _AlarmRingScreenState();
}

class _AlarmRingScreenState extends State<AlarmRingScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late DateTime _currentTime;
  Timer? _clockTimer;
  late final AnimationController _pulseController;
  final FocusNode _focusNode = FocusNode();
  bool _isActionTaken = false;
  String? _pendingAction;
  bool _didTopUp = false;

  static const MethodChannel _alarmControlChannel =
      MethodChannel('com.example.reminder/alarm_control');

  late DateTime _screenActivatedAt;
  DateTime _lastPowerPressTime = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastVolumePressTime = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    AlarmService.isRingScreenShowing = true;
    if (kDebugMode) {
      debugPrint('[AlarmFlow] ring screen shown for alarm ${widget.alarmSettings.id} (reminderId: ${widget.reminderId})');
    }
    WidgetsBinding.instance.addObserver(this);
    _currentTime = DateTime.now();
    _screenActivatedAt = DateTime.now();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    if (widget.enableClockTimer) {
      _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) {
          setState(() {
            _currentTime = DateTime.now();
          });
        }
      });
    }

    _initAlarmControlChannel();
  }

  void _initAlarmControlChannel() {
    try {
      _alarmControlChannel.invokeMethod('setRingScreenActive', {'active': true});
      _alarmControlChannel.setMethodCallHandler((call) async {
        if (call.method == 'onScreenOff') {
          // Guard against false triggers: ignore SCREEN_OFF within 1500 ms after ring screen becomes active
          if (DateTime.now().difference(_screenActivatedAt).inMilliseconds < 1500) {
            debugPrint('DEBUG: [AlarmRingScreen] Ignored SCREEN_OFF within 1500ms of activation');
            return;
          }
          // Debounce 1000ms
          if (DateTime.now().difference(_lastPowerPressTime).inMilliseconds < 1000) {
            return;
          }
          _lastPowerPressTime = DateTime.now();
          await _completeAlarm(fromTap: false);
        } else if (call.method == 'onVolumePressed') {
          // Debounce 1000ms
          if (DateTime.now().difference(_lastVolumePressTime).inMilliseconds < 1000) {
            return;
          }
          _lastVolumePressTime = DateTime.now();
          await _snoozeAlarm(fromTap: false);
        }
      });
    } catch (e) {
      debugPrint('DEBUG: [AlarmRingScreen] Error initializing alarm control channel: $e');
    }
  }

  @override
  void dispose() {
    AlarmService.isRingScreenShowing = false;
    if (AlarmService.activeRingAlarmId == widget.alarmSettings.id) {
      AlarmService.activeRingAlarmId = null;
    }
    WidgetsBinding.instance.removeObserver(this);
    _clockTimer?.cancel();
    _pulseController.dispose();
    _focusNode.dispose();
    try {
      _alarmControlChannel.invokeMethod('setRingScreenActive', {'active': false});
      _alarmControlChannel.setMethodCallHandler(null);
    } catch (_) {}
    TtsService.stop();
    if (!_didTopUp) {
      _didTopUp = true;
      final remId = widget.reminderId;
      if (remId.isNotEmpty) {
        unawaited(NotificationService.rescheduleReminderById(remId));
      } else {
        final aId = widget.alarmSettings.id;
        unawaited(() async {
          try {
            final meta = await AlarmService.getAlarmMetadata(aId);
            final metaRemId = meta['reminderId']?.toString() ?? '';
            if (metaRemId.isNotEmpty) {
              await NotificationService.rescheduleReminderById(metaRemId);
            }
          } catch (_) {}
        }());
      }
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations) {
      if (_pulseController.isAnimating) {
        _pulseController.stop();
      }
      _pulseController.value = 0.0;
    } else if (!_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Completion relies strictly on the native 'onScreenOff' channel callback.
    // Pausing/inactivating via Home, Recents, notification shade, or calls must NEVER complete a reminder.
  }

  void _setActionPending(String? action) {
    final active = action != null;
    if (mounted) {
      setState(() {
        _isActionTaken = active;
        _pendingAction = action;
      });
    } else {
      _isActionTaken = active;
      _pendingAction = action;
    }
  }

  Future<void> _navigateToDashboardOrExit({required bool fromTap}) async {
    AlarmService.isRingScreenShowing = false;
    if (AlarmService.activeRingAlarmId == widget.alarmSettings.id) {
      AlarmService.activeRingAlarmId = null;
    }
    try {
      await _alarmControlChannel.invokeMethod('setRingScreenActive', {'active': false});
    } catch (_) {}

    if (!fromTap) {
      _exitScreen();
      return;
    }

    bool hasValidSession = false;
    try {
      final loggedIn = await PrefService.isLoggedIn();
      final userId = await PrefService.getUserId();
      hasValidSession = loggedIn && userId != null && userId.trim().isNotEmpty;
    } catch (_) {}

    final nav = navigatorKey.currentState ??
        (mounted
            ? (Navigator.maybeOf(context, rootNavigator: true) ??
                Navigator.maybeOf(context))
            : null);
    nav?.pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => hasValidSession ? const HomeScreen() : const LoginScreen(),
      ),
      (route) => false,
    );
  }

  Future<void> _completeAlarm({bool fromTap = false}) async {
    if (_isActionTaken) return;
    _setActionPending('complete');
    _didTopUp = true;

    // Immediate haptic feedback without delaying audio stop
    unawaited(() async {
      try {
        await _alarmControlChannel.invokeMethod('vibrateFeedback', {'type': 'complete'});
        HapticFeedback.mediumImpact();
      } catch (_) {}
    }());

    String remId = widget.reminderId;
    if (remId.isEmpty) {
      try {
        final meta = await AlarmService.getAlarmMetadata(widget.alarmSettings.id);
        remId = meta['reminderId']?.toString() ?? '';
      } catch (_) {}
    }

    try {
      // (1) Stop the alarm sound immediately & stop TTS
      await TtsService.stop();
      await AlarmService.stop(widget.alarmSettings.id, topUp: false);

      // (2) Call the unified completion logic (local phase is awaited)
      if (remId.isNotEmpty) {
        await HomeScreen.completeReminder(
          remId,
          occurrenceAt: widget.occurrenceAt,
          onInitialBackendFinished: () async {
            try {
              await _alarmControlChannel.invokeMethod('releaseWakeLock');
            } catch (_) {}
          },
        );
      } else {
        try {
          await _alarmControlChannel.invokeMethod('releaseWakeLock');
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('DEBUG: [AlarmRingScreen] Error completing reminder: $e');
      try {
        await _alarmControlChannel.invokeMethod('releaseWakeLock');
      } catch (_) {}
    }

    await _navigateToDashboardOrExit(fromTap: fromTap);
  }

  Future<void> _snoozeAlarm({bool fromTap = false}) async {
    if (_isActionTaken) return;
    _setActionPending('snooze');
    _didTopUp = true;

    // Immediate haptic feedback without delaying alarm silence/reschedule
    unawaited(() async {
      try {
        await _alarmControlChannel.invokeMethod('vibrateFeedback', {'type': 'snooze'});
        HapticFeedback.lightImpact();
      } catch (_) {}
    }());

    String remId = widget.reminderId;
    if (remId.isEmpty) {
      try {
        final meta = await AlarmService.getAlarmMetadata(widget.alarmSettings.id);
        remId = meta['reminderId']?.toString() ?? '';
      } catch (_) {}
    }

    bool snoozed = false;
    try {
      await TtsService.stop();
      snoozed = await AlarmService.snooze(
        widget.alarmSettings.id,
        5,
        reminderId: remId,
        title: widget.title,
        description: widget.description,
        category: widget.category,
        occurrenceAt: widget.occurrenceAt,
      );
    } catch (e) {
      debugPrint('DEBUG: [AlarmRingScreen] Error snoozing alarm: $e');
    } finally {
      try {
        await _alarmControlChannel.invokeMethod('releaseWakeLock');
      } catch (_) {}
    }

    if (!snoozed && fromTap) {
      _didTopUp = false;
      _setActionPending(null);
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text('Could not schedule snooze alarm. Please try again.'),
            backgroundColor: Color(0xFFDC2626),
            duration: Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    await _navigateToDashboardOrExit(fromTap: fromTap);
  }

  void _exitScreen() {
    final coldStart = widget.isColdStart ?? !HomeScreen.hasActiveState;
    if (coldStart) {
      SystemNavigator.pop();
    } else if (mounted) {
      Navigator.of(context, rootNavigator: true).maybePop();
    }
  }

  IconData _getCategoryIcon(String cat) {
    switch (cat.trim().toLowerCase()) {
      case 'work':
        return Icons.work_outline;
      case 'study':
        return Icons.school_outlined;
      case 'health':
        return Icons.favorite_outline;
      case 'medicine':
        return Icons.medication_rounded;
      case 'shopping':
        return Icons.shopping_bag_outlined;
      default:
        return Icons.person_outline;
    }
  }

  Color _getCategoryColor(String cat) {
    const darkTokens = AppColors.dark;
    switch (cat.trim().toLowerCase()) {
      case 'medicine':
        return darkTokens.danger;
      case 'health':
        return darkTokens.success;
      case 'work':
        return darkTokens.primary;
      case 'study':
        return darkTokens.chipText;
      case 'shopping':
        return darkTokens.warning;
      default:
        return darkTokens.primary;
    }
  }

  Widget _buildConcentricAlarmEmblem({
    required Color iconColor,
    required Color ringColor,
    required Color innerSurface,
  }) {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        final t = _pulseController.value;
        final outerScale = 1.0 + (0.06 * t);
        final midScale = 1.0 + (0.035 * t);
        final innerScale = 1.0 + (0.015 * t);
        return SizedBox(
          width: 184,
          height: 184,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Transform.scale(
                scale: outerScale,
                child: Container(
                  width: 168,
                  height: 168,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: ringColor.withValues(alpha: 0.24 - (0.09 * t)),
                      width: 1.2,
                    ),
                  ),
                ),
              ),
              Transform.scale(
                scale: midScale,
                child: Container(
                  width: 138,
                  height: 138,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: ringColor.withValues(alpha: 0.46 - (0.12 * t)),
                      width: 1.4,
                    ),
                  ),
                ),
              ),
              Transform.scale(
                scale: innerScale,
                child: child!,
              ),
            ],
          ),
        );
      },
      child: Container(
        width: 108,
        height: 108,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: innerSurface,
          border: Border.all(
            color: ringColor.withValues(alpha: 0.90),
            width: 2.0,
          ),
          boxShadow: [
            BoxShadow(
              color: ringColor.withValues(alpha: 0.24),
              blurRadius: 22,
              spreadRadius: 1,
            ),
          ],
        ),
        child: Center(
          child: Icon(
            Icons.alarm,
            size: 46,
            color: iconColor,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const darkTokens = AppColors.dark;
    const obsidianBg = Color(0xFF141311);
    const obsidianSurface = Color(0xFF1C1A17);
    const obsidianButton = Color(0xFF221F1C);
    const obsidianBorder = Color(0xFF36322D);
    const warmTextPrimary = Color(0xFFF5F5F4);
    const warmTextSecondary = Color(0xFFA8A29E);
    const warmTextHint = Color(0xFF78716C);
    const ringCrimson = Color(0xFFEF4444);
    const glowCrimson = Color(0xFFDC2626);

    final alertRed = darkTokens.danger;
    final completeEmerald = darkTokens.success;

    final isMedicine = widget.category.trim().toLowerCase() == 'medicine' ||
        widget.category.trim().toLowerCase() == 'medical';

    final subtitle = isMedicine
        ? 'Time to take your medicine'
        : 'Time for your reminder';

    final timeFormat = DateFormat('hh:mm a');
    final dateFormat = DateFormat('EEEE, MMMM d, y');
    final timeStr = timeFormat.format(_currentTime);
    final dateStr = dateFormat.format(_currentTime);

    final catColor = _getCategoryColor(widget.category);
    final catIcon = _getCategoryIcon(widget.category);

    return PopScope(
      canPop: false,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: obsidianBg,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        child: Scaffold(
          backgroundColor: obsidianBg,
          body: Stack(
            children: [
              // Subtle crimson ambient spotlight behind the concentric emblem
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _pulseController,
                    builder: (context, _) {
                      final glowAlpha = 0.18 + (0.06 * _pulseController.value);
                      return DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(0.0, -0.34),
                            radius: 0.78,
                            colors: [
                              glowCrimson.withValues(alpha: glowAlpha),
                              glowCrimson.withValues(alpha: glowAlpha * 0.28),
                              Colors.transparent,
                            ],
                            stops: const [0.0, 0.45, 1.0],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              KeyboardListener(
                focusNode: _focusNode,
                autofocus: true,
                onKeyEvent: (KeyEvent event) {
                  if (event is KeyDownEvent) {
                    // Volume button: snooze 5 min
                    if (event.logicalKey == LogicalKeyboardKey.audioVolumeDown ||
                        event.logicalKey == LogicalKeyboardKey.audioVolumeUp) {
                      _snoozeAlarm();
                    }
                  }
                },
                child: SafeArea(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: (constraints.maxHeight - 40).clamp(0.0, double.infinity),
                          ),
                          child: IntrinsicHeight(
                            child: Column(
                              children: [
                                const Spacer(flex: 2),

                                // Category Chip
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: catColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(AppRadii.pill),
                                    border: Border.all(
                                      color: catColor.withValues(alpha: 0.42),
                                      width: 1,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(catIcon, color: catColor, size: 16),
                                      const SizedBox(width: 7),
                                      Text(
                                        widget.category,
                                        style: TextStyle(
                                          color: catColor,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                const SizedBox(height: 26),

                                // Concentric Pulsing Alarm Emblem
                                _buildConcentricAlarmEmblem(
                                  iconColor: alertRed,
                                  ringColor: ringCrimson,
                                  innerSurface: obsidianSurface,
                                ),

                                const SizedBox(height: 22),

                                // Current Time
                                Text(
                                  timeStr,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 52,
                                    fontWeight: FontWeight.w700,
                                    color: warmTextPrimary,
                                    letterSpacing: -1.2,
                                    height: 1.05,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                                const SizedBox(height: 8),

                                // Current Date
                                Text(
                                  dateStr,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    color: warmTextSecondary,
                                    fontWeight: FontWeight.w400,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),

                                const SizedBox(height: 28),

                                // Reminder Title
                                Text(
                                  widget.title.trim().isNotEmpty ? widget.title : 'Reminder',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 23,
                                    fontWeight: FontWeight.w700,
                                    color: warmTextPrimary,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                const SizedBox(height: 6),

                                // Subtitle
                                Text(
                                  subtitle,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    color: warmTextSecondary,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),

                                // Description Pill (if present)
                                if (widget.description.trim().isNotEmpty) ...[
                                  const SizedBox(height: 16),
                                  Container(
                                    constraints: const BoxConstraints(maxWidth: 320),
                                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                                    decoration: BoxDecoration(
                                      color: obsidianSurface,
                                      borderRadius: BorderRadius.circular(AppRadii.pill),
                                      border: Border.all(color: obsidianBorder),
                                    ),
                                    child: Text(
                                      widget.description.trim(),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: warmTextSecondary,
                                        height: 1.3,
                                      ),
                                    ),
                                  ),
                                ],

                                const Spacer(flex: 3),

                                // Buttons: Snooze 5 min (subordinate pill) & Complete (glowing Emerald CTA)
                                Padding(
                                  padding: const EdgeInsets.only(top: 20),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        flex: 5,
                                        child: OutlinedButton(
                                          onPressed: _isActionTaken
                                              ? null
                                              : () => _snoozeAlarm(fromTap: true),
                                          style: OutlinedButton.styleFrom(
                                            backgroundColor: obsidianButton,
                                            disabledBackgroundColor: obsidianButton,
                                            foregroundColor: warmTextPrimary,
                                            disabledForegroundColor: warmTextSecondary,
                                            minimumSize: const Size(0, 52),
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 14,
                                              horizontal: 14,
                                            ),
                                            side: const BorderSide(color: obsidianBorder, width: 1.1),
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(AppRadii.pill),
                                            ),
                                          ),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(Icons.bedtime_outlined, size: 18),
                                                const SizedBox(width: 7),
                                                Text(
                                                  _pendingAction == 'snooze'
                                                      ? 'Snoozing...'
                                                      : 'Snooze 5 min',
                                                  maxLines: 1,
                                                  style: const TextStyle(
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        flex: 5,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(AppRadii.pill),
                                            boxShadow: [
                                              BoxShadow(
                                                color: completeEmerald.withValues(alpha: 0.42),
                                                blurRadius: 18,
                                                offset: const Offset(0, 4),
                                              ),
                                            ],
                                          ),
                                          child: ElevatedButton(
                                            onPressed: _isActionTaken
                                                ? null
                                                : () => _completeAlarm(fromTap: true),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: completeEmerald,
                                              disabledBackgroundColor:
                                                  completeEmerald.withValues(alpha: 0.78),
                                              foregroundColor: Colors.white,
                                              disabledForegroundColor: Colors.white,
                                              minimumSize: const Size(0, 52),
                                              padding: const EdgeInsets.symmetric(
                                                vertical: 14,
                                                horizontal: 14,
                                              ),
                                              elevation: 0,
                                              shape: RoundedRectangleBorder(
                                                borderRadius: BorderRadius.circular(AppRadii.pill),
                                              ),
                                            ),
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(Icons.check_rounded, size: 20),
                                                  const SizedBox(width: 7),
                                                  Text(
                                                    _pendingAction == 'complete'
                                                        ? 'Completing...'
                                                        : 'Complete',
                                                    maxLines: 1,
                                                    style: const TextStyle(
                                                      fontSize: 15,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ...[
                                  const SizedBox(height: 16),
                                  const Text(
                                    'Power button: Complete  |  Volume button: Snooze 5 min',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: warmTextHint,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 8),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
