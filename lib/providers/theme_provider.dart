import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/pref_service.dart';
import '../theme/app_theme.dart';

class ThemeProvider extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.light;

  ThemeProvider({bool initialDark = false}) {
    _themeMode = initialDark ? ThemeMode.dark : ThemeMode.light;
    updateSystemUiOverlay(initialDark);
  }

  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode == ThemeMode.dark;

  static void updateSystemUiOverlay(bool isDark) {
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: isDark ? AppColors.dark.navBarBg : AppColors.light.navBarBg,
        systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      ),
    );
  }

  Future<void> toggleTheme(bool isDark) async {
    _themeMode = isDark ? ThemeMode.dark : ThemeMode.light;
    updateSystemUiOverlay(isDark);
    notifyListeners();
    await PrefService.setDarkModeEnabled(isDark);
  }
}
