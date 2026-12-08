import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// A comprehensive utility class for handling all SharedPreferences 
/// operations synchronously and asynchronously in Flutter.
class SharedPrefUtil {
  static SharedPreferences? _prefs;

  /// Call this during app startup (e.g. in `main.dart`) to enable synchronous getters.
  static Future<SharedPreferences> init() async {
    _prefs ??= await SharedPreferences.getInstance();
    return _prefs!;
  }

  /// Internal getter to ensure SharedPreferences instance is available.
  static Future<SharedPreferences> get _instance async {
    _prefs ??= await SharedPreferences.getInstance();
    return _prefs!;
  }

  // ===========================================================================
  // STRING OPERATIONS
  // ===========================================================================

  /// Save a String value
  static Future<bool> setString(String key, String value) async {
    final prefs = await _instance;
    return await prefs.setString(key, value);
  }

  /// Get a String value (returns [defaultValue] if null)
  static String getString(String key, {String defaultValue = ''}) {
    return _prefs?.getString(key) ?? defaultValue;
  }

  /// Async getter for String
  static Future<String> getStringAsync(String key, {String defaultValue = ''}) async {
    final prefs = await _instance;
    return prefs.getString(key) ?? defaultValue;
  }

  // ===========================================================================
  // BOOLEAN OPERATIONS
  // ===========================================================================

  /// Save a boolean value
  static Future<bool> setBool(String key, bool value) async {
    final prefs = await _instance;
    return await prefs.setBool(key, value);
  }

  /// Get a boolean value (returns [defaultValue] if null)
  static bool getBool(String key, {bool defaultValue = false}) {
    return _prefs?.getBool(key) ?? defaultValue;
  }

  /// Async getter for boolean
  static Future<bool> getBoolAsync(String key, {bool defaultValue = false}) async {
    final prefs = await _instance;
    return prefs.getBool(key) ?? defaultValue;
  }

  // ===========================================================================
  // INTEGER OPERATIONS
  // ===========================================================================

  /// Save an integer value
  static Future<bool> setInt(String key, int value) async {
    final prefs = await _instance;
    return await prefs.setInt(key, value);
  }

  /// Get an integer value (returns [defaultValue] if null)
  static int getInt(String key, {int defaultValue = 0}) {
    return _prefs?.getInt(key) ?? defaultValue;
  }

  /// Async getter for integer
  static Future<int> getIntAsync(String key, {int defaultValue = 0}) async {
    final prefs = await _instance;
    return prefs.getInt(key) ?? defaultValue;
  }

  // ===========================================================================
  // DOUBLE OPERATIONS
  // ===========================================================================

  /// Save a double value
  static Future<bool> setDouble(String key, double value) async {
    final prefs = await _instance;
    return await prefs.setDouble(key, value);
  }

  /// Get a double value (returns [defaultValue] if null)
  static double getDouble(String key, {double defaultValue = 0.0}) {
    return _prefs?.getDouble(key) ?? defaultValue;
  }

  /// Async getter for double
  static Future<double> getDoubleAsync(String key, {double defaultValue = 0.0}) async {
    final prefs = await _instance;
    return prefs.getDouble(key) ?? defaultValue;
  }

  // ===========================================================================
  // STRING LIST OPERATIONS
  // ===========================================================================

  /// Save a list of Strings
  static Future<bool> setStringList(String key, List<String> value) async {
    final prefs = await _instance;
    return await prefs.setStringList(key, value);
  }

  /// Get a list of Strings (returns [defaultValue] or empty list if null)
  static List<String> getStringList(String key, {List<String>? defaultValue}) {
    return _prefs?.getStringList(key) ?? defaultValue ?? <String>[];
  }

  /// Async getter for String list
  static Future<List<String>> getStringListAsync(String key, {List<String>? defaultValue}) async {
    final prefs = await _instance;
    return prefs.getStringList(key) ?? defaultValue ?? <String>[];
  }

  // ===========================================================================
  // JSON / MAP / OBJECT OPERATIONS
  // ===========================================================================

  /// Save a Map/JSON object by serializing it to JSON String
  static Future<bool> setJson(String key, Map<String, dynamic> jsonMap) async {
    final jsonString = jsonEncode(jsonMap);
    return await setString(key, jsonString);
  }

  /// Get a Map/JSON object (returns null if key doesn't exist or on parse failure)
  static Map<String, dynamic>? getJson(String key) {
    final jsonString = getString(key);
    if (jsonString.isEmpty) return null;
    try {
      return jsonDecode(jsonString) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Async getter for Map/JSON object
  static Future<Map<String, dynamic>?> getJsonAsync(String key) async {
    final jsonString = await getStringAsync(key);
    if (jsonString.isEmpty) return null;
    try {
      return jsonDecode(jsonString) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Save a list of JSON objects
  static Future<bool> setJsonList(String key, List<Map<String, dynamic>> list) async {
    final jsonString = jsonEncode(list);
    return await setString(key, jsonString);
  }

  /// Get a list of JSON objects
  static List<Map<String, dynamic>> getJsonList(String key) {
    final jsonString = getString(key);
    if (jsonString.isEmpty) return [];
    try {
      final decoded = jsonDecode(jsonString) as List;
      return decoded.cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }

  // ===========================================================================
  // MANAGEMENT / UTILITY METHODS
  // ===========================================================================

  /// Check if a key exists in SharedPreferences
  static bool containsKey(String key) {
    return _prefs?.containsKey(key) ?? false;
  }

  /// Check if a key exists (Async)
  static Future<bool> containsKeyAsync(String key) async {
    final prefs = await _instance;
    return prefs.containsKey(key);
  }

  /// Remove a specific key
  static Future<bool> remove(String key) async {
    final prefs = await _instance;
    return await prefs.remove(key);
  }

  /// Clear all stored keys in SharedPreferences
  static Future<bool> clear() async {
    final prefs = await _instance;
    return await prefs.clear();
  }

  /// Get all keys currently stored
  static Set<String> getKeys() {
    return _prefs?.getKeys() ?? {};
  }

  /// Reload stored data from disk
  static Future<void> reload() async {
    final prefs = await _instance;
    await prefs.reload();
  }
}
