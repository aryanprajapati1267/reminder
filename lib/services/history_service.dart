import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../models/history_item.dart';
import '../models/reminder.dart';
import '../utils/shared_pref_util.dart';
import 'pref_service.dart';

class HistoryService extends ChangeNotifier {
  static const String _keyHistoryLog = 'pref_reminder_history_log';
  static const int _maxEntries = 500;

  static HistoryService? _instance;
  static HistoryService get instance => _instance ??= HistoryService();

  List<HistoryItem> _items = [];
  bool _isLoaded = false;
  String? _currentUserId;

  HistoryService() {
    _instance = this;
    loadHistory();
  }

  List<HistoryItem> get items => List.unmodifiable(_items);
  String? get currentUserId => _currentUserId;

  String _getUserKey(String? uid) {
    if (uid != null && uid.trim().isNotEmpty) {
      return '${_keyHistoryLog}_${uid.trim()}';
    }
    return _keyHistoryLog;
  }

  /// Load cached history from SharedPreferences for a specific user ID
  Future<void> loadHistory({String? userId}) async {
    final uid = userId ?? await PrefService.getUserId();
    _currentUserId = uid;

    final userKey = _getUserKey(uid);
    try {
      String raw = SharedPrefUtil.getString(userKey, defaultValue: '');
      if (raw.isEmpty && uid != null && uid.isNotEmpty) {
        // Fallback to legacy single-user log if user-scoped key is empty
        final legacyRaw = SharedPrefUtil.getString(_keyHistoryLog, defaultValue: '[]');
        final legacyDecoded = jsonDecode(legacyRaw);
        if (legacyDecoded is List) {
          final migrated = legacyDecoded
              .map((e) => HistoryItem.fromMap(Map<String, dynamic>.from(e as Map)))
              .where((item) => item.userId.isEmpty || item.userId == uid)
              .toList();
          if (migrated.isNotEmpty) {
            _items = migrated;
            _sortItems();
            _isLoaded = true;
            await _saveHistory();
            notifyListeners();
            return;
          }
        }
      }

      if (raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          _items = decoded
              .map((e) => HistoryItem.fromMap(Map<String, dynamic>.from(e as Map)))
              .where((item) => uid == null || uid.isEmpty || item.userId.isEmpty || item.userId == uid)
              .toList();
          _sortItems();
        }
      } else {
        _items = [];
      }
    } catch (e) {
      debugPrint('DEBUG: [HistoryService] Error loading history: $e');
      _items = [];
    }
    _isLoaded = true;
    notifyListeners();
  }

  /// Sorts items newest first: by completedAt if completed, or scheduledAt
  void _sortItems() {
    _items.sort((a, b) {
      final timeA = _parseDateTime(a.completedAt ?? a.scheduledAt);
      final timeB = _parseDateTime(b.completedAt ?? b.scheduledAt);
      return timeB.compareTo(timeA);
    });
  }

  DateTime _parseDateTime(String val) {
    if (val.isEmpty) return DateTime.fromMillisecondsSinceEpoch(0);
    try {
      return DateTime.parse(val);
    } catch (_) {
      return DateTime.fromMillisecondsSinceEpoch(0);
    }
  }

  /// Saves the current list to SharedPreferences, capped at 500 entries
  Future<void> _saveHistory() async {
    _sortItems();
    if (_items.length > _maxEntries) {
      _items = _items.sublist(0, _maxEntries);
    }
    try {
      final userKey = _getUserKey(_currentUserId);
      final raw = jsonEncode(_items.map((e) => e.toMap()).toList());
      await SharedPrefUtil.setString(userKey, raw);
    } catch (e) {
      debugPrint('DEBUG: [HistoryService] Error saving history: $e');
    }
    notifyListeners();
  }

  /// Record a COMPLETED entry.
  /// If the item already exists in history (e.g. was marked as missed), it updates to completed.
  Future<void> recordCompleted({
    required String reminderId,
    String? userId,
    required String title,
    String description = '',
    String category = 'Personal',
    String priority = 'Medium',
    String repeat = 'None',
    required String scheduledAt,
    DateTime? completedAt,
  }) async {
    final uid = userId ?? _currentUserId ?? await PrefService.getUserId() ?? '';
    if (!_isLoaded || _currentUserId != uid) {
      await loadHistory(userId: uid);
    }

    final compTime = (completedAt ?? DateTime.now()).toIso8601String();
    final isOneTime = repeat.isEmpty || repeat.toLowerCase() == 'none';
    final index = _items.indexWhere((item) =>
        item.reminderId == reminderId &&
        (isOneTime || item.scheduledAt == scheduledAt));

    if (index != -1) {
      // Update existing entry
      _items[index] = _items[index].copyWith(
        userId: uid.isNotEmpty ? uid : _items[index].userId,
        title: title.isNotEmpty ? title : _items[index].title,
        description: description.isNotEmpty ? description : _items[index].description,
        category: category,
        priority: priority,
        repeat: repeat,
        completedAt: compTime,
        status: 'completed',
      );
    } else {
      // Add new completed entry
      _items.insert(
        0,
        HistoryItem(
          reminderId: reminderId,
          userId: uid,
          title: title,
          description: description,
          category: category,
          priority: priority,
          repeat: repeat,
          scheduledAt: scheduledAt,
          completedAt: compTime,
          status: 'completed',
        ),
      );
    }

    await _saveHistory();
  }

  /// Synchronize database reminders for a given user ID:
  /// - Automatically records all completed past reminders from the database
  /// - Automatically records missed past one-time reminders overdue by > 1 hour
  Future<void> syncDatabaseReminders({
    required String userId,
    required List<dynamic> reminderList,
  }) async {
    final cleanUid = userId.trim();
    if (cleanUid.isEmpty) return;

    if (!_isLoaded || _currentUserId != cleanUid) {
      await loadHistory(userId: cleanUid);
    }

    final now = DateTime.now();
    bool hasChanges = false;

    for (final raw in reminderList) {
      try {
        final id = (raw.id ?? raw.ReminderID ?? raw.reminderId ?? '').toString();
        if (id.isEmpty) continue;

        // User ID check
        final rawUser = (raw.userId ?? raw.UserID ?? raw.userid ?? '').toString().trim();
        if (rawUser.isNotEmpty && rawUser != cleanUid) {
          continue;
        }

        final repeat = (raw.repeat ?? 'None').toString();
        final bool isOneTime = repeat.isEmpty || repeat.toLowerCase() == 'none';

        // Check if reminder is completed
        dynamic statusVal;
        dynamic completedVal;
        if (raw is Reminder) {
          completedVal = raw.completed;
          statusVal = raw.completed ? 'completed' : 'pending';
        } else if (raw is Map) {
          statusVal = raw['status'] ?? raw['Status'];
          completedVal = raw['completed'] ?? raw['isCompleted'];
        } else {
          try {
            statusVal = raw.status ?? raw.Status;
          } catch (_) {}
          try {
            completedVal = raw.completed ?? raw.isCompleted;
          } catch (_) {}
        }
        final bool isCompleted = _isReminderCompleted(completedVal, statusVal);

        // Determine scheduled DateTime
        DateTime? dueTime;
        if (raw.date is DateTime && raw.time != null) {
          final d = raw.date as DateTime;
          final t = raw.time;
          final hour = (t.hour as int?) ?? 0;
          final minute = (t.minute as int?) ?? 0;
          dueTime = DateTime(d.year, d.month, d.day, hour, minute);
        } else {
          final dateStr = (raw.date ?? raw.Date ?? '').toString();
          final timeStr = (raw.time ?? raw.Time ?? '').toString();
          dueTime = _tryParseReminderDateTime(dateStr, timeStr);
        }

        final scheduledIso = dueTime?.toIso8601String() ?? now.toIso8601String();
        final updatedAtStr = (raw.updatedAt ?? raw.UpdatedAt ?? '').toString();
        final completedIso = updatedAtStr.isNotEmpty ? updatedAtStr : scheduledIso;

        final existingIndex = _items.indexWhere((e) => e.reminderId == id);

        if (isCompleted) {
          // Completed reminder from database
          if (existingIndex != -1) {
            final existing = _items[existingIndex];
            if (existing.status != 'completed') {
              _items[existingIndex] = existing.copyWith(
                status: 'completed',
                completedAt: completedIso,
              );
              hasChanges = true;
            }
          } else {
            // New completed past reminder found in database: add to history
            _items.add(
              HistoryItem(
                reminderId: id,
                userId: cleanUid,
                title: (raw.title ?? raw.fullTitle ?? raw.Title ?? 'Reminder').toString(),
                description: (raw.description ?? raw.Description ?? '').toString(),
                category: (raw.category ?? raw.Category ?? 'Personal').toString(),
                priority: (raw.priority ?? raw.Priority ?? 'Medium').toString(),
                repeat: repeat,
                scheduledAt: scheduledIso,
                completedAt: completedIso,
                status: 'completed',
              ),
            );
            hasChanges = true;
          }
        } else if (isOneTime && dueTime != null) {
          // Check if one-time reminder is past due by > 1 hour
          final isOverdueByAnHour = now.difference(dueTime) > const Duration(hours: 1);
          if (isOverdueByAnHour) {
            if (existingIndex == -1) {
              // Add as missed past reminder
              _items.add(
                HistoryItem(
                  reminderId: id,
                  userId: cleanUid,
                  title: (raw.title ?? raw.fullTitle ?? raw.Title ?? 'Reminder').toString(),
                  description: (raw.description ?? raw.Description ?? '').toString(),
                  category: (raw.category ?? raw.Category ?? 'Personal').toString(),
                  priority: (raw.priority ?? raw.Priority ?? 'Medium').toString(),
                  repeat: repeat,
                  scheduledAt: scheduledIso,
                  completedAt: null,
                  status: 'missed',
                ),
              );
              hasChanges = true;
            }
          }
        }
      } catch (e) {
        debugPrint('DEBUG: [HistoryService] Error syncing database reminder: $e');
      }
    }

    if (hasChanges) {
      await _saveHistory();
    }
  }

  /// Convenience wrapper to maintain backward compatibility
  Future<void> computeMissedReminders(List<dynamic> reminderList) async {
    final uid = _currentUserId ?? await PrefService.getUserId() ?? '';
    await syncDatabaseReminders(userId: uid, reminderList: reminderList);
  }

  static bool _isReminderCompleted(dynamic completedVal, dynamic statusVal) {
    if (completedVal is bool) return completedVal;
    if (completedVal is num) return completedVal == 1;
    if (completedVal != null) {
      final s = completedVal.toString().toLowerCase().trim();
      if (s == 'true' || s == '1' || s == 'completed') return true;
      if (s == 'false' || s == '0' || s == 'pending') return false;
    }
    if (statusVal != null) {
      final s = statusVal.toString().toLowerCase().trim();
      return s == 'completed' || s == 'done';
    }
    return false;
  }

  DateTime? _tryParseReminderDateTime(String dateStr, String timeStr) {
    try {
      DateTime? parsedDate;
      if (dateStr.isNotEmpty) {
        parsedDate = DateTime.tryParse(dateStr);
      }
      parsedDate ??= DateTime.now();

      int hour = 0;
      int minute = 0;
      if (timeStr.isNotEmpty) {
        final match = RegExp(r'(\d{1,2}):(\d{2})(?:\s*(AM|PM))?', caseSensitive: false).firstMatch(timeStr);
        if (match != null) {
          hour = int.parse(match.group(1)!);
          minute = int.parse(match.group(2)!);
          final period = match.group(3)?.toUpperCase();
          if (period == 'PM' && hour < 12) hour += 12;
          if (period == 'AM' && hour == 12) hour = 0;
        }
      }
      return DateTime(parsedDate.year, parsedDate.month, parsedDate.day, hour, minute);
    } catch (_) {
      return null;
    }
  }

  /// Delete a single entry from history
  Future<void> deleteItem(String reminderId) async {
    _items.removeWhere((item) => item.reminderId == reminderId);
    await _saveHistory();
  }

  /// Clear all history for current user
  Future<void> clearAll() async {
    _items.clear();
    await _saveHistory();
  }

  /// Static method to clear history upon user logout
  static Future<void> clearHistoryOnLogout() async {
    if (_instance != null) {
      final uid = _instance!._currentUserId;
      if (uid != null && uid.isNotEmpty) {
        await SharedPrefUtil.remove('pref_reminder_history_log_$uid');
      }
      _instance!._items.clear();
      _instance!._currentUserId = null;
      _instance!.notifyListeners();
    }
    await SharedPrefUtil.remove(_keyHistoryLog);
  }
}
