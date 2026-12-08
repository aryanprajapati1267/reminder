import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'pref_service.dart';

/// Service responsible for text-to-speech announcements, especially for
/// spoken medicine reminders (e.g. "Medicine time. Please take your medicine.").
class TtsService {
  static final FlutterTts _flutterTts = FlutterTts();
  static bool _isInitialized = false;

  /// Whether TTS engine is initialized
  static bool get isInitialized => _isInitialized;

  /// Initialize TTS engine settings (language, rate, volume, pitch)
  static Future<void> initialize() async {
    if (_isInitialized) return;
    try {
      if (!kIsWeb) {
        await _flutterTts.setLanguage("en-US");
        await _flutterTts.setSpeechRate(0.5);
        await _flutterTts.setVolume(1.0);
        await _flutterTts.setPitch(1.0);
      }
      _isInitialized = true;
      debugPrint('TtsService initialized successfully');
    } catch (e) {
      debugPrint('DEBUG: Error initializing TtsService: $e');
    }
  }

  /// Speaks the given text if sound and TTS are enabled.
  static Future<void> speak(String text) async {
    try {
      final soundEnabled = await PrefService.getSoundEnabled();
      if (!soundEnabled) {
        debugPrint('TtsService: Sound disabled in preferences, skipping speech');
        return;
      }

      if (!_isInitialized) {
        await initialize();
      }

      await _flutterTts.stop();
      await _flutterTts.speak(text);
    } catch (e) {
      debugPrint('DEBUG: Error speaking with TtsService: $e');
    }
  }

  @visibleForTesting
  static final List<String> spokenHistory = [];

  @visibleForTesting
  static void clearHistory() => spokenHistory.clear();

  /// Speaks a spoken reminder for medicine:
  /// e.g. "Medicine time. Please take your [medicineTitle]." or "Medicine time. Please take your medicine."
  static Future<void> speakMedicineReminder({String? medicineTitle}) async {
    try {
      final ttsEnabled = await PrefService.getMedicineTtsEnabled();
      if (!ttsEnabled) {
        debugPrint('TtsService: Medicine TTS disabled in preferences, skipping');
        return;
      }

      final String spokenText;
      if (medicineTitle != null && medicineTitle.trim().isNotEmpty) {
        spokenText = "Medicine time. Please take your ${medicineTitle.trim()}.";
      } else {
        spokenText = "Medicine time. Please take your medicine.";
      }

      spokenHistory.add(spokenText);
      await speak(spokenText);
    } catch (e) {
      debugPrint('DEBUG: Error speaking medicine reminder: $e');
    }
  }

  /// Speaks a spoken reminder for Work or Study tasks
  static Future<void> speakWorkStudyReminder({
    required String category,
    required String title,
  }) async {
    try {
      final soundEnabled = await PrefService.getSoundEnabled();
      if (!soundEnabled) {
        debugPrint('TtsService: Sound disabled in preferences, skipping speech');
        return;
      }

      final cat = category.trim().toLowerCase();
      final prefix = cat == 'work' ? 'Work reminder.' : 'Study reminder.';
      final cleanTitle = title.trim();
      final spokenText = cleanTitle.isNotEmpty
          ? '$prefix $cleanTitle.'
          : '$prefix You have a scheduled task.';

      spokenHistory.add(spokenText);
      await speak(spokenText);
    } catch (e) {
      debugPrint('DEBUG: Error speaking work/study reminder: $e');
    }
  }

  /// Automatically dispatches speech announcement according to category rules:
  /// - Personal: No automatic spoken announcement (even if High priority)
  /// - Work: Spoken announcement
  /// - Study: Spoken announcement
  /// - Medicine: "Medicine time. Please take your [title]."
  static Future<void> speakReminder({
    required String category,
    required String title,
  }) async {
    final catLower = category.trim().toLowerCase();
    final titleLower = title.trim().toLowerCase();

    final isMedicine = catLower == 'medicine' ||
        catLower == 'medical' ||
        (catLower == 'health' &&
            (titleLower.contains('medicine') ||
                titleLower.contains('pill') ||
                titleLower.contains('tablet') ||
                titleLower.contains('dose') ||
                titleLower.contains('rx') ||
                titleLower.contains('medication')));

    if (isMedicine) {
      await speakMedicineReminder(medicineTitle: title);
      return;
    }

    if (catLower == 'work' || catLower == 'study') {
      await speakWorkStudyReminder(category: category, title: title);
      return;
    }

    // Personal & general categories: No automatic spoken announcement
  }

  /// Immediately stop any ongoing speech
  static Future<void> stop() async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }
    try {
      await _flutterTts.stop();
    } catch (e) {
      debugPrint('DEBUG: Error stopping TtsService: $e');
    }
  }
}
