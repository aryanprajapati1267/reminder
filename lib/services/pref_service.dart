import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/reminder.dart';
import '../utils/shared_pref_util.dart';
import 'api_client.dart';
import 'notification_service.dart';
import 'onesignal_service.dart';
import 'history_service.dart';

class ReminderFetchResult {
  final bool success;
  final bool unauthorized;
  final String? message;
  final List<Reminder> reminders;

  const ReminderFetchResult({
    required this.success,
    this.unauthorized = false,
    this.message,
    this.reminders = const [],
  });
}

class PrefService {
  static const String _keyIsLoggedIn = 'isLoggedIn';
  static const String _keyUserName = 'userName';
  static const String _keyUserEmail = 'userEmail';
  static const String _keyUserId = 'userId';
  static const String _keySessionToken = 'sessionToken';
  static const String _keyProfileImagePath = 'userProfileImagePath';
  static const String _keyProfileImagePrefix = 'profile_image_';
  static const String _keyRegisteredUsers = 'registered_users';
  static const String _keyOneSignalVerificationShown = 'onesignal_verification_shown';

  /// Broadcasts changes to the active user's profile info (name, avatar, session).
  static final ValueNotifier<int> profileRevision = ValueNotifier<int>(0);

  /// Notifies mounted profile/avatar widgets that the cached user profile changed.
  static void notifyProfileChanged() {
    profileRevision.value++;
  }

  static const Set<String> _sensitiveLogKeys = {
    'password',
    'currentpassword',
    'newpassword',
    'token',
    'sessiontoken',
    'resettoken',
    'otp',
  };

  /// Redacts passwords, OTPs, and session/reset tokens before logging maps.
  @visibleForTesting
  static Map<String, dynamic> sanitizeForLog(Map<String, dynamic> data) {
    return data.map((key, value) {
      if (_sensitiveLogKeys.contains(key.toString().trim().toLowerCase())) {
        return MapEntry(key, '***');
      }
      if (value is Map) {
        return MapEntry(key, sanitizeForLog(Map<String, dynamic>.from(value)));
      }
      return MapEntry(key, value);
    });
  }

  /// Removes any legacy plaintext passwords persisted in SharedPreferences.
  static Future<void> purgeStoredPasswords() async {
    try {
      await SharedPrefUtil.remove('password');
      await SharedPrefUtil.remove('userPassword');
      await SharedPrefUtil.remove('user_password');

      final raw = await SharedPrefUtil.getStringAsync(_keyRegisteredUsers);
      if (raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          bool changed = false;
          final cleaned = <Map<String, dynamic>>[];
          for (final entry in decoded) {
            if (entry is Map) {
              final map = Map<String, dynamic>.from(entry);
              if (map.containsKey('password')) {
                map.remove('password');
                changed = true;
              }
              cleaned.add(map);
            }
          }
          if (changed) {
            await SharedPrefUtil.setJsonList(_keyRegisteredUsers, cleaned);
          }
        }
      }
    } catch (e) {
      debugPrint('DEBUG: Error purging stored passwords: $e');
    }
  }

  static Future<void> _upsertLocalUserProfileCache({
    required String email,
    String? name,
    String? id,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return;
    final users = await getRegisteredUsers();
    int userIndex = -1;
    for (int i = 0; i < users.length; i++) {
      if ((users[i]['email'] as String? ?? '').trim().toLowerCase() == cleanEmail) {
        userIndex = i;
        break;
      }
    }
    if (userIndex != -1) {
      users[userIndex].remove('password');
      if (name != null && name.trim().isNotEmpty) {
        users[userIndex]['name'] = name.trim();
      }
      if (id != null && id.trim().isNotEmpty) {
        users[userIndex]['id'] = id.trim();
      }
    } else {
      users.add({
        'name': (name != null && name.trim().isNotEmpty) ? name.trim() : 'User',
        'email': cleanEmail,
        if (id != null && id.trim().isNotEmpty) 'id': id.trim(),
      });
    }
    await SharedPrefUtil.setJsonList(_keyRegisteredUsers, users);
  }

  static Future<String?> getSessionToken() async {
    final token = (await SharedPrefUtil.getStringAsync(_keySessionToken)).trim();
    return token.isNotEmpty ? token : null;
  }

  static Future<void> setSessionToken(String? token) async {
    final clean = (token ?? '').trim();
    if (clean.isEmpty) {
      await SharedPrefUtil.remove(_keySessionToken);
    } else {
      await SharedPrefUtil.setString(_keySessionToken, clean);
    }
  }

  static const String appsScriptUrl =
      'https://script.google.com/macros/s/AKfycbw9bmLhksTAH7iO1ptSSgOWKpzcqZkMq0ndWRvE5PSIpsQYzaYdXMqqGIVsaeTI8gKv-Q/exec';

  static Future<Map<String, dynamic>> Function(Map<String, dynamic> payload)? _mockHandler;

  @visibleForTesting
  static void setMockHandler(Future<Map<String, dynamic>> Function(Map<String, dynamic> payload)? handler) {
    _mockHandler = handler;
  }

  static final Dio _dio = () {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 15),
        followRedirects: true,
        maxRedirects: 5,
        validateStatus: (status) => status != null && status < 500,
      ),
    );
    return dio;
  }();

  /// Helper to send HTTP POST to Google Apps Script and follow 302/307 redirects to get the JSON payload.
  static Future<Map<String, dynamic>> _postToAppsScript(Map<String, dynamic> payload) async {
    if (_mockHandler != null) {
      return await _mockHandler!(payload);
    }
    try {
      final response = await _dio.post(
        appsScriptUrl,
        data: jsonEncode(payload),
        options: Options(
          headers: {
            'Content-Type': 'text/plain;charset=utf-8',
          },
          followRedirects: true,
          validateStatus: (status) => status != null && status < 500,
        ),
      );

      // Google Apps Script responds with 302 Found containing the user_content redirect URL in the Location header
      if (response.statusCode == 301 ||
          response.statusCode == 302 ||
          response.statusCode == 303 ||
          response.statusCode == 307 ||
          response.statusCode == 308) {
        final redirectUrl = response.headers.value('location');
        if (redirectUrl != null && redirectUrl.isNotEmpty) {
          final redirectResponse = await _dio.get(
            redirectUrl,
            options: Options(
              responseType: ResponseType.plain,
            ),
          );

          return _parseResponseData(redirectResponse.data);
        }
      }

      return _parseResponseData(response.data);
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error. Please check your internet connection.',
      };
    }
  }

  static Map<String, dynamic> _parseResponseData(dynamic data) {
    if (data == null) {
      return {'success': false, 'message': 'Empty response received from server'};
    }
    if (data is Map<String, dynamic>) {
      return data;
    }
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.isEmpty) {
        return {'success': false, 'message': 'Empty response from server'};
      }
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
      } catch (_) {
        return {'success': false, 'message': 'Invalid server response format'};
      }
    }
    return {'success': false, 'message': 'Unexpected server response'};
  }

  /// Register a new user with Google Sheets via Google Apps Script
  static Future<Map<String, dynamic>> registerUserApi({
    required String name,
    required String email,
    required String password,
  }) async {
    final payload = {
      'action': 'signup',
      'name': name.trim(),
      'email': email.trim(),
      'password': password,
    };

    return await _postToAppsScript(payload);
  }

  /// Register a new user (returns true ONLY when server confirms creation)
  static Future<bool> registerUser({
    required String name,
    required String email,
    required String password,
  }) async {
    final result = await registerUserApi(
      name: name,
      email: email,
      password: password,
    );

    if (result['success'] == true) {
      String? createdId;
      if (result['user'] is Map<String, dynamic>) {
        final u = result['user'] as Map<String, dynamic>;
        if (u['id'] != null && u['id'].toString().trim().isNotEmpty) {
          createdId = u['id'].toString().trim();
          await SharedPrefUtil.setString(_keyUserId, createdId);
        }
      }
      await _upsertLocalUserProfileCache(
        email: email,
        name: name,
        id: createdId,
      );
      return true;
    }

    return false;
  }

  /// Add a new reminder to Google Sheets via Retrofit / ApiClient
  static Future<Map<String, dynamic>> addReminderApi({
    required Map<String, dynamic> reminder,
  }) async {
    final userId = (reminder['userId']?.toString().isNotEmpty == true)
        ? reminder['userId'].toString()
        : await getUserId();

    if (userId == null || userId.isEmpty) {
      debugPrint('DEBUG: Error - Cannot add reminder: No userId found in user session.');
      return {
        'success': false,
        'message': 'No logged-in user found. Please login first.',
      };
    }

    // Ensure valid date (YYYY-MM-DD)
    String dateStr = reminder['date']?.toString() ?? '';
    if (dateStr.isEmpty) {
      final now = DateTime.now();
      dateStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    }

    // Ensure clean time
    String timeStr = reminder['time']?.toString() ?? '10:00 AM';
    if (timeStr.contains('•')) {
      timeStr = timeStr.split('•').last.trim();
    }

    final sessionToken = await getSessionToken();

    // The Apps Script expects action 'addReminder' with: action, userId, title, description, date, time, category, priority, repeat, status, completed, token
    final payload = <String, dynamic>{
      'action': 'addReminder',
      'userId': userId,
      if (sessionToken != null && sessionToken.isNotEmpty) 'token': sessionToken,
      'title': reminder['fullTitle'] ?? reminder['title'] ?? 'New Reminder',
      'description': reminder['fullDescription'] ?? reminder['description'] ?? '',
      'date': dateStr,
      'time': timeStr,
      'category': reminder['category'] ?? 'General',
      'priority': reminder['priority'] ?? 'Medium',
      'repeat': reminder['repeat'] ?? 'None',
      'status': (reminder['completed'] == true || reminder['isCompleted'] == true) ? 'Completed' : 'Pending',
      'completed': reminder['completed'] == true || reminder['isCompleted'] == true,
    };

    debugPrint('DEBUG: Adding reminder for userId = $userId');
    debugPrint('DEBUG: addReminder request = ${sanitizeForLog(payload)}');

    if (_mockHandler != null) {
      return await _mockHandler!(payload);
    }

    try {
      final response = await ApiClient.apiService.addReminder(payload);
      final responseMap = _parseResponseData(response);
      debugPrint('DEBUG: addReminder response = ${sanitizeForLog(responseMap)}');
      if (responseMap['success'] == true || responseMap['unauthorized'] == true) {
        return responseMap;
      }
    } catch (e) {
      debugPrint('DEBUG: addReminder error response = $e');
    }

    try {
      final fallbackResponse = await _postToAppsScript(payload);
      debugPrint('DEBUG: addReminder fallback response = ${sanitizeForLog(fallbackResponse)}');
      return fallbackResponse;
    } catch (e) {
      return {
        'success': false,
        'message': 'Failed to save reminder to Google Sheets: $e',
      };
    }
  }

  static Future<ReminderFetchResult>? _inFlightGetReminders;
  static String? _inFlightUserId;

  static List<Reminder> _parseReminderList(dynamic list, String uid) {
    if (list is! List) return const [];
    return list
        .map((e) => Reminder.fromJson(Map<String, dynamic>.from(e as Map)))
        .where((r) => r.userId == uid)
        .toList();
  }

  /// Get reminders for user from Google Sheets with explicit auth/error status
  static Future<ReminderFetchResult> fetchRemindersWithStatus({String? userId}) async {
    final uid = userId ?? await getUserId();
    if (uid == null || uid.isEmpty) {
      debugPrint('DEBUG: getRemindersApi aborted - no logged-in userId');
      return const ReminderFetchResult(
        success: false,
        message: 'No logged-in user session found.',
      );
    }

    if (_inFlightGetReminders != null && _inFlightUserId == uid) {
      debugPrint('DEBUG: getRemindersApi already in flight for userId = $uid, returning active future');
      return _inFlightGetReminders!;
    }

    _inFlightUserId = uid;
    final future = _fetchRemindersInternal(uid);
    _inFlightGetReminders = future;
    try {
      return await future;
    } finally {
      if (_inFlightUserId == uid) {
        _inFlightGetReminders = null;
        _inFlightUserId = null;
      }
    }
  }

  /// Get reminders for user from Google Sheets via Retrofit / ApiClient
  static Future<List<Reminder>> getRemindersApi({String? userId}) async {
    final result = await fetchRemindersWithStatus(userId: userId);
    return result.reminders;
  }

  static Future<ReminderFetchResult> _fetchRemindersInternal(String uid) async {
    debugPrint('DEBUG: Calling getReminders for userId = $uid');
    final sessionToken = await getSessionToken();
    if (_mockHandler != null) {
      final res = await _mockHandler!({
        'action': 'getReminders',
        'userId': uid,
        if (sessionToken != null && sessionToken.isNotEmpty) 'token': sessionToken,
      });
      if (res['success'] == true) {
        return ReminderFetchResult(
          success: true,
          reminders: _parseReminderList(res['reminders'] ?? res['data'], uid),
        );
      }
      return ReminderFetchResult(
        success: false,
        unauthorized: res['unauthorized'] == true,
        message: res['message']?.toString(),
      );
    }

    String? lastErrorMessage;
    try {
      final response = await ApiClient.apiService.getReminders(
        'getReminders',
        uid,
        token: sessionToken,
      );
      final data = _parseResponseData(response);
      debugPrint('DEBUG: getReminders response = ${sanitizeForLog(data)}');
      if (data['success'] == true) {
        return ReminderFetchResult(
          success: true,
          reminders: _parseReminderList(data['reminders'] ?? data['data'], uid),
        );
      }
      if (data['unauthorized'] == true) {
        return ReminderFetchResult(
          success: false,
          unauthorized: true,
          message: data['message']?.toString(),
        );
      }
      lastErrorMessage = data['message']?.toString();
    } catch (e) {
      lastErrorMessage = e.toString();
      debugPrint('DEBUG: getReminders error response = $e');
    }

    try {
      final postData = await _postToAppsScript({
        'action': 'getReminders',
        'userId': uid,
        if (sessionToken != null && sessionToken.isNotEmpty) 'token': sessionToken,
      });
      debugPrint('DEBUG: getReminders fallback response = ${sanitizeForLog(postData)}');
      if (postData['success'] == true) {
        return ReminderFetchResult(
          success: true,
          reminders: _parseReminderList(postData['reminders'] ?? postData['data'], uid),
        );
      }
      return ReminderFetchResult(
        success: false,
        unauthorized: postData['unauthorized'] == true,
        message: postData['message']?.toString() ?? lastErrorMessage,
      );
    } catch (e) {
      debugPrint('DEBUG: getReminders fallback error = $e');
      return ReminderFetchResult(
        success: false,
        message: lastErrorMessage ?? e.toString(),
      );
    }
  }

  /// Update an existing reminder in Google Sheets via Retrofit / ApiClient
  static Future<Map<String, dynamic>> updateReminderApi({
    required Map<String, dynamic> reminder,
  }) async {
    final userId = (reminder['userId']?.toString().isNotEmpty == true)
        ? reminder['userId'].toString()
        : await getUserId();

    if (userId == null || userId.isEmpty) {
      debugPrint('DEBUG: updateReminderApi error - no logged-in userId');
      return {'success': false, 'message': 'No logged-in user session found.'};
    }

    String dateStr = reminder['date']?.toString() ?? '';
    if (dateStr.isEmpty) {
      final now = DateTime.now();
      dateStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    }

    String timeStr = reminder['time']?.toString() ?? '10:00 AM';
    if (timeStr.contains('•')) {
      timeStr = timeStr.split('•').last.trim();
    }

    final sessionToken = await getSessionToken();
    final payload = <String, dynamic>{
      'action': 'updateReminder',
      'id': reminder['id']?.toString() ?? reminder['ReminderID']?.toString() ?? '',
      'userId': userId,
      if (sessionToken != null && sessionToken.isNotEmpty) 'token': sessionToken,
      'title': reminder['fullTitle'] ?? reminder['title'] ?? '',
      'description': reminder['fullDescription'] ?? reminder['description'] ?? '',
      'date': dateStr,
      'time': timeStr,
      'category': reminder['category'] ?? 'General',
      'priority': reminder['priority'] ?? 'Medium',
      'repeat': reminder['repeat'] ?? 'None',
      'status': (reminder['completed'] == true || reminder['isCompleted'] == true) ? 'Completed' : 'Pending',
      'completed': reminder['completed'] == true || reminder['isCompleted'] == true,
    };

    debugPrint('DEBUG: updateReminder request = ${sanitizeForLog(payload)}');
    if (_mockHandler != null) {
      return await _mockHandler!(payload);
    }
    try {
      final response = await ApiClient.apiService.updateReminder(payload);
      final responseMap = _parseResponseData(response);
      debugPrint('DEBUG: updateReminder response = ${sanitizeForLog(responseMap)}');
      if (responseMap['success'] == true || responseMap['unauthorized'] == true) {
        return responseMap;
      }
    } catch (e) {
      debugPrint('DEBUG: updateReminder error response = $e');
    }

    try {
      final fallbackResponse = await _postToAppsScript(payload);
      debugPrint('DEBUG: updateReminder fallback response = ${sanitizeForLog(fallbackResponse)}');
      return fallbackResponse;
    } catch (e) {
      return {'success': false, 'message': 'Failed to update reminder: $e'};
    }
  }

  /// Delete a reminder from Google Sheets via Retrofit / ApiClient
  static Future<Map<String, dynamic>> deleteReminderApi({
    required String id,
    String? userId,
  }) async {
    final uid = userId ?? await getUserId();
    if (uid == null || uid.isEmpty) {
      debugPrint('DEBUG: deleteReminderApi error - no logged-in userId');
      return {'success': false, 'message': 'No logged-in user session found.'};
    }

    final sessionToken = await getSessionToken();
    final payload = <String, dynamic>{
      'action': 'deleteReminder',
      'id': id,
      'userId': uid,
      if (sessionToken != null && sessionToken.isNotEmpty) 'token': sessionToken,
    };

    debugPrint('DEBUG: deleteReminder request = ${sanitizeForLog(payload)}');
    if (_mockHandler != null) {
      return await _mockHandler!(payload);
    }
    try {
      final response = await ApiClient.apiService.deleteReminder(payload);
      final responseMap = _parseResponseData(response);
      debugPrint('DEBUG: deleteReminder response = ${sanitizeForLog(responseMap)}');
      if (responseMap['success'] == true || responseMap['unauthorized'] == true) {
        return responseMap;
      }
    } catch (e) {
      debugPrint('DEBUG: deleteReminder error response = $e');
    }

    try {
      final fallbackResponse = await _postToAppsScript(payload);
      debugPrint('DEBUG: deleteReminder fallback response = ${sanitizeForLog(fallbackResponse)}');
      return fallbackResponse;
    } catch (e) {
      return {'success': false, 'message': 'Failed to delete reminder: $e'};
    }
  }

  /// Authenticate user credentials against Google Sheets via Google Apps Script
  static Future<Map<String, dynamic>?> authenticateUser({
    required String email,
    required String password,
  }) async {
    final payload = {
      'action': 'login',
      'email': email.trim(),
      'password': password,
    };

    final result = await _postToAppsScript(payload);

    if (result['success'] == true) {
      Map<String, dynamic> userMap = {};
      if (result['user'] is Map<String, dynamic>) {
        userMap = Map<String, dynamic>.from(result['user'] as Map);
      } else if (result['data'] is Map<String, dynamic>) {
        userMap = Map<String, dynamic>.from(result['data'] as Map);
      } else {
        userMap = {'email': email.trim()};
      }
      userMap.remove('password');

      final rawToken =
          (result['token'] ?? result['sessionToken'] ?? userMap['token'] ?? '')
              .toString()
              .trim();
      if (rawToken.isNotEmpty) {
        userMap['token'] = rawToken;
        await setSessionToken(rawToken);
      }

      final userId = userMap['id']?.toString().trim() ?? '';
      if (userId.isNotEmpty) {
        await SharedPrefUtil.setString(_keyUserId, userId);
      }

      // Sync verified non-password profile details locally
      final userName = userMap['name'] as String? ?? await getUserName() ?? 'User';
      await _upsertLocalUserProfileCache(
        email: (userMap['email'] as String?) ?? email,
        name: userName,
        id: userId,
      );

      return userMap;
    }

    return null;
  }

  // ===========================================================================
  // EMAIL OTP API METHODS
  // ===========================================================================

  /// Send Signup OTP via Google Apps Script
  static Future<Map<String, dynamic>> sendSignupOtpApi(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    final result = await _postToAppsScript({
      'action': 'sendSignupOtp',
      'email': cleanEmail,
    });

    if (result['success'] == true) {
      return result;
    }

    final msg = (result['message'] ?? '').toString().trim();
    return {
      'success': false,
      'message': msg.isNotEmpty ? msg : 'Failed to send verification code.',
    };
  }

  /// Send Login OTP via Google Apps Script
  static Future<Map<String, dynamic>> sendLoginOtpApi(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    final result = await _postToAppsScript({
      'action': 'sendLoginOtp',
      'email': cleanEmail,
    });

    if (result['success'] == true) {
      return result;
    }

    final msg = (result['message'] ?? '').toString().trim();
    return {
      'success': false,
      'message': msg.isNotEmpty ? msg : 'Failed to send login verification code.',
    };
  }

  /// Send Password Reset OTP via Google Apps Script
  static Future<Map<String, dynamic>> sendResetOtpApi(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    final result = await _postToAppsScript({
      'action': 'sendResetOtp',
      'email': cleanEmail,
    });

    if (result['success'] == true) {
      return result;
    }

    final msg = (result['message'] ?? '').toString().trim();
    return {
      'success': false,
      'message': msg.isNotEmpty ? msg : 'Failed to send password reset code.',
    };
  }

  /// Verify 6-digit OTP via Google Apps Script
  static Future<Map<String, dynamic>> verifyOtpApi({
    required String email,
    required String otp,
    required String purpose,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanOtp = otp.trim();
    final cleanPurpose = purpose.trim().toLowerCase();

    final result = await _postToAppsScript({
      'action': 'verifyOtp',
      'email': cleanEmail,
      'otp': cleanOtp,
      'purpose': cleanPurpose,
    });

    if (result['success'] == true) {
      return result;
    }

    final msg = (result['message'] ?? '').toString().trim();
    return {
      'success': false,
      'message': (msg.isNotEmpty && msg != 'Invalid POST action')
          ? msg
          : 'Invalid or expired OTP',
    };
  }

  // Get all registered users (non-sensitive profile cache only, passwords stripped)
  static Future<List<Map<String, dynamic>>> getRegisteredUsers() async {
    final users = SharedPrefUtil.getJsonList(_keyRegisteredUsers);
    bool stripped = false;
    for (final user in users) {
      if (user.containsKey('password')) {
        user.remove('password');
        stripped = true;
      }
    }
    if (stripped) {
      await SharedPrefUtil.setJsonList(_keyRegisteredUsers, users);
    }
    return users;
  }

  // Check if an email is already registered locally
  static Future<bool> isEmailRegistered(String email) async {
    final users = await getRegisteredUsers();
    final cleanEmail = email.trim().toLowerCase();
    return users.any((u) => (u['email'] as String? ?? '').trim().toLowerCase() == cleanEmail);
  }

  // Get user details by email
  static Future<Map<String, dynamic>?> getUserByEmail(String email) async {
    final users = await getRegisteredUsers();
    final cleanEmail = email.trim().toLowerCase();
    for (final user in users) {
      final userEmail = (user['email'] as String? ?? '').trim().toLowerCase();
      if (userEmail == cleanEmail) {
        return user;
      }
    }
    return null;
  }

  // Save Login Session locally in SharedPreferences after successful authentication
  static Future<void> saveUserSession({
    required String email,
    String? name,
    String? userId,
    String? token,
  }) async {
    final cleanEmail = email.trim();
    await SharedPrefUtil.setBool(_keyIsLoggedIn, true);
    await SharedPrefUtil.setString(_keyUserEmail, cleanEmail);
    if (name != null && name.isNotEmpty) {
      await SharedPrefUtil.setString(_keyUserName, name);
    }
    if (token != null && token.trim().isNotEmpty) {
      await setSessionToken(token.trim());
    }
    if (userId != null && userId.trim().isNotEmpty && !userId.contains('@')) {
      await SharedPrefUtil.setString(_keyUserId, userId.trim());
      // Synchronize OneSignal user identity strictly with actual UserID (never email)
      await OneSignalService.login(userId.trim());
    } else {
      // Attempt resolving UserID from user cache if not provided in parameter
      final existingId = await SharedPrefUtil.getStringAsync(_keyUserId);
      if (existingId.isNotEmpty && !existingId.contains('@')) {
        await OneSignalService.login(existingId);
      } else {
        final resolvedId = await getUserId();
        if (resolvedId != null && resolvedId.isNotEmpty && !resolvedId.contains('@')) {
          await OneSignalService.login(resolvedId);
        }
      }
    }
    // Restore profile image path for this account if previously saved
    final existingImagePath = await getProfileImagePath(cleanEmail);
    if (existingImagePath != null && existingImagePath.isNotEmpty) {
      await SharedPrefUtil.setString(_keyProfileImagePath, existingImagePath);
    } else {
      await SharedPrefUtil.remove(_keyProfileImagePath);
    }
    notifyProfileChanged();
  }

  // Get User ID from logged-in session (returns null if not logged in)
  static Future<String?> getUserId() async {
    final storedId = await SharedPrefUtil.getStringAsync(_keyUserId);
    if (storedId.isNotEmpty) {
      return storedId;
    }
    final email = await getUserEmail();
    if (email != null && email.isNotEmpty) {
      final cleanEmail = email.trim().toLowerCase();
      final users = await getRegisteredUsers();
      for (final u in users) {
        if ((u['email'] as String? ?? '').trim().toLowerCase() == cleanEmail &&
            u['id'] != null &&
            u['id'].toString().isNotEmpty) {
          final id = u['id'].toString();
          await SharedPrefUtil.setString(_keyUserId, id);
          return id;
        }
      }
    }
    return null;
  }

  // Get Login Status
  static Future<bool> isLoggedIn() async {
    return SharedPrefUtil.getBoolAsync(_keyIsLoggedIn);
  }

  // Get User Name
  static Future<String?> getUserName() async {
    return SharedPrefUtil.getStringAsync(_keyUserName);
  }

  // Get User Email
  static Future<String?> getUserEmail() async {
    return SharedPrefUtil.getStringAsync(_keyUserEmail);
  }

  // Get User Data Map
  static Future<Map<String, dynamic>?> getUser() async {
    final name = await getUserName();
    final email = await getUserEmail();
    final id = await getUserId();
    if (email == null && name == null && id == null) {
      return null;
    }
    return {
      'name': name ?? '',
      'email': email ?? '',
      'id': id ?? '',
    };
  }

  // Clear Session (Logout)
  static Future<void> logout({bool revokeRemote = true}) async {
    if (revokeRemote) {
      try {
        await syncPendingCompletions(timeout: const Duration(seconds: 5));
      } catch (e) {
        debugPrint('DEBUG: [Logout] Sync before logout failed: $e');
      }
      final token = await getSessionToken();
      if (token != null && token.isNotEmpty) {
        try {
          await _postToAppsScript({
            'action': 'logout',
            'token': token,
          }).timeout(const Duration(seconds: 2));
        } catch (_) {}
      }
    }
    await NotificationService.cancelAll();
    await OneSignalService.logout();
    await clearAllCachedReminders();
    await HistoryService.clearHistoryOnLogout();
    await SharedPrefUtil.remove(_keySessionToken);
    await SharedPrefUtil.remove(_keyIsLoggedIn);
    await SharedPrefUtil.remove(_keyUserName);
    await SharedPrefUtil.remove(_keyUserEmail);
    await SharedPrefUtil.remove(_keyUserId);
    await SharedPrefUtil.remove(_keyProfileImagePath);
    notifyProfileChanged();
  }

  // ===========================================================================
  // PROFILE & USER UPDATE METHODS
  // ===========================================================================

  /// Get profile image path for a user (or current logged-in user)
  static Future<String?> getProfileImagePath([String? email]) async {
    final cleanEmail = (email != null && email.trim().isNotEmpty)
        ? email.trim().toLowerCase()
        : (await getUserEmail())?.trim().toLowerCase();

    // Check specific user key first if email available
    if (cleanEmail != null && cleanEmail.isNotEmpty) {
      final userPath = await SharedPrefUtil.getStringAsync('$_keyProfileImagePrefix$cleanEmail');
      if (userPath.isNotEmpty) {
        return userPath;
      }
      // Check registered users cache
      final users = await getRegisteredUsers();
      for (final u in users) {
        if ((u['email'] as String? ?? '').trim().toLowerCase() == cleanEmail) {
          final p = u['profileImagePath'] as String?;
          if (p != null && p.isNotEmpty) {
            return p;
          }
        }
      }
    }

    // Fall back to active session key
    final path = await SharedPrefUtil.getStringAsync(_keyProfileImagePath);
    return path.isNotEmpty ? path : null;
  }

  /// Save profile image path locally (persisted for the session and user account)
  static Future<void> saveProfileImagePath(String path, {String? email}) async {
    await SharedPrefUtil.setString(_keyProfileImagePath, path);
    final cleanEmail = (email != null && email.trim().isNotEmpty)
        ? email.trim().toLowerCase()
        : (await getUserEmail())?.trim().toLowerCase();

    if (cleanEmail != null && cleanEmail.isNotEmpty) {
      await SharedPrefUtil.setString('$_keyProfileImagePrefix$cleanEmail', path);

      // Update registered users cache
      final users = await getRegisteredUsers();
      for (int i = 0; i < users.length; i++) {
        if ((users[i]['email'] as String? ?? '').trim().toLowerCase() == cleanEmail) {
          users[i]['profileImagePath'] = path;
          await SharedPrefUtil.setJsonList(_keyRegisteredUsers, users);
          break;
        }
      }
    }
    notifyProfileChanged();
  }

  /// Update user profile details (Name & optional Profile Image, keeping email unchanged)
  static Future<bool> updateUserProfile({
    required String name,
    String? email,
    String? profileImagePath,
  }) async {
    final cleanName = name.trim();
    // Retrieve the existing stored email to ensure it is NEVER overwritten
    final currentEmail = await getUserEmail() ?? '';
    final targetEmail = currentEmail.isNotEmpty
        ? currentEmail
        : ((email != null && email.trim().isNotEmpty) ? email.trim() : '');

    // Update active session in SharedPreferences
    await SharedPrefUtil.setString(_keyUserName, cleanName);
    // Keep email unchanged in session
    if (targetEmail.isNotEmpty) {
      await SharedPrefUtil.setString(_keyUserEmail, targetEmail);
    }

    if (profileImagePath != null && profileImagePath.isNotEmpty) {
      await saveProfileImagePath(profileImagePath, email: targetEmail);
    }

    // Update registered users cache without modifying the email
    final users = await getRegisteredUsers();
    bool userFound = false;
    for (int i = 0; i < users.length; i++) {
      final uEmail = (users[i]['email'] as String? ?? '').trim().toLowerCase();
      if (uEmail == targetEmail.toLowerCase()) {
        users[i]['name'] = cleanName;
        if (profileImagePath != null && profileImagePath.isNotEmpty) {
          users[i]['profileImagePath'] = profileImagePath;
        }
        userFound = true;
        break;
      }
    }
    if (!userFound && targetEmail.isNotEmpty) {
      users.add({
        'name': cleanName,
        'email': targetEmail,
        if (profileImagePath != null && profileImagePath.isNotEmpty)
          'profileImagePath': profileImagePath,
      });
    }
    await SharedPrefUtil.setJsonList(_keyRegisteredUsers, users);

    // Try posting to Apps Script in background (best effort)
    try {
      final userId = await getUserId();
      final token = await getSessionToken();
      _postToAppsScript({
        'action': 'updateProfile',
        'userId': userId,
        if (token != null && token.isNotEmpty) 'token': token,
        'name': cleanName,
        'email': targetEmail,
      });
    } catch (_) {}

    notifyProfileChanged();
    return true;
  }

  /// Change Password for currently logged-in user
  static Future<Map<String, dynamic>> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final email = await getUserEmail();
    final userId = await getUserId();
    if ((email == null || email.isEmpty) && (userId == null || userId.isEmpty)) {
      return {'success': false, 'message': 'No logged-in user found.'};
    }

    final cleanEmail = (email ?? '').trim().toLowerCase();
    final cleanUserId = (userId ?? '').trim();
    final cleanCurrent = currentPassword.trim();
    final cleanNew = newPassword.trim();

    if (cleanCurrent.isEmpty) {
      return {'success': false, 'message': 'Current password cannot be empty'};
    }
    if (cleanNew.isEmpty) {
      return {'success': false, 'message': 'New password cannot be empty'};
    }
    if (cleanNew.length < 6) {
      return {'success': false, 'message': 'New password must be at least 6 characters'};
    }
    if (cleanNew == cleanCurrent) {
      return {'success': false, 'message': 'New password must be different from current password'};
    }

    final token = await getSessionToken();

    // Send update request to backend API (Google Apps Script)
    final payload = {
      'action': 'changePassword',
      if (cleanUserId.isNotEmpty) 'userId': cleanUserId,
      if (cleanEmail.isNotEmpty) 'email': cleanEmail,
      if (token != null && token.isNotEmpty) 'token': token,
      'currentPassword': cleanCurrent,
      'newPassword': cleanNew,
    };

    final result = await _postToAppsScript(payload);

    if (result['success'] == true) {
      return {
        'success': true,
        'message': result['message'] as String? ?? 'Password updated successfully.',
      };
    }

    final serverMsg = (result['message'] as String? ?? '').trim();
    if (serverMsg.isNotEmpty) {
      return {
        'success': false,
        'message': serverMsg.endsWith('.') ? serverMsg : '$serverMsg.',
        if (result['unauthorized'] == true) 'unauthorized': true,
      };
    }

    return {
      'success': false,
      'message': 'Network error. Please check your internet connection.',
    };
  }

  /// Reset Password by email (Forgot Password flow)
  static Future<Map<String, dynamic>> resetPassword({
    required String email,
    required String newPassword,
    String? otp,
    String? resetToken,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final result = await _postToAppsScript({
      'action': 'resetPassword',
      'email': cleanEmail,
      'newPassword': newPassword,
      if (otp != null && otp.trim().isNotEmpty) 'otp': otp.trim(),
      if (resetToken != null && resetToken.trim().isNotEmpty)
        'resetToken': resetToken.trim(),
    });

    if (result['success'] == true) {
      return {
        'success': true,
        'message':
            result['message'] as String? ?? 'Password reset successfully.',
      };
    }

    final msg = (result['message'] ?? '').toString().trim();
    return {
      'success': false,
      'message': msg.isNotEmpty ? msg : 'Failed to reset password.',
    };
  }

  // ===========================================================================
  // SETTINGS & PREFERENCES
  // ===========================================================================
  static const String _keyNotificationsEnabled = 'pref_notifications_enabled';
  static const String _keyDarkModeEnabled = 'pref_dark_mode_enabled';
  static const String _keySoundEnabled = 'pref_sound_enabled';
  static const String _keyVibrationEnabled = 'pref_vibration_enabled';
  static const String _keyDefaultPriority = 'pref_default_priority';
  static const String _keyReminderTiming = 'pref_reminder_timing';
  static const String _keyAutoDeleteCompleted = 'pref_auto_delete_completed';
  static const String _keyMedicineTtsEnabled = 'pref_medicine_tts_enabled';

  static Future<bool> getNotificationsEnabled() async {
    return SharedPrefUtil.getBoolAsync(_keyNotificationsEnabled, defaultValue: true);
  }

  static Future<void> setNotificationsEnabled(bool value) async {
    await SharedPrefUtil.setBool(_keyNotificationsEnabled, value);
  }

  static Future<bool> getDarkModeEnabled() async {
    return SharedPrefUtil.getBoolAsync(_keyDarkModeEnabled, defaultValue: false);
  }

  static Future<void> setDarkModeEnabled(bool value) async {
    await SharedPrefUtil.setBool(_keyDarkModeEnabled, value);
  }

  static Future<bool> getSoundEnabled() async {
    return SharedPrefUtil.getBoolAsync(_keySoundEnabled, defaultValue: true);
  }

  static Future<void> setSoundEnabled(bool value) async {
    await SharedPrefUtil.setBool(_keySoundEnabled, value);
  }

  static Future<bool> getVibrationEnabled() async {
    return SharedPrefUtil.getBoolAsync(_keyVibrationEnabled, defaultValue: true);
  }

  static Future<void> setVibrationEnabled(bool value) async {
    await SharedPrefUtil.setBool(_keyVibrationEnabled, value);
  }

  static Future<String> getDefaultPriority() async {
    return SharedPrefUtil.getStringAsync(_keyDefaultPriority, defaultValue: 'Medium');
  }

  static Future<void> setDefaultPriority(String value) async {
    await SharedPrefUtil.setString(_keyDefaultPriority, value);
  }

  static Future<String> getReminderTiming() async {
    return SharedPrefUtil.getStringAsync(_keyReminderTiming, defaultValue: 'At time of event');
  }

  static Future<void> setReminderTiming(String value) async {
    await SharedPrefUtil.setString(_keyReminderTiming, value);
  }

  static Future<bool> getAutoDeleteCompleted() async {
    return SharedPrefUtil.getBoolAsync(_keyAutoDeleteCompleted, defaultValue: false);
  }

  static Future<void> setAutoDeleteCompleted(bool value) async {
    await SharedPrefUtil.setBool(_keyAutoDeleteCompleted, value);
  }

  static Future<bool> getMedicineTtsEnabled() async {
    return SharedPrefUtil.getBoolAsync(_keyMedicineTtsEnabled, defaultValue: true);
  }

  static Future<void> setMedicineTtsEnabled(bool value) async {
    await SharedPrefUtil.setBool(_keyMedicineTtsEnabled, value);
  }

  static const String _keyAlarmModeEnabled = 'pref_alarm_mode_enabled';
  static const String _keyCachedRemindersPrefix = 'cached_reminders_';

  static Future<bool> getAlarmModeEnabled() async {
    return SharedPrefUtil.getBoolAsync(_keyAlarmModeEnabled, defaultValue: true);
  }

  static Future<void> setAlarmModeEnabled(bool value) async {
    await SharedPrefUtil.setBool(_keyAlarmModeEnabled, value);
  }

  static Future<List<Map<String, dynamic>>> getCachedRemindersRaw(String userId) async {
    if (userId.isEmpty) return [];
    try {
      final jsonStr = await SharedPrefUtil.getStringAsync('$_keyCachedRemindersPrefix$userId');
      if (jsonStr.isEmpty) return [];
      final decoded = jsonDecode(jsonStr);
      if (decoded is List) {
        return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (e) {
      debugPrint('DEBUG: Error reading cached reminders: $e');
    }
    return [];
  }

  static Future<void> saveCachedRemindersRaw(String userId, List<Map<String, dynamic>> list) async {
    if (userId.isEmpty) return;
    try {
      await SharedPrefUtil.setString('$_keyCachedRemindersPrefix$userId', jsonEncode(list));
    } catch (e) {
      debugPrint('DEBUG: Error saving cached reminders: $e');
    }
  }

  static Future<void> clearAllCachedReminders() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((k) => k.startsWith(_keyCachedRemindersPrefix)).toList();
      for (final k in keys) {
        await prefs.remove(k);
      }
    } catch (e) {
      debugPrint('DEBUG: Error clearing cached reminders: $e');
    }
  }

  static bool isOneSignalVerificationShown() {
    return SharedPrefUtil.getBool(_keyOneSignalVerificationShown, defaultValue: false);
  }

  static Future<void> setOneSignalVerificationShown(bool value) async {
    await SharedPrefUtil.setBool(_keyOneSignalVerificationShown, value);
  }

  // ===========================================================================
  // PENDING COMPLETIONS (RELIABLE COMPLETION & SYNC QUEUE)
  // ===========================================================================

  static const String _keyPendingCompletions = 'pending_completed_reminders';

  /// Returns list of pending completions [{ 'reminderId': '...', 'completedAt': '...' }]
  static Future<List<Map<String, dynamic>>> getPendingCompletions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final str = prefs.getString(_keyPendingCompletions);
      if (str != null && str.isNotEmpty) {
        final decoded = jsonDecode(str);
        if (decoded is List) {
          return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      }
    } catch (e) {
      debugPrint('DEBUG: Error getting pending completions: $e');
    }
    return [];
  }

  /// Adds a pending completion record for [reminderId]
  /// Stores self-contained record: {reminderId, userId, completedAt, payload}
  static Future<void> addPendingCompletion(
    String reminderId, {
    Map<String, dynamic>? payload,
    String? userId,
  }) async {
    if (reminderId.isEmpty) return;
    try {
      final uid = (userId != null && userId.isNotEmpty)
          ? userId
          : (await getUserId() ?? '');

      Map<String, dynamic> fullPayload;
      if (payload != null && payload.isNotEmpty) {
        fullPayload = Map<String, dynamic>.from(payload);
      } else {
        final cached = uid.isNotEmpty ? await getCachedRemindersRaw(uid) : <Map<String, dynamic>>[];
        final match = cached.firstWhere(
          (m) => (m['id'] ?? m['reminderId'] ?? '').toString() == reminderId,
          orElse: () => <String, dynamic>{},
        );
        if (match.isNotEmpty) {
          fullPayload = Map<String, dynamic>.from(match);
        } else {
          fullPayload = {
            'id': reminderId,
            'userId': uid,
            'completed': true,
            'status': 'Completed',
          };
        }
      }
      fullPayload['completed'] = true;
      fullPayload['status'] = 'Completed';
      if (uid.isNotEmpty) {
        fullPayload['userId'] = uid;
      }

      final list = await getPendingCompletions();
      final existingIndex = list.indexWhere((item) => item['reminderId'] == reminderId);
      final record = {
        'reminderId': reminderId,
        'userId': uid,
        'completedAt': DateTime.now().toIso8601String(),
        'payload': fullPayload,
      };

      if (existingIndex != -1) {
        list[existingIndex] = record;
      } else {
        list.add(record);
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyPendingCompletions, jsonEncode(list));
    } catch (e) {
      debugPrint('DEBUG: Error adding pending completion: $e');
    }
  }

  /// Removes a pending completion record for [reminderId]
  static Future<void> removePendingCompletion(String reminderId) async {
    if (reminderId.isEmpty) return;
    try {
      final list = await getPendingCompletions();
      list.removeWhere((item) => item['reminderId'] == reminderId);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyPendingCompletions, jsonEncode(list));
    } catch (e) {
      debugPrint('DEBUG: Error removing pending completion: $e');
    }
  }

  /// Clears all pending completions
  static Future<void> clearPendingCompletions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyPendingCompletions);
    } catch (e) {
      debugPrint('DEBUG: Error clearing pending completions: $e');
    }
  }

  /// Checks if [reminderId] has a pending completion that hasn't synced yet
  static Future<bool> isPendingCompletion(String reminderId) async {
    if (reminderId.isEmpty) return false;
    try {
      final list = await getPendingCompletions();
      return list.any((item) => item['reminderId'] == reminderId);
    } catch (_) {
      return false;
    }
  }

  /// Returns the set of reminder IDs currently in the pending completions queue.
  static Future<Set<String>> getPendingCompletionIds() async {
    try {
      final list = await getPendingCompletions();
      return list
          .map((item) => item['reminderId']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet();
    } catch (_) {
      return <String>{};
    }
  }

  /// Syncs all pending completions to the backend (idempotent, sends stored full payload)
  static Future<void> syncPendingCompletions({Duration timeout = const Duration(seconds: 8)}) async {
    final pending = await getPendingCompletions();
    if (pending.isEmpty) {
      if (kDebugMode) {
        debugPrint('[AlarmFlow] pending sync queue status: 0 items');
      }
      return;
    }

    final currentUid = await getUserId() ?? '';
    if (currentUid.isEmpty) {
      if (kDebugMode) {
        debugPrint('[AlarmFlow] pending sync skipped: no active userId');
      }
      return;
    }

    if (kDebugMode) {
      debugPrint('[AlarmFlow] pending sync queue status: ${pending.length} pending items for user $currentUid');
    }

    for (final item in List<Map<String, dynamic>>.from(pending)) {
      final reminderId = item['reminderId']?.toString() ?? '';
      if (reminderId.isEmpty) continue;

      final recordUid = item['userId']?.toString();
      // Skip records whose userId differs from logged-in user
      if (recordUid != null && recordUid.isNotEmpty && recordUid != currentUid) {
        if (kDebugMode) {
          debugPrint('[AlarmFlow] pending sync skipped reminder $reminderId: record userId ($recordUid) != current user ($currentUid)');
        }
        continue;
      }

      Map<String, dynamic> payload;
      if (item['payload'] is Map) {
        payload = Map<String, dynamic>.from(item['payload'] as Map);
      } else {
        // Legacy records without stored payload: look up local cache
        final cached = await getCachedRemindersRaw(currentUid);
        final match = cached.firstWhere(
          (m) => (m['id'] ?? m['reminderId'] ?? '').toString() == reminderId,
          orElse: () => <String, dynamic>{},
        );
        if (match.isNotEmpty) {
          payload = Map<String, dynamic>.from(match);
        } else {
          payload = {
            'id': reminderId,
            'userId': currentUid,
            'completed': true,
            'status': 'Completed',
          };
        }
      }

      payload['completed'] = true;
      payload['status'] = 'Completed';
      payload['userId'] = currentUid;

      try {
        final res = await updateReminderApi(reminder: payload).timeout(timeout);

        if (res['success'] == true) {
          await removePendingCompletion(reminderId);
          if (kDebugMode) {
            debugPrint('[AlarmFlow] pending sync result: reminder $reminderId synced successfully');
          }
        } else {
          if (kDebugMode) {
            debugPrint('[AlarmFlow] pending sync result: reminder $reminderId sync returned failure: ${res['message']}');
          }
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[AlarmFlow] pending sync result: reminder $reminderId sync failed: $e');
        }
      }
    }
  }
}
