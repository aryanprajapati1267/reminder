/// Utility class for formatting, parsing, and validating reminder repeat patterns,
/// including standard options ('None', 'Daily', 'Weekly', 'Monthly') and
/// multi-day Custom Repeats (e.g. 'Custom: Mon, Wed, Fri').
class RepeatUtil {
  /// Ordered weekday integer constants matching Dart's DateTime (1 = Monday .. 7 = Sunday)
  static const List<int> allWeekdays = [
    DateTime.monday,
    DateTime.tuesday,
    DateTime.wednesday,
    DateTime.thursday,
    DateTime.friday,
    DateTime.saturday,
    DateTime.sunday,
  ];

  /// Short weekday labels (Mon .. Sun)
  static const Map<int, String> shortWeekdayNames = {
    DateTime.monday: 'Mon',
    DateTime.tuesday: 'Tue',
    DateTime.wednesday: 'Wed',
    DateTime.thursday: 'Thu',
    DateTime.friday: 'Fri',
    DateTime.saturday: 'Sat',
    DateTime.sunday: 'Sun',
  };

  /// Full weekday names
  static const Map<int, String> fullWeekdayNames = {
    DateTime.monday: 'Monday',
    DateTime.tuesday: 'Tuesday',
    DateTime.wednesday: 'Wednesday',
    DateTime.thursday: 'Thursday',
    DateTime.friday: 'Friday',
    DateTime.saturday: 'Saturday',
    DateTime.sunday: 'Sunday',
  };

  /// Standard example days: Monday, Wednesday, Friday (not hardcoded default for every user)
  static const List<int> exampleDays = [
    DateTime.monday,
    DateTime.wednesday,
    DateTime.friday,
  ];

  /// Returns true if the repeat string denotes a custom weekday repeat
  static bool isCustomRepeat(String? repeat) {
    if (repeat == null || repeat.trim().isEmpty) return false;
    final trimmed = repeat.trim();
    final lower = trimmed.toLowerCase();
    if (lower == 'none' || lower == 'daily' || lower == 'weekly' || lower == 'monthly') {
      return false;
    }
    if (lower.startsWith('custom')) return true;

    // Check if it contains known weekday names
    for (final name in shortWeekdayNames.values) {
      if (lower.contains(name.toLowerCase())) return true;
    }
    return false;
  }

  /// Formats selected weekday integers into a standardized string for Google Sheets:
  /// e.g. [1, 3, 5] -> 'Custom: Mon, Wed, Fri'
  static String formatCustomRepeat(Iterable<int> days) {
    final sorted = days.toSet().toList()..sort();
    if (sorted.isEmpty) return 'None';

    final labels = sorted
        .where(shortWeekdayNames.containsKey)
        .map((d) => shortWeekdayNames[d]!)
        .toList();

    return 'Custom: ${labels.join(', ')}';
  }

  /// Parses any custom repeat string (e.g. 'Custom: Mon, Wed, Fri', 'Custom: Monday, Friday',
  /// 'Mon, Wed, Fri', 'Custom (Mon, Wed, Fri)') into a sorted list of unique weekday integers (1..7).
  static List<int> parseCustomRepeatDays(String? repeat) {
    if (repeat == null || repeat.trim().isEmpty) return [];
    final trimmed = repeat.trim();
    final lower = trimmed.toLowerCase();

    if (lower == 'none' || lower == 'daily' || lower == 'weekly' || lower == 'monthly') {
      return [];
    }

    final Set<int> result = {};

    // Remove 'custom', punctuation, parentheses
    final cleaned = lower
        .replaceAll('custom:', '')
        .replaceAll('custom', '')
        .replaceAll('(', '')
        .replaceAll(')', '');

    // Split on commas, spaces, dashes
    final tokens = cleaned
        .split(RegExp(r'[,;\s/]+'))
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty);

    for (final token in tokens) {
      for (final entry in shortWeekdayNames.entries) {
        final shortName = entry.value.toLowerCase();
        final fullName = (fullWeekdayNames[entry.key] ?? '').toLowerCase();
        if (token == shortName || token == fullName || (token.length >= 3 && shortName.startsWith(token))) {
          result.add(entry.key);
          break;
        }
      }
    }

    final sorted = result.toList()..sort();
    return sorted;
  }

  /// Returns user-friendly presentation text for display in list tiles and cards
  static String displayRepeat(String? repeat) {
    if (repeat == null || repeat.trim().isEmpty || repeat.trim() == 'None') {
      return 'None';
    }
    return repeat.trim();
  }
}
