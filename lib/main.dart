import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';
import 'firebase_options.dart';
import 'providers/theme_provider.dart';
import 'services/history_service.dart';
import 'services/notification_service.dart';
import 'services/onesignal_service.dart';
import 'services/pref_service.dart';
import 'theme/app_theme.dart';
import 'Screens/splash.dart';
import 'utils/shared_pref_util.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// Background initialization tasks executed in parallel after the first frame
Future<void> initializeBackgroundServices() async {
  final bgStopwatch = Stopwatch()..start();
  await Future.wait([
    () async {
      try {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      } catch (e) {
        debugPrint('DEBUG: [Init] Firebase init error: $e');
      }
    }(),
    () async {
      try {
        await OneSignalService.initialize(navKey: navigatorKey);
      } catch (e) {
        debugPrint('DEBUG: [Init] OneSignal init error: $e');
      }
    }(),
    () async {
      try {
        // NotificationService.initialize sets up timezone, channels, and TtsService
        // with requestPermissions: false so no permission prompt appears before the first screen
        await NotificationService.initialize(requestPermissions: false);
        // Check if app was cold-started from an alert or notification
        await NotificationService.checkColdStartNotification();
        await PrefService.syncPendingCompletions();
      } catch (e) {
        debugPrint('DEBUG: [Init] NotificationService init error: $e');
      }
    }(),
  ]);
  if (kDebugMode) {
    debugPrint('[LaunchTiming] Background services initialized in ${bgStopwatch.elapsedMilliseconds} ms');
  }
}

void main() async {
  final launchStopwatch = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  await SharedPrefUtil.init();
  // Delete any plaintext passwords stored by previous app versions
  await PrefService.purgeStoredPasswords();

  // Load saved theme mode before runApp to eliminate any wrong-theme flash
  final isDark = await PrefService.getDarkModeEnabled();
  ThemeProvider.updateSystemUiOverlay(isDark);

  if (kDebugMode) {
    debugPrint('[LaunchTiming] Time to runApp: ${launchStopwatch.elapsedMilliseconds} ms');
  }

  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (kDebugMode) {
      debugPrint('[LaunchTiming] Time to first frame: ${launchStopwatch.elapsedMilliseconds} ms');
    }
    // Launch background services asynchronously after the first frame renders
    initializeBackgroundServices();
  });

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider(initialDark: isDark)),
        ChangeNotifierProvider.value(value: HistoryService.instance),
      ],
      child: const SmartReminderApp(),
    ),
  );
}

class SmartReminderApp extends StatelessWidget {
  const SmartReminderApp({super.key});

  @override
  Widget build(BuildContext context) {
    ThemeProvider? themeProvider;
    try {
      themeProvider = context.watch<ThemeProvider>();
    } catch (_) {}
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'Smart Reminder',
      debugShowCheckedModeBanner: false,
      themeMode: themeProvider?.themeMode ?? ThemeMode.light,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      home: const SplashScreen(),
    );
  }
}
