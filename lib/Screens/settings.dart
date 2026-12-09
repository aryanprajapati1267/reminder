import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/theme_provider.dart';
import '../services/alarm_service.dart';
import '../services/pref_service.dart';
import '../services/notification_service.dart';
import '../services/tts_service.dart';
import '../theme/app_theme.dart';
import 'change_password.dart';
import 'login.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const MethodChannel _batteryChannel = MethodChannel('com.example.reminder/battery');

  bool _notificationsEnabled = true;
  bool _soundEnabled = true;
  bool _vibrationEnabled = true;
  bool _medicineTtsEnabled = true;
  bool _alarmModeEnabled = true;
  bool _darkModeEnabled = false;
  String _defaultPriority = 'Medium';
  String _reminderTiming = 'At time of event';
  bool _autoDeleteCompleted = false;
  bool _isLoading = true;

  String? _debugTz;
  bool? _debugCanExact;
  bool? _debugAreNotifs;
  bool _debugFullScreenAllowed = true;
  int _debugPendingCount = 0;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final notif = await PrefService.getNotificationsEnabled();
    final sound = await PrefService.getSoundEnabled();
    final vib = await PrefService.getVibrationEnabled();
    final medTts = await PrefService.getMedicineTtsEnabled();
    final alarmMode = await PrefService.getAlarmModeEnabled();
    final dark = await PrefService.getDarkModeEnabled();
    final prio = await PrefService.getDefaultPriority();
    final timing = await PrefService.getReminderTiming();
    final autoDel = await PrefService.getAutoDeleteCompleted();

    if (mounted) {
      setState(() {
        _notificationsEnabled = notif;
        _soundEnabled = sound;
        _vibrationEnabled = vib;
        _medicineTtsEnabled = medTts;
        _alarmModeEnabled = alarmMode;
        _darkModeEnabled = dark;
        _defaultPriority = prio;
        _reminderTiming = timing;
        _autoDeleteCompleted = autoDel;
        _isLoading = false;
      });
      _loadDebugInfo();
    }
  }

  Future<void> _loadDebugInfo() async {
    try {
      final status = await NotificationService.getDebugNotificationStatus();
      if (mounted) {
        setState(() {
          _debugTz = status['timezone'] as String?;
          _debugCanExact = status['canExact'] as bool?;
          _debugAreNotifs = status['notificationsEnabled'] as bool?;
          _debugFullScreenAllowed = (status['fullScreenAllowed'] as bool?) ?? true;
          _debugPendingCount = (status['pendingCount'] as int?) ?? 0;
        });
      }
    } catch (_) {}
  }

  Future<void> _showPrioritySelectionDialog() async {
    final colors = context.colors;
    final priorities = ['High', 'Medium', 'Low'];
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Default Reminder Priority',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              ...priorities.map((prio) {
                final isSelected = prio == _defaultPriority;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: prio == 'High'
                          ? colors.dangerSoft
                          : prio == 'Medium'
                              ? colors.warningSoft
                              : colors.successSoft,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                    ),
                    child: Icon(
                      Icons.flag_rounded,
                      color: prio == 'High'
                          ? colors.danger
                          : prio == 'Medium'
                              ? colors.warning
                              : colors.success,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    prio,
                    style: TextStyle(
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      color: isSelected
                          ? colors.primary
                          : colors.textPrimary,
                    ),
                  ),
                  trailing: isSelected
                      ? Icon(Icons.check_circle_rounded, color: colors.primary)
                      : null,
                  onTap: () => Navigator.pop(ctx, prio),
                );
              }),
            ],
          ),
        ),
      ),
    );

    if (selected != null && mounted) {
      setState(() => _defaultPriority = selected);
      await PrefService.setDefaultPriority(selected);
      if (kDebugMode) {
        debugPrint('DEBUG: [Settings] Default priority changed to: $selected');
      }
    }
  }

  Future<void> _showTimingSelectionDialog() async {
    final colors = context.colors;
    final isDark = context.isDarkMode;
    final timings = [
      'At time of event',
      '5 minutes before',
      '10 minutes before',
      '30 minutes before',
      '1 hour before',
      '1 day before',
    ];

    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Notification Preferences',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Choose when you would like to be reminded before tasks',
                style: TextStyle(
                  fontSize: 13,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              ...timings.map((t) {
                final isSelected = t == _reminderTiming;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isDark ? colors.primary.withValues(alpha: 0.18) : colors.primarySoft,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                    ),
                    child: Icon(Icons.timer_outlined, color: colors.primary, size: 20),
                  ),
                  title: Text(
                    t,
                    style: TextStyle(
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      color: isSelected
                          ? colors.primary
                          : colors.textPrimary,
                    ),
                  ),
                  trailing: isSelected
                      ? Icon(Icons.check_circle_rounded, color: colors.primary)
                      : null,
                  onTap: () => Navigator.pop(ctx, t),
                );
              }),
            ],
          ),
        ),
      ),
    );

    if (selected != null && mounted) {
      setState(() => _reminderTiming = selected);
      await PrefService.setReminderTiming(selected);
      if (kDebugMode) {
        debugPrint('DEBUG: [Settings] Reminder lead timing changed to: $selected');
      }
      await NotificationService.rescheduleAllActiveReminders();
      _loadDebugInfo();
    }
  }

  Future<void> _showBatteryOptimizationDialog() async {
    final colors = context.colors;
    bool isIgnored = false;
    bool fullScreenAllowed = true;
    try {
      isIgnored = await _batteryChannel.invokeMethod<bool>('isBatteryOptimizationIgnored') ?? false;
    } catch (_) {}
    try {
      fullScreenAllowed = await AlarmService.canUseFullScreenIntent();
    } catch (_) {}

    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => SafeArea(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: colors.warningSoft,
                        borderRadius: BorderRadius.circular(AppRadii.md),
                      ),
                      child: Icon(Icons.battery_alert_rounded, color: colors.warning, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Reminders Not Ringing?',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Live Battery Optimization State Display
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isIgnored ? colors.successSoft : colors.warningSoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isIgnored ? colors.success : colors.warning,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isIgnored ? Icons.check_circle_rounded : Icons.warning_rounded,
                        color: isIgnored ? colors.success : colors.warning,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isIgnored
                              ? 'Battery optimization: Unrestricted (Ignored)'
                              : 'Battery optimization: Restricted (May silence background alerts)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isIgnored ? colors.success : colors.warning,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: fullScreenAllowed ? colors.successSoft : colors.dangerSoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: fullScreenAllowed ? colors.success : colors.danger,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        fullScreenAllowed ? Icons.screen_lock_portrait_rounded : Icons.warning_rounded,
                        color: fullScreenAllowed ? colors.success : colors.danger,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          fullScreenAllowed
                              ? 'Lock-screen full-screen alarm: Allowed'
                              : 'Lock-screen full-screen alarm: Disabled (Tap Enable below for off-screen ringing UI)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: fullScreenAllowed ? colors.success : colors.danger,
                          ),
                        ),
                      ),
                      if (!fullScreenAllowed)
                        TextButton(
                          onPressed: () async {
                            await AlarmService.openFullScreenIntentSettings();
                            final updatedFs = await AlarmService.canUseFullScreenIntent();
                            setModalState(() {
                              fullScreenAllowed = updatedFs;
                            });
                            _loadDebugInfo();
                          },
                          child: const Text('Enable'),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                Text(
                  'Custom Android battery savers (Xiaomi, Oppo, Vivo, Realme, OnePlus, Samsung) may silence reminders when your screen is locked. Enable these settings to ensure reminders buzz reliably:',
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                _buildOemGuideTile(
                  brand: 'Xiaomi / Redmi / Poco (MIUI / HyperOS)',
                  steps: '1. App Info -> Enable "Autostart"\n'
                      '2. Under Battery Saver, select "No restrictions"\n'
                      '3. Under Permissions, allow "Alarms & Reminders"',
                  colors: colors,
                ),
                _buildOemGuideTile(
                  brand: 'Oppo / Realme (ColorOS / Realme UI)',
                  steps: '1. App Info -> Battery usage\n'
                      '2. Enable "Allow background activity" & "Allow auto-launch"\n'
                      '3. In Special app access -> Alarms & Reminders, toggle ON',
                  colors: colors,
                ),
                _buildOemGuideTile(
                  brand: 'Vivo / iQOO (Funtouch OS / OriginOS)',
                  steps: '1. Settings -> Battery -> Background power consumption\n'
                      '2. Select Smart Reminder -> "High background power consumption"\n'
                      '3. In Permission management, enable "Autostart"',
                  colors: colors,
                ),
                _buildOemGuideTile(
                  brand: 'Samsung (One UI)',
                  steps: '1. Settings -> Apps -> Smart Reminder -> Battery\n'
                      '2. Choose "Unrestricted"\n'
                      '3. Ensure app is not listed under "Sleeping apps"',
                  colors: colors,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.primary,
                          side: BorderSide(color: colors.border),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () async {
                          try {
                            await _batteryChannel.invokeMethod('openBatteryOptimizationSettings');
                            // Refresh live state
                            final updated = await _batteryChannel.invokeMethod<bool>('isBatteryOptimizationIgnored') ?? false;
                            setModalState(() {
                              isIgnored = updated;
                            });
                          } catch (e) {
                            debugPrint('DEBUG: Error opening battery settings: $e');
                          }
                        },
                        child: const Text('Open Settings', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colors.primary,
                          foregroundColor: colors.onPrimary,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Got It', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOemGuideTile({required String brand, required String steps, required AppColors colors}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            brand,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            steps,
            style: TextStyle(
              fontSize: 12,
              color: colors.textSecondary,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showLogoutConfirmationDialog() async {
    final colors = context.colors;
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
        contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        actionsPadding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.dangerSoft,
                borderRadius: BorderRadius.circular(AppRadii.md),
              ),
              child: Icon(
                Icons.logout_rounded,
                color: colors.danger,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'Logout',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Are you sure you want to sign out from your account?',
          style: TextStyle(
            fontSize: 14,
            color: colors.textSecondary,
            height: 1.4,
          ),
        ),
        actions: [
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.textSecondary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      side: BorderSide(color: colors.border),
                    ),
                    onPressed: () => Navigator.pop(dialogCtx, false),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.danger,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () => Navigator.pop(dialogCtx, true),
                    child: const Text(
                      'Logout',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );


    if (shouldLogout == true && mounted) {
      if (kDebugMode) {
        debugPrint('DEBUG: [Settings] User logging out: clearing session, cache, and cancelling all notifications');
      }
      await PrefService.logout();
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDarkMode;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Top App Bar
            _buildAppBar(colors),

            // Settings Body
            Expanded(
              child: _isLoading
                  ? Center(
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
                      ),
                    )
                  : SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 1. NOTIFICATIONS SECTION
                          _buildSectionHeader('NOTIFICATIONS', colors),
                          _buildNotificationsCard(colors, isDark),
                          const SizedBox(height: 24),

                          // 2. APPEARANCE SECTION
                          _buildSectionHeader('APPEARANCE', colors),
                          _buildAppearanceCard(colors, isDark),
                          const SizedBox(height: 24),

                          // 3. REMINDERS SECTION
                          _buildSectionHeader('REMINDERS', colors),
                          _buildRemindersCard(colors, isDark),
                          const SizedBox(height: 24),

                          // 4. ACCOUNT SECTION
                          _buildSectionHeader('ACCOUNT', colors),
                          _buildAccountCard(colors, isDark),
                          const SizedBox(height: 32),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar(AppColors colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          bottom: BorderSide(
            color: colors.border,
            width: 1,
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.surfaceAlt,
                borderRadius: BorderRadius.circular(AppRadii.lg),
                border: Border.all(color: colors.border),
              ),
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: colors.textPrimary,
              ),
            ),
            onPressed: () => Navigator.pop(context),
          ),
          Text(
            'Settings',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: colors.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(width: 40),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, AppColors colors) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: GestureDetector(
        onLongPress: title == 'NOTIFICATIONS'
            ? () async {
                final ok = await NotificationService.showTestWorkStudyNotification();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(ok
                          ? 'Work & Study test notification triggered!'
                          : 'Failed to display test notification. Check logcat.'),
                      backgroundColor: ok ? colors.success : colors.danger,
                    ),
                  );
                }
              }
            : null,
        child: Text(
          title,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
            color: colors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildCardContainer({required List<Widget> children, required AppColors colors, required bool isDark}) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppRadii.xl),
        border: Border.all(color: colors.border),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: colors.shadow,
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.xl),
        child: Column(children: children),
      ),
    );
  }

  Widget _buildNotificationsCard(AppColors colors, bool isDark) {
    final dividerColor = colors.border;

    return _buildCardContainer(
      colors: colors,
      isDark: isDark,
      children: [
        _buildSwitchTile(
          icon: Icons.notifications_active_outlined,
          iconColor: colors.primary,
          iconBgColor: isDark ? colors.primary.withValues(alpha: 0.18) : colors.primarySoft,
          title: 'Notifications',
          subtitle: 'Enable reminder alerts and notifications',
          value: _notificationsEnabled,
          colors: colors,
          isDark: isDark,
          onChanged: (val) async {
            if (val) {
              // Master switch: verify OS notification permissions
              bool allowed = await NotificationService.areNotificationsEnabled();
              if (!allowed) {
                allowed = await NotificationService.requestNotificationPermission();
              }
              if (!allowed && mounted) {
                await showDialog(
                  context: context,
                  builder: (dCtx) => AlertDialog(
                    backgroundColor: colors.surface,
                    title: Text('Notifications Disabled', style: TextStyle(color: colors.textPrimary)),
                    content: Text(
                      'Notifications are blocked in your device settings. Open settings to enable reminder notifications.',
                      style: TextStyle(color: colors.textSecondary),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dCtx),
                        child: Text('Cancel', style: TextStyle(color: colors.textSecondary)),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colors.primary,
                          foregroundColor: colors.onPrimary,
                        ),
                        onPressed: () async {
                          Navigator.pop(dCtx);
                          try {
                            await _batteryChannel.invokeMethod('openBatteryOptimizationSettings');
                          } catch (_) {}
                        },
                        child: const Text('Open Settings'),
                      ),
                    ],
                  ),
                );
                allowed = await NotificationService.areNotificationsEnabled();
              }
              if (!allowed) {
                setState(() => _notificationsEnabled = false);
                await PrefService.setNotificationsEnabled(false);
                return;
              }
            }

            setState(() => _notificationsEnabled = val);
            await PrefService.setNotificationsEnabled(val);
            if (kDebugMode) {
              debugPrint('DEBUG: [Settings] Notifications switch toggled to: $val');
            }
            if (!val) {
              await NotificationService.cancelAll();
            } else {
              await NotificationService.rescheduleAllActiveReminders();
            }
            _loadDebugInfo();
          },
        ),
        Divider(height: 1, indent: 68, color: dividerColor),
        _buildSwitchTile(
          icon: Icons.volume_up_outlined,
          iconColor: colors.primary,
          iconBgColor: isDark ? colors.primary.withValues(alpha: 0.18) : colors.primarySoft,
          title: 'Sound',
          subtitle: 'Play sound for incoming notifications',
          value: _soundEnabled,
          enabled: _notificationsEnabled,
          colors: colors,
          isDark: isDark,
          onChanged: (val) async {
            setState(() => _soundEnabled = val);
            await PrefService.setSoundEnabled(val);
            if (kDebugMode) {
              debugPrint('DEBUG: [Settings] Sound switch toggled to: $val');
            }
            await NotificationService.rescheduleAllActiveReminders();
            _loadDebugInfo();
          },
        ),
        Divider(height: 1, indent: 68, color: dividerColor),
        _buildSwitchTile(
          icon: Icons.vibration_rounded,
          iconColor: colors.primary,
          iconBgColor: isDark ? colors.primary.withValues(alpha: 0.18) : colors.primarySoft,
          title: 'Vibration',
          subtitle: 'Vibrate device for reminder alerts',
          value: _vibrationEnabled,
          enabled: _notificationsEnabled,
          colors: colors,
          isDark: isDark,
          onChanged: (val) async {
            setState(() => _vibrationEnabled = val);
            await PrefService.setVibrationEnabled(val);
            if (kDebugMode) {
              debugPrint('DEBUG: [Settings] Vibration switch toggled to: $val');
            }
            await NotificationService.rescheduleAllActiveReminders();
            _loadDebugInfo();
          },
        ),
        Divider(height: 1, indent: 68, color: dividerColor),
        _buildSwitchTile(
          icon: Icons.record_voice_over_outlined,
          iconColor: colors.success,
          iconBgColor: colors.successSoft,
          title: 'Spoken Medicine Reminders',
          subtitle: 'Voice alert: "Medicine time. Please take your medicine."',
          value: _medicineTtsEnabled,
          enabled: _notificationsEnabled && _soundEnabled,
          colors: colors,
          isDark: isDark,
          onChanged: (val) async {
            setState(() => _medicineTtsEnabled = val);
            await PrefService.setMedicineTtsEnabled(val);
            if (kDebugMode) {
              debugPrint('DEBUG: [Settings] Spoken medicine reminders toggled to: $val');
            }
            if (!val) {
              await TtsService.stop();
            }
          },
        ),
        Divider(height: 1, indent: 68, color: dividerColor),
        _buildSwitchTile(
          icon: Icons.alarm,
          iconColor: colors.danger,
          iconBgColor: colors.dangerSoft,
          title: 'Alarm mode for all reminders',
          subtitle: 'Full-screen alarm with looping sound, power to stop & volume to snooze',
          value: _alarmModeEnabled,
          enabled: _notificationsEnabled,
          colors: colors,
          isDark: isDark,
          onChanged: (val) async {
            setState(() => _alarmModeEnabled = val);
            await PrefService.setAlarmModeEnabled(val);
            if (kDebugMode) {
              debugPrint('DEBUG: [Settings] Alarm mode toggled to: $val');
            }
            await NotificationService.rescheduleAllActiveReminders();
            _loadDebugInfo();
          },
        ),
        Divider(height: 1, indent: 68, color: dividerColor),
        _buildActionTile(
          icon: Icons.battery_alert_rounded,
          iconColor: colors.warning,
          iconBgColor: colors.warningSoft,
          title: 'Reminders not ringing?',
          subtitle: 'Fix battery & autostart restrictions for Xiaomi, Oppo, Vivo, etc.',
          colors: colors,
          isDark: isDark,
          trailingWidget: Icon(
            Icons.chevron_right_rounded,
            color: colors.textHint,
            size: 22,
          ),
          onTap: _showBatteryOptimizationDialog,
        ),
        Divider(height: 1, color: dividerColor),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'NOTIFICATION DIAGNOSTICS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                      color: colors.textSecondary,
                    ),
                  ),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                    icon: Icon(Icons.refresh_rounded, size: 18, color: colors.primary),
                    tooltip: 'Refresh Status',
                    onPressed: _loadDebugInfo,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: colors.surfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.border),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(Icons.public_rounded, size: 14, color: colors.textSecondary),
                        const SizedBox(width: 6),
                        Text('Timezone: ', style: TextStyle(fontSize: 11, color: colors.textSecondary)),
                        Expanded(
                          child: Text(
                            _debugTz ?? 'Detecting...',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: colors.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          _debugCanExact == true ? Icons.check_circle_rounded : Icons.warning_rounded,
                          size: 14,
                          color: _debugCanExact == true ? colors.success : colors.warning,
                        ),
                        const SizedBox(width: 6),
                        Text('Exact: ', style: TextStyle(fontSize: 11, color: colors.textSecondary)),
                        Text(
                          _debugCanExact != null ? (_debugCanExact! ? 'Allowed' : 'Denied') : 'Unknown',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: _debugCanExact == true ? colors.success : colors.warning,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text('Alerts: ', style: TextStyle(fontSize: 11, color: colors.textSecondary)),
                        Text(
                          _debugAreNotifs != null ? (_debugAreNotifs! ? 'Enabled' : 'Denied') : 'Unknown',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: _debugAreNotifs == true ? colors.success : colors.danger,
                          ),
                        ),
                        const Spacer(),
                        Text('Pending: ', style: TextStyle(fontSize: 11, color: colors.textSecondary)),
                        Text(
                          '$_debugPendingCount',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: colors.primary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          _debugFullScreenAllowed ? Icons.lock_open_rounded : Icons.warning_rounded,
                          size: 14,
                          color: _debugFullScreenAllowed ? colors.success : colors.danger,
                        ),
                        const SizedBox(width: 6),
                        Text('Lock-screen Alarm: ', style: TextStyle(fontSize: 11, color: colors.textSecondary)),
                        Expanded(
                          child: GestureDetector(
                            onTap: _debugFullScreenAllowed
                                ? null
                                : () async {
                                    await AlarmService.openFullScreenIntentSettings();
                                    _loadDebugInfo();
                                  },
                            child: Text(
                              _debugFullScreenAllowed ? 'Allowed' : 'Disabled (Tap to enable)',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _debugFullScreenAllowed ? colors.success : colors.danger,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        side: BorderSide(color: colors.border),
                      ),
                      onPressed: () async {
                        final ok = await NotificationService.showTestWorkStudyNotification();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(ok
                                  ? 'Work & Study test notification triggered!'
                                  : 'Failed to display test notification. Check logcat.'),
                              backgroundColor: ok ? colors.success : colors.danger,
                            ),
                          );
                          _loadDebugInfo();
                        }
                      },
                      child: const Text(
                        'Work & Study test notification',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: colors.onPrimary,
                        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () async {
                        final ok = await NotificationService.scheduleTestNotificationInOneMinute();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(ok
                                  ? 'Test scheduled for 1 minute from now!'
                                  : 'Failed to schedule 1-minute test.'),
                              backgroundColor: ok ? colors.success : colors.danger,
                            ),
                          );
                          _loadDebugInfo();
                        }
                      },
                      child: const Text(
                        'Schedule test in 1 minute',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAppearanceCard(AppColors colors, bool isDark) {
    return _buildCardContainer(
      colors: colors,
      isDark: isDark,
      children: [
        _buildSwitchTile(
          icon: Icons.dark_mode_outlined,
          iconColor: colors.primary,
          iconBgColor: isDark ? colors.primary.withValues(alpha: 0.18) : colors.primarySoft,
          title: 'Dark Mode',
          subtitle: 'Toggle dark appearance theme',
          value: _darkModeEnabled,
          colors: colors,
          isDark: isDark,
          onChanged: (val) {
            setState(() => _darkModeEnabled = val);
            context.read<ThemeProvider>().toggleTheme(val);
            if (kDebugMode) {
              debugPrint('DEBUG: [Settings] Dark mode toggled to: $val');
            }
          },
        ),
      ],
    );
  }

  Widget _buildRemindersCard(AppColors colors, bool isDark) {
    final dividerColor = colors.border;

    return _buildCardContainer(
      colors: colors,
      isDark: isDark,
      children: [
        _buildActionTile(
          icon: Icons.flag_outlined,
          iconColor: colors.warning,
          iconBgColor: colors.warningSoft,
          title: 'Default Priority',
          subtitle: 'Default priority for new reminders',
          colors: colors,
          isDark: isDark,
          trailingWidget: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: colors.warningSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _defaultPriority,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: colors.warning,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, size: 16, color: colors.warning),
              ],
            ),
          ),
          onTap: _showPrioritySelectionDialog,
        ),
        Divider(height: 1, indent: 68, color: dividerColor),
        _buildActionTile(
          icon: Icons.timer_outlined,
          iconColor: colors.success,
          iconBgColor: colors.successSoft,
          title: 'Notification Preferences',
          subtitle: _reminderTiming,
          colors: colors,
          isDark: isDark,
          trailingWidget: Icon(
            Icons.chevron_right_rounded,
            color: colors.textHint,
            size: 22,
          ),
          onTap: _showTimingSelectionDialog,
        ),
        Divider(height: 1, indent: 68, color: dividerColor),
        _buildSwitchTile(
          icon: Icons.auto_delete_outlined,
          iconColor: colors.primary,
          iconBgColor: isDark ? colors.primary.withValues(alpha: 0.18) : colors.primarySoft,
          title: 'Auto-Clear Completed',
          subtitle: 'Automatically archive finished reminders',
          value: _autoDeleteCompleted,
          colors: colors,
          isDark: isDark,
          onChanged: (val) async {
            setState(() => _autoDeleteCompleted = val);
            await PrefService.setAutoDeleteCompleted(val);
            if (kDebugMode) {
              debugPrint('DEBUG: [Settings] Auto-clear completed toggled to: $val');
            }
            if (val) {
              await NotificationService.rescheduleAllActiveReminders();
            }
          },
        ),
      ],
    );
  }

  Widget _buildAccountCard(AppColors colors, bool isDark) {
    final dividerColor = colors.border;

    return _buildCardContainer(
      colors: colors,
      isDark: isDark,
      children: [
        _buildActionTile(
          icon: Icons.lock_reset_rounded,
          iconColor: colors.warning,
          iconBgColor: colors.warningSoft,
          title: 'Change Password',
          subtitle: 'Update your account password',
          colors: colors,
          isDark: isDark,
          trailingWidget: Icon(
            Icons.chevron_right_rounded,
            color: colors.textHint,
            size: 22,
          ),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const ChangePasswordScreen()),
            );
          },
        ),
        Divider(height: 1, indent: 68, color: dividerColor),
        _buildActionTile(
          icon: Icons.logout_rounded,
          iconColor: colors.danger,
          iconBgColor: colors.dangerSoft,
          title: 'Logout',
          subtitle: 'Sign out from this device',
          isDestructive: true,
          colors: colors,
          isDark: isDark,
          trailingWidget: Icon(
            Icons.chevron_right_rounded,
            color: colors.danger,
            size: 22,
          ),
          onTap: _showLogoutConfirmationDialog,
        ),
      ],
    );
  }

  Widget _buildSwitchTile({
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    required AppColors colors,
    required bool isDark,
    bool enabled = true,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: enabled ? iconBgColor : colors.surfaceAlt,
              borderRadius: BorderRadius.circular(AppRadii.md),
            ),
            child: Icon(
              icon,
              color: enabled ? iconColor : colors.textHint,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: enabled ? colors.textPrimary : colors.textHint,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: enabled ? colors.textSecondary : colors.textHint,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            activeThumbColor: colors.primary,
            activeTrackColor: colors.chipBg,
            inactiveThumbColor: isDark ? colors.textSecondary : Colors.white,
            inactiveTrackColor: isDark ? colors.surfaceAlt : colors.border,
            onChanged: enabled ? onChanged : null,
          ),
        ],
      ),
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String title,
    required String subtitle,
    required Widget trailingWidget,
    required VoidCallback onTap,
    required AppColors colors,
    required bool isDark,
    bool isDestructive = false,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconBgColor,
                borderRadius: BorderRadius.circular(AppRadii.md),
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isDestructive ? colors.danger : colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            trailingWidget,
          ],
        ),
      ),
    );
  }
}
