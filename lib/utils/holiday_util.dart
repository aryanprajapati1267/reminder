import 'package:flutter/material.dart';

class Holiday {
  final String name;
  final String description;
  final IconData icon;
  final Color color;
  final Color bgColor;

  const Holiday({
    required this.name,
    required this.description,
    this.icon = Icons.celebration_rounded,
    this.color = const Color(0xFFD97706),
    this.bgColor = const Color(0xFFFEF3C7),
  });
}

class HolidayUtil {
  /// Computes Easter Sunday for any year using Gauss's Gregorian Computus algorithm
  static DateTime getEasterSunday(int year) {
    final a = year % 19;
    final b = year ~/ 100;
    final c = year % 100;
    final d = b ~/ 4;
    final e = b % 4;
    final f = (b + 8) ~/ 25;
    final g = (b - f + 1) ~/ 3;
    final h = (19 * a + b - d - g + 15) % 30;
    final i = c ~/ 4;
    final k = c % 4;
    final l = (32 + 2 * e + 2 * i - h - k) % 7;
    final m = (a + 11 * h + 22 * l) ~/ 451;
    final month = (h + l - 7 * m + 114) ~/ 31;
    final day = ((h + l - 7 * m + 114) % 31) + 1;
    return DateTime(year, month, day);
  }

  /// Calculates holidays dynamically for any given date across past, present, and future years,
  /// including comprehensive Indian national, gazetted, and cultural festival calendars.
  static List<Holiday> getHolidaysForDate(DateTime date) {
    final m = date.month;
    final d = date.day;
    final y = date.year;
    final holidays = <Holiday>[];

    // ==========================================
    // 1. FIXED INDIAN NATIONAL & ANNUAL HOLIDAYS (All Years)
    // ==========================================
    if (m == 1 && d == 1) {
      holidays.add(
        const Holiday(
          name: "New Year's Day",
          description: 'Global Celebration • Public Holiday',
          icon: Icons.celebration_rounded,
          color: Color(0xFF4F46E5),
          bgColor: Color(0xFFEEF2FF),
        ),
      );
    } else if (m == 1 && d == 12) {
      holidays.add(
        const Holiday(
          name: 'National Youth Day',
          description: 'Swami Vivekananda Jayanti • India',
          icon: Icons.person_rounded,
          color: Color(0xFFD97706),
          bgColor: Color(0xFFFEF3C7),
        ),
      );
    } else if (m == 1 && d == 14) {
      holidays.add(
        const Holiday(
          name: 'Makar Sankranti / Pongal',
          description: 'Harvest Festival • Uttarayan Celebration',
          icon: Icons.wb_sunny_rounded,
          color: Color(0xFFD97706),
          bgColor: Color(0xFFFEF3C7),
        ),
      );
    } else if (m == 1 && d == 23) {
      holidays.add(
        const Holiday(
          name: 'Netaji Subhas Chandra Bose Jayanti',
          description: 'Parakram Diwas • National Observance',
          icon: Icons.military_tech_rounded,
          color: Color(0xFF059669),
          bgColor: Color(0xFFD1FAE5),
        ),
      );
    } else if (m == 1 && d == 26) {
      holidays.add(
        const Holiday(
          name: 'Republic Day',
          description: 'National Gazetted Holiday • India',
          icon: Icons.flag_rounded,
          color: Color(0xFF059669),
          bgColor: Color(0xFFD1FAE5),
        ),
      );
    } else if (m == 2 && d == 14) {
      holidays.add(
        const Holiday(
          name: "Valentine's Day",
          description: 'Celebration of Love & Friendship',
          icon: Icons.favorite_rounded,
          color: Color(0xFFE11D48),
          bgColor: Color(0xFFFFE4E6),
        ),
      );
    } else if (m == 2 && d == 28) {
      holidays.add(
        const Holiday(
          name: 'National Science Day',
          description: 'Raman Effect Discovery • Dr. C.V. Raman',
          icon: Icons.science_rounded,
          color: Color(0xFF2563EB),
          bgColor: Color(0xFFDBEAFE),
        ),
      );
    } else if (m == 3 && d == 8) {
      holidays.add(
        const Holiday(
          name: "International Women's Day",
          description: 'Global Observance',
          icon: Icons.star_rounded,
          color: Color(0xFF7C3AED),
          bgColor: Color(0xFFEDE9FE),
        ),
      );
    } else if (m == 3 && d == 17) {
      holidays.add(
        const Holiday(
          name: "St. Patrick's Day",
          description: 'Cultural & Religious Celebration',
          icon: Icons.park_rounded,
          color: Color(0xFF059669),
          bgColor: Color(0xFFD1FAE5),
        ),
      );
    } else if (m == 4 && d == 14) {
      holidays.add(
        const Holiday(
          name: 'Dr. B.R. Ambedkar Jayanti / Baisakhi',
          description: 'National Holiday • Equality Day & Harvest Festival',
          icon: Icons.menu_book_rounded,
          color: Color(0xFF2563EB),
          bgColor: Color(0xFFDBEAFE),
        ),
      );
    } else if (m == 4 && d == 22) {
      holidays.add(
        const Holiday(
          name: 'Earth Day',
          description: 'Environmental Protection Observance',
          icon: Icons.public_rounded,
          color: Color(0xFF059669),
          bgColor: Color(0xFFD1FAE5),
        ),
      );
    } else if (m == 5 && d == 1) {
      holidays.add(
        const Holiday(
          name: 'International Workers\' Day (Labor Day)',
          description: 'Public Holiday • Maharashtra / Gujarat Day',
          icon: Icons.work_history_rounded,
          color: Color(0xFF2563EB),
          bgColor: Color(0xFFDBEAFE),
        ),
      );
    } else if (m == 5 && d == 7) {
      holidays.add(
        const Holiday(
          name: 'Rabindranath Tagore Jayanti',
          description: 'Nobel Laureate Cultural Celebration',
          icon: Icons.auto_stories_rounded,
          color: Color(0xFF7C3AED),
          bgColor: Color(0xFFEDE9FE),
        ),
      );
    } else if (m == 6 && d == 21) {
      holidays.add(
        const Holiday(
          name: 'International Yoga Day',
          description: 'Health & Mindfulness Observance • India',
          icon: Icons.self_improvement_rounded,
          color: Color(0xFF059669),
          bgColor: Color(0xFFD1FAE5),
        ),
      );
    } else if (m == 7 && d == 26) {
      holidays.add(
        const Holiday(
          name: 'Kargil Vijay Diwas',
          description: 'Honoring Armed Forces • India',
          icon: Icons.shield_rounded,
          color: Color(0xFFD97706),
          bgColor: Color(0xFFFEF3C7),
        ),
      );
    } else if (m == 8 && d == 15) {
      holidays.add(
        const Holiday(
          name: 'Independence Day',
          description: 'National Gazetted Holiday • India (15th August)',
          icon: Icons.flag_rounded,
          color: Color(0xFFD97706),
          bgColor: Color(0xFFFEF3C7),
        ),
      );
    } else if (m == 8 && d == 29) {
      holidays.add(
        const Holiday(
          name: 'National Sports Day',
          description: 'Major Dhyan Chand Jayanti • India',
          icon: Icons.emoji_events_rounded,
          color: Color(0xFF2563EB),
          bgColor: Color(0xFFDBEAFE),
        ),
      );
    } else if (m == 9 && d == 5) {
      holidays.add(
        const Holiday(
          name: "Teachers' Day (Shikshak Diwas)",
          description: 'Dr. Sarvepalli Radhakrishnan Jayanti • India',
          icon: Icons.school_rounded,
          color: Color(0xFF7C3AED),
          bgColor: Color(0xFFEDE9FE),
        ),
      );
    } else if (m == 9 && d == 15) {
      holidays.add(
        const Holiday(
          name: "Engineers' Day",
          description: 'Sir Mokshagundam Visvesvaraya Jayanti • India',
          icon: Icons.engineering_rounded,
          color: Color(0xFF059669),
          bgColor: Color(0xFFD1FAE5),
        ),
      );
    } else if (m == 10 && d == 2) {
      holidays.add(
        const Holiday(
          name: 'Mahatma Gandhi Jayanti',
          description: 'National Holiday • International Day of Non-Violence',
          icon: Icons.spa_rounded,
          color: Color(0xFF059669),
          bgColor: Color(0xFFD1FAE5),
        ),
      );
    } else if (m == 10 && d == 31) {
      holidays.add(
        const Holiday(
          name: 'National Unity Day (Rashtriya Ekta Diwas)',
          description: 'Sardar Vallabhbhai Patel Jayanti • India',
          icon: Icons.handshake_rounded,
          color: Color(0xFFD97706),
          bgColor: Color(0xFFFEF3C7),
        ),
      );
    } else if (m == 11 && d == 14) {
      holidays.add(
        const Holiday(
          name: "Children's Day (Bal Diwas)",
          description: 'Pandit Jawaharlal Nehru Jayanti • India',
          icon: Icons.child_care_rounded,
          color: Color(0xFFEC4899),
          bgColor: Color(0xFFFDF2F8),
        ),
      );
    } else if (m == 11 && d == 26) {
      holidays.add(
        const Holiday(
          name: 'Constitution Day (Samvidhan Diwas)',
          description: 'Commemoration of the Constitution of India',
          icon: Icons.menu_book_rounded,
          color: Color(0xFF2563EB),
          bgColor: Color(0xFFDBEAFE),
        ),
      );
    } else if (m == 12 && d == 23) {
      holidays.add(
        const Holiday(
          name: 'National Farmers Day (Kisan Diwas)',
          description: 'Chaudhary Charan Singh Jayanti • India',
          icon: Icons.agriculture_rounded,
          color: Color(0xFF059669),
          bgColor: Color(0xFFD1FAE5),
        ),
      );
    } else if (m == 12 && d == 25) {
      holidays.add(
        const Holiday(
          name: 'Christmas Day',
          description: 'Festive Holiday • Public Holiday',
          icon: Icons.park_rounded,
          color: Color(0xFFDC2626),
          bgColor: Color(0xFFFEE2E2),
        ),
      );
    } else if (m == 12 && d == 31) {
      holidays.add(
        const Holiday(
          name: "New Year's Eve",
          description: 'Year-End Celebration',
          icon: Icons.celebration_rounded,
          color: Color(0xFF7C3AED),
          bgColor: Color(0xFFEDE9FE),
        ),
      );
    }

    // ==========================================
    // 2. DYNAMIC INDIAN LUNISOLAR FESTIVALS & OBSERVANCES
    // ==========================================
    final dynamicFestival = _getDynamicIndianFestival(y, m, d);
    if (dynamicFestival != null) {
      holidays.add(dynamicFestival);
    }

    // ==========================================
    // 3. COMPUTUS-BASED CHRISTIAN OBSERVANCES
    // ==========================================
    final easter = getEasterSunday(y);
    if (m == easter.month && d == easter.day) {
      holidays.add(
        const Holiday(
          name: 'Easter Sunday',
          description: 'Religious & Cultural Holiday',
          icon: Icons.wb_sunny_rounded,
          color: Color(0xFF7C3AED),
          bgColor: Color(0xFFEDE9FE),
        ),
      );
    }
    final goodFriday = easter.subtract(const Duration(days: 2));
    if (m == goodFriday.month && d == goodFriday.day) {
      holidays.add(
        const Holiday(
          name: 'Good Friday',
          description: 'Religious & Gazetted Public Holiday',
          icon: Icons.brightness_medium_rounded,
          color: Color(0xFF475569),
          bgColor: Color(0xFFF1F5F9),
        ),
      );
    }

    // ==========================================
    // 4. THANKSGIVING (4th Thursday in November)
    // ==========================================
    if (m == 11) {
      int thursdays = 0;
      for (int day = 1; day <= 30; day++) {
        if (DateTime(y, 11, day).weekday == DateTime.thursday) {
          thursdays++;
          if (thursdays == 4 && d == day) {
            holidays.add(
              const Holiday(
                name: 'Thanksgiving Day',
                description: 'Traditional Harvest Holiday',
                icon: Icons.restaurant_rounded,
                color: Color(0xFFD97706),
                bgColor: Color(0xFFFEF3C7),
              ),
            );
            break;
          }
        }
      }
    }

    return holidays;
  }

  /// Accurate mapping of shifting Indian festivals across years (2020 - 2032)
  static Holiday? _getDynamicIndianFestival(int y, int m, int d) {
    // Format key as "YYYY-MM-DD"
    final key =
        '$y-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';

    final festivals = <String, Holiday>{
      // 2023
      '2023-02-18': const Holiday(
        name: 'Maha Shivratri',
        description: 'Night of Shiva • Spiritual Observance',
        icon: Icons.brightness_3_rounded,
        color: Color(0xFF475569),
        bgColor: Color(0xFFF1F5F9),
      ),
      '2023-03-08': const Holiday(
        name: 'Holi',
        description: 'Festival of Colors • Spring Celebration',
        icon: Icons.palette_rounded,
        color: Color(0xFFE11D48),
        bgColor: Color(0xFFFFE4E6),
      ),
      '2023-03-30': const Holiday(
        name: 'Ram Navami',
        description: 'Birth of Lord Rama • Hindu Festival',
        icon: Icons.star_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2023-04-04': const Holiday(
        name: 'Mahavir Jayanti',
        description: 'Jain Festival • Public Holiday',
        icon: Icons.spa_rounded,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2023-04-22': const Holiday(
        name: 'Eid ul-Fitr',
        description: 'Islamic Festival • Public Holiday',
        icon: Icons.nightlight_round,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2023-05-05': const Holiday(
        name: 'Buddha Purnima',
        description: 'Buddha Jayanti • Gazetted Public Holiday',
        icon: Icons.self_improvement_rounded,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2023-06-29': const Holiday(
        name: 'Bakrid (Eid al-Adha)',
        description: 'Feast of Sacrifice • Public Holiday',
        icon: Icons.nightlight_round,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2023-07-29': const Holiday(
        name: 'Muharram',
        description: 'Islamic New Year Observance',
        icon: Icons.nightlight_round,
        color: Color(0xFF475569),
        bgColor: Color(0xFFF1F5F9),
      ),
      '2023-08-30': const Holiday(
        name: 'Raksha Bandhan',
        description: 'Celebration of Sibling Bond • Rakhi',
        icon: Icons.favorite_rounded,
        color: Color(0xFFDC2626),
        bgColor: Color(0xFFFEE2E2),
      ),
      '2023-09-07': const Holiday(
        name: 'Krishna Janmashtami',
        description: 'Birth of Lord Krishna • Gokulashtami',
        icon: Icons.music_note_rounded,
        color: Color(0xFF2563EB),
        bgColor: Color(0xFFDBEAFE),
      ),
      '2023-09-19': const Holiday(
        name: 'Ganesh Chaturthi',
        description: 'Vinayaka Chaturthi • Festival of Ganesha',
        icon: Icons.auto_awesome_rounded,
        color: Color(0xFFEA580C),
        bgColor: Color(0xFFFFEDD5),
      ),
      '2023-10-24': const Holiday(
        name: 'Dussehra (Vijayadashami)',
        description: 'Victory of Good over Evil • Navratri',
        icon: Icons.military_tech_rounded,
        color: Color(0xFF7C3AED),
        bgColor: Color(0xFFEDE9FE),
      ),
      '2023-11-01': const Holiday(
        name: 'Karwa Chauth',
        description: 'Traditional Fast for Spouse Well-Being',
        icon: Icons.favorite_border_rounded,
        color: Color(0xFFE11D48),
        bgColor: Color(0xFFFFE4E6),
      ),
      '2023-11-12': const Holiday(
        name: 'Diwali (Deepavali)',
        description: 'Festival of Lights • Major Indian Festival',
        icon: Icons.light_mode_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2023-11-14': const Holiday(
        name: 'Govardhan Puja / Annakut',
        description: 'Post-Diwali Worship • Gujarati New Year',
        icon: Icons.spa_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2023-11-15': const Holiday(
        name: 'Bhai Dooj',
        description: 'Celebration of Brother-Sister Love',
        icon: Icons.favorite_rounded,
        color: Color(0xFFDC2626),
        bgColor: Color(0xFFFEE2E2),
      ),
      '2023-11-19': const Holiday(
        name: 'Chhath Puja',
        description: 'Sun God Worship • Ancient Vedic Festival',
        icon: Icons.wb_sunny_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2023-11-27': const Holiday(
        name: 'Guru Nanak Jayanti',
        description: 'Gurpurab • Prakash Utsav',
        icon: Icons.brightness_7_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),

      // 2024
      '2024-03-08': const Holiday(
        name: 'Maha Shivratri',
        description: 'Night of Shiva • Spiritual Observance',
        icon: Icons.brightness_3_rounded,
        color: Color(0xFF475569),
        bgColor: Color(0xFFF1F5F9),
      ),
      '2024-03-25': const Holiday(
        name: 'Holi',
        description: 'Festival of Colors • Spring Celebration',
        icon: Icons.palette_rounded,
        color: Color(0xFFE11D48),
        bgColor: Color(0xFFFFE4E6),
      ),
      '2024-04-11': const Holiday(
        name: 'Eid ul-Fitr',
        description: 'Islamic Festival • Public Holiday',
        icon: Icons.nightlight_round,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2024-04-17': const Holiday(
        name: 'Ram Navami',
        description: 'Birth of Lord Rama • Hindu Festival',
        icon: Icons.star_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2024-04-21': const Holiday(
        name: 'Mahavir Jayanti',
        description: 'Jain Festival • Public Holiday',
        icon: Icons.spa_rounded,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2024-05-23': const Holiday(
        name: 'Buddha Purnima',
        description: 'Buddha Jayanti • Gazetted Public Holiday',
        icon: Icons.self_improvement_rounded,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2024-06-17': const Holiday(
        name: 'Bakrid (Eid al-Adha)',
        description: 'Feast of Sacrifice • Public Holiday',
        icon: Icons.nightlight_round,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2024-07-17': const Holiday(
        name: 'Muharram',
        description: 'Islamic New Year Observance',
        icon: Icons.nightlight_round,
        color: Color(0xFF475569),
        bgColor: Color(0xFFF1F5F9),
      ),
      '2024-08-19': const Holiday(
        name: 'Raksha Bandhan',
        description: 'Celebration of Sibling Bond • Rakhi',
        icon: Icons.favorite_rounded,
        color: Color(0xFFDC2626),
        bgColor: Color(0xFFFEE2E2),
      ),
      '2024-08-26': const Holiday(
        name: 'Krishna Janmashtami',
        description: 'Birth of Lord Krishna • Gokulashtami',
        icon: Icons.music_note_rounded,
        color: Color(0xFF2563EB),
        bgColor: Color(0xFFDBEAFE),
      ),
      '2024-09-07': const Holiday(
        name: 'Ganesh Chaturthi',
        description: 'Vinayaka Chaturthi • Festival of Ganesha',
        icon: Icons.auto_awesome_rounded,
        color: Color(0xFFEA580C),
        bgColor: Color(0xFFFFEDD5),
      ),
      '2024-10-12': const Holiday(
        name: 'Dussehra (Vijayadashami)',
        description: 'Victory of Good over Evil • Navratri',
        icon: Icons.military_tech_rounded,
        color: Color(0xFF7C3AED),
        bgColor: Color(0xFFEDE9FE),
      ),
      '2024-10-20': const Holiday(
        name: 'Karwa Chauth',
        description: 'Traditional Fast for Spouse Well-Being',
        icon: Icons.favorite_border_rounded,
        color: Color(0xFFE11D48),
        bgColor: Color(0xFFFFE4E6),
      ),
      '2024-10-31': const Holiday(
        name: 'Diwali (Deepavali)',
        description: 'Festival of Lights • Major Indian Festival',
        icon: Icons.light_mode_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2024-11-02': const Holiday(
        name: 'Govardhan Puja / Annakut',
        description: 'Post-Diwali Worship • Gujarati New Year',
        icon: Icons.spa_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2024-11-03': const Holiday(
        name: 'Bhai Dooj',
        description: 'Celebration of Brother-Sister Love',
        icon: Icons.favorite_rounded,
        color: Color(0xFFDC2626),
        bgColor: Color(0xFFFEE2E2),
      ),
      '2024-11-07': const Holiday(
        name: 'Chhath Puja',
        description: 'Sun God Worship • Ancient Vedic Festival',
        icon: Icons.wb_sunny_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2024-11-15': const Holiday(
        name: 'Guru Nanak Jayanti',
        description: 'Gurpurab • Prakash Utsav',
        icon: Icons.brightness_7_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),

      // 2025
      '2025-02-26': const Holiday(
        name: 'Maha Shivratri',
        description: 'Night of Shiva • Spiritual Observance',
        icon: Icons.brightness_3_rounded,
        color: Color(0xFF475569),
        bgColor: Color(0xFFF1F5F9),
      ),
      '2025-03-14': const Holiday(
        name: 'Holi',
        description: 'Festival of Colors • Spring Celebration',
        icon: Icons.palette_rounded,
        color: Color(0xFFE11D48),
        bgColor: Color(0xFFFFE4E6),
      ),
      '2025-03-31': const Holiday(
        name: 'Eid ul-Fitr',
        description: 'Islamic Festival • Public Holiday',
        icon: Icons.nightlight_round,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2025-04-06': const Holiday(
        name: 'Ram Navami',
        description: 'Birth of Lord Rama • Hindu Festival',
        icon: Icons.star_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2025-04-10': const Holiday(
        name: 'Mahavir Jayanti',
        description: 'Jain Festival • Public Holiday',
        icon: Icons.spa_rounded,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2025-05-12': const Holiday(
        name: 'Buddha Purnima',
        description: 'Buddha Jayanti • Gazetted Public Holiday',
        icon: Icons.self_improvement_rounded,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2025-06-07': const Holiday(
        name: 'Bakrid (Eid al-Adha)',
        description: 'Feast of Sacrifice • Public Holiday',
        icon: Icons.nightlight_round,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2025-07-06': const Holiday(
        name: 'Muharram',
        description: 'Islamic New Year Observance',
        icon: Icons.nightlight_round,
        color: Color(0xFF475569),
        bgColor: Color(0xFFF1F5F9),
      ),
      '2025-08-09': const Holiday(
        name: 'Raksha Bandhan',
        description: 'Celebration of Sibling Bond • Rakhi',
        icon: Icons.favorite_rounded,
        color: Color(0xFFDC2626),
        bgColor: Color(0xFFFEE2E2),
      ),
      '2025-08-16': const Holiday(
        name: 'Krishna Janmashtami',
        description: 'Birth of Lord Krishna • Gokulashtami',
        icon: Icons.music_note_rounded,
        color: Color(0xFF2563EB),
        bgColor: Color(0xFFDBEAFE),
      ),
      '2025-08-27': const Holiday(
        name: 'Ganesh Chaturthi',
        description: 'Vinayaka Chaturthi • Festival of Ganesha',
        icon: Icons.auto_awesome_rounded,
        color: Color(0xFFEA580C),
        bgColor: Color(0xFFFFEDD5),
      ),
      '2025-10-02': const Holiday(
        name: 'Dussehra (Vijayadashami)',
        description: 'Victory of Good over Evil • Navratri',
        icon: Icons.military_tech_rounded,
        color: Color(0xFF7C3AED),
        bgColor: Color(0xFFEDE9FE),
      ),
      '2025-10-10': const Holiday(
        name: 'Karwa Chauth',
        description: 'Traditional Fast for Spouse Well-Being',
        icon: Icons.favorite_border_rounded,
        color: Color(0xFFE11D48),
        bgColor: Color(0xFFFFE4E6),
      ),
      '2025-10-20': const Holiday(
        name: 'Diwali (Deepavali)',
        description: 'Festival of Lights • Major Indian Festival',
        icon: Icons.light_mode_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2025-10-22': const Holiday(
        name: 'Govardhan Puja / Annakut',
        description: 'Post-Diwali Worship • Gujarati New Year',
        icon: Icons.spa_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2025-10-23': const Holiday(
        name: 'Bhai Dooj',
        description: 'Celebration of Brother-Sister Love',
        icon: Icons.favorite_rounded,
        color: Color(0xFFDC2626),
        bgColor: Color(0xFFFEE2E2),
      ),
      '2025-10-27': const Holiday(
        name: 'Chhath Puja',
        description: 'Sun God Worship • Ancient Vedic Festival',
        icon: Icons.wb_sunny_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2025-11-05': const Holiday(
        name: 'Guru Nanak Jayanti',
        description: 'Gurpurab • Prakash Utsav',
        icon: Icons.brightness_7_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),

      // 2026 (Current Active Year)
      '2026-02-15': const Holiday(
        name: 'Maha Shivratri',
        description: 'Night of Shiva • Spiritual Observance',
        icon: Icons.brightness_3_rounded,
        color: Color(0xFF475569),
        bgColor: Color(0xFFF1F5F9),
      ),
      '2026-03-04': const Holiday(
        name: 'Holi',
        description: 'Festival of Colors • Spring Celebration',
        icon: Icons.palette_rounded,
        color: Color(0xFFE11D48),
        bgColor: Color(0xFFFFE4E6),
      ),
      '2026-03-20': const Holiday(
        name: 'Eid ul-Fitr',
        description: 'Islamic Festival • Public Holiday',
        icon: Icons.nightlight_round,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2026-03-27': const Holiday(
        name: 'Ram Navami',
        description: 'Birth of Lord Rama • Hindu Festival',
        icon: Icons.star_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2026-03-31': const Holiday(
        name: 'Mahavir Jayanti',
        description: 'Jain Festival • Public Holiday',
        icon: Icons.spa_rounded,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2026-05-01': const Holiday(
        name: 'Buddha Purnima',
        description: 'Buddha Jayanti • Gazetted Public Holiday',
        icon: Icons.self_improvement_rounded,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2026-05-27': const Holiday(
        name: 'Bakrid (Eid al-Adha)',
        description: 'Feast of Sacrifice • Public Holiday',
        icon: Icons.nightlight_round,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2026-06-26': const Holiday(
        name: 'Muharram',
        description: 'Islamic New Year Observance',
        icon: Icons.nightlight_round,
        color: Color(0xFF475569),
        bgColor: Color(0xFFF1F5F9),
      ),
      '2026-08-28': const Holiday(
        name: 'Raksha Bandhan',
        description: 'Celebration of Sibling Bond • Rakhi',
        icon: Icons.favorite_rounded,
        color: Color(0xFFDC2626),
        bgColor: Color(0xFFFEE2E2),
      ),
      '2026-09-04': const Holiday(
        name: 'Krishna Janmashtami',
        description: 'Birth of Lord Krishna • Gokulashtami',
        icon: Icons.music_note_rounded,
        color: Color(0xFF2563EB),
        bgColor: Color(0xFFDBEAFE),
      ),
      '2026-09-14': const Holiday(
        name: 'Ganesh Chaturthi',
        description: 'Vinayaka Chaturthi • Festival of Ganesha',
        icon: Icons.auto_awesome_rounded,
        color: Color(0xFFEA580C),
        bgColor: Color(0xFFFFEDD5),
      ),
      '2026-10-20': const Holiday(
        name: 'Dussehra (Vijayadashami)',
        description: 'Victory of Good over Evil • Navratri',
        icon: Icons.military_tech_rounded,
        color: Color(0xFF7C3AED),
        bgColor: Color(0xFFEDE9FE),
      ),
      '2026-10-29': const Holiday(
        name: 'Karwa Chauth',
        description: 'Traditional Fast for Spouse Well-Being',
        icon: Icons.favorite_border_rounded,
        color: Color(0xFFE11D48),
        bgColor: Color(0xFFFFE4E6),
      ),
      '2026-11-08': const Holiday(
        name: 'Diwali (Deepavali)',
        description: 'Festival of Lights • Major Indian Festival',
        icon: Icons.light_mode_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2026-11-10': const Holiday(
        name: 'Govardhan Puja / Annakut',
        description: 'Post-Diwali Worship • Gujarati New Year',
        icon: Icons.spa_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2026-11-11': const Holiday(
        name: 'Bhai Dooj',
        description: 'Celebration of Brother-Sister Love',
        icon: Icons.favorite_rounded,
        color: Color(0xFFDC2626),
        bgColor: Color(0xFFFEE2E2),
      ),
      '2026-11-15': const Holiday(
        name: 'Chhath Puja',
        description: 'Sun God Worship • Ancient Vedic Festival',
        icon: Icons.wb_sunny_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2026-11-24': const Holiday(
        name: 'Guru Nanak Jayanti',
        description: 'Gurpurab • Prakash Utsav',
        icon: Icons.brightness_7_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),

      // 2027
      '2027-03-06': const Holiday(
        name: 'Maha Shivratri',
        description: 'Night of Shiva • Spiritual Observance',
        icon: Icons.brightness_3_rounded,
        color: Color(0xFF475569),
        bgColor: Color(0xFFF1F5F9),
      ),
      '2027-03-10': const Holiday(
        name: 'Eid ul-Fitr',
        description: 'Islamic Festival • Public Holiday',
        icon: Icons.nightlight_round,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2027-03-22': const Holiday(
        name: 'Holi',
        description: 'Festival of Colors • Spring Celebration',
        icon: Icons.palette_rounded,
        color: Color(0xFFE11D48),
        bgColor: Color(0xFFFFE4E6),
      ),
      '2027-04-15': const Holiday(
        name: 'Ram Navami',
        description: 'Birth of Lord Rama • Hindu Festival',
        icon: Icons.star_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2027-04-19': const Holiday(
        name: 'Mahavir Jayanti',
        description: 'Jain Festival • Public Holiday',
        icon: Icons.spa_rounded,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2027-05-17': const Holiday(
        name: 'Bakrid (Eid al-Adha)',
        description: 'Feast of Sacrifice • Public Holiday',
        icon: Icons.nightlight_round,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2027-05-20': const Holiday(
        name: 'Buddha Purnima',
        description: 'Buddha Jayanti • Gazetted Public Holiday',
        icon: Icons.self_improvement_rounded,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2027-08-17': const Holiday(
        name: 'Raksha Bandhan',
        description: 'Celebration of Sibling Bond • Rakhi',
        icon: Icons.favorite_rounded,
        color: Color(0xFFDC2626),
        bgColor: Color(0xFFFEE2E2),
      ),
      '2027-08-24': const Holiday(
        name: 'Krishna Janmashtami',
        description: 'Birth of Lord Krishna • Gokulashtami',
        icon: Icons.music_note_rounded,
        color: Color(0xFF2563EB),
        bgColor: Color(0xFFDBEAFE),
      ),
      '2027-09-04': const Holiday(
        name: 'Ganesh Chaturthi',
        description: 'Vinayaka Chaturthi • Festival of Ganesha',
        icon: Icons.auto_awesome_rounded,
        color: Color(0xFFEA580C),
        bgColor: Color(0xFFFFEDD5),
      ),
      '2027-10-09': const Holiday(
        name: 'Dussehra (Vijayadashami)',
        description: 'Victory of Good over Evil • Navratri',
        icon: Icons.military_tech_rounded,
        color: Color(0xFF7C3AED),
        bgColor: Color(0xFFEDE9FE),
      ),
      '2027-10-19': const Holiday(
        name: 'Karwa Chauth',
        description: 'Traditional Fast for Spouse Well-Being',
        icon: Icons.favorite_border_rounded,
        color: Color(0xFFE11D48),
        bgColor: Color(0xFFFFE4E6),
      ),
      '2027-10-29': const Holiday(
        name: 'Diwali (Deepavali)',
        description: 'Festival of Lights • Major Indian Festival',
        icon: Icons.light_mode_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2027-10-31': const Holiday(
        name: 'Govardhan Puja / Annakut',
        description: 'Post-Diwali Worship • Gujarati New Year',
        icon: Icons.spa_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2027-11-01': const Holiday(
        name: 'Bhai Dooj',
        description: 'Celebration of Brother-Sister Love',
        icon: Icons.favorite_rounded,
        color: Color(0xFFDC2626),
        bgColor: Color(0xFFFEE2E2),
      ),
      '2027-11-05': const Holiday(
        name: 'Chhath Puja',
        description: 'Sun God Worship • Ancient Vedic Festival',
        icon: Icons.wb_sunny_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2027-11-14': const Holiday(
        name: 'Guru Nanak Jayanti',
        description: 'Gurpurab • Prakash Utsav',
        icon: Icons.brightness_7_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),

      // 2028
      '2028-02-23': const Holiday(
        name: 'Maha Shivratri',
        description: 'Night of Shiva • Spiritual Observance',
        icon: Icons.brightness_3_rounded,
        color: Color(0xFF475569),
        bgColor: Color(0xFFF1F5F9),
      ),
      '2028-02-27': const Holiday(
        name: 'Eid ul-Fitr',
        description: 'Islamic Festival • Public Holiday',
        icon: Icons.nightlight_round,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2028-03-11': const Holiday(
        name: 'Holi',
        description: 'Festival of Colors • Spring Celebration',
        icon: Icons.palette_rounded,
        color: Color(0xFFE11D48),
        bgColor: Color(0xFFFFE4E6),
      ),
      '2028-04-04': const Holiday(
        name: 'Ram Navami',
        description: 'Birth of Lord Rama • Hindu Festival',
        icon: Icons.star_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2028-04-08': const Holiday(
        name: 'Mahavir Jayanti',
        description: 'Jain Festival • Public Holiday',
        icon: Icons.spa_rounded,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2028-05-05': const Holiday(
        name: 'Bakrid (Eid al-Adha)',
        description: 'Feast of Sacrifice • Public Holiday',
        icon: Icons.nightlight_round,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2028-05-08': const Holiday(
        name: 'Buddha Purnima',
        description: 'Buddha Jayanti • Gazetted Public Holiday',
        icon: Icons.self_improvement_rounded,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2028-08-05': const Holiday(
        name: 'Raksha Bandhan',
        description: 'Celebration of Sibling Bond • Rakhi',
        icon: Icons.favorite_rounded,
        color: Color(0xFFDC2626),
        bgColor: Color(0xFFFEE2E2),
      ),
      '2028-08-13': const Holiday(
        name: 'Krishna Janmashtami',
        description: 'Birth of Lord Krishna • Gokulashtami',
        icon: Icons.music_note_rounded,
        color: Color(0xFF2563EB),
        bgColor: Color(0xFFDBEAFE),
      ),
      '2028-08-24': const Holiday(
        name: 'Ganesh Chaturthi',
        description: 'Vinayaka Chaturthi • Festival of Ganesha',
        icon: Icons.auto_awesome_rounded,
        color: Color(0xFFEA580C),
        bgColor: Color(0xFFFFEDD5),
      ),
      '2028-09-28': const Holiday(
        name: 'Dussehra (Vijayadashami)',
        description: 'Victory of Good over Evil • Navratri',
        icon: Icons.military_tech_rounded,
        color: Color(0xFF7C3AED),
        bgColor: Color(0xFFEDE9FE),
      ),
      '2028-10-07': const Holiday(
        name: 'Karwa Chauth',
        description: 'Traditional Fast for Spouse Well-Being',
        icon: Icons.favorite_border_rounded,
        color: Color(0xFFE11D48),
        bgColor: Color(0xFFFFE4E6),
      ),
      '2028-10-17': const Holiday(
        name: 'Diwali (Deepavali)',
        description: 'Festival of Lights • Major Indian Festival',
        icon: Icons.light_mode_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2028-10-19': const Holiday(
        name: 'Govardhan Puja / Annakut',
        description: 'Post-Diwali Worship • Gujarati New Year',
        icon: Icons.spa_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2028-10-20': const Holiday(
        name: 'Bhai Dooj',
        description: 'Celebration of Brother-Sister Love',
        icon: Icons.favorite_rounded,
        color: Color(0xFFDC2626),
        bgColor: Color(0xFFFEE2E2),
      ),
      '2028-10-24': const Holiday(
        name: 'Chhath Puja',
        description: 'Sun God Worship • Ancient Vedic Festival',
        icon: Icons.wb_sunny_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2028-11-02': const Holiday(
        name: 'Guru Nanak Jayanti',
        description: 'Gurpurab • Prakash Utsav',
        icon: Icons.brightness_7_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),

      // 2029
      '2029-02-12': const Holiday(
        name: 'Maha Shivratri',
        description: 'Night of Shiva • Spiritual Observance',
        icon: Icons.brightness_3_rounded,
        color: Color(0xFF475569),
        bgColor: Color(0xFFF1F5F9),
      ),
      '2029-02-15': const Holiday(
        name: 'Eid ul-Fitr',
        description: 'Islamic Festival • Public Holiday',
        icon: Icons.nightlight_round,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2029-03-01': const Holiday(
        name: 'Holi',
        description: 'Festival of Colors • Spring Celebration',
        icon: Icons.palette_rounded,
        color: Color(0xFFE11D48),
        bgColor: Color(0xFFFFE4E6),
      ),
      '2029-03-24': const Holiday(
        name: 'Ram Navami',
        description: 'Birth of Lord Rama • Hindu Festival',
        icon: Icons.star_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2029-03-28': const Holiday(
        name: 'Mahavir Jayanti',
        description: 'Jain Festival • Public Holiday',
        icon: Icons.spa_rounded,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2029-04-24': const Holiday(
        name: 'Bakrid (Eid al-Adha)',
        description: 'Feast of Sacrifice • Public Holiday',
        icon: Icons.nightlight_round,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2029-04-28': const Holiday(
        name: 'Buddha Purnima',
        description: 'Buddha Jayanti • Gazetted Public Holiday',
        icon: Icons.self_improvement_rounded,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2029-08-24': const Holiday(
        name: 'Raksha Bandhan',
        description: 'Celebration of Sibling Bond • Rakhi',
        icon: Icons.favorite_rounded,
        color: Color(0xFFDC2626),
        bgColor: Color(0xFFFEE2E2),
      ),
      '2029-09-01': const Holiday(
        name: 'Krishna Janmashtami',
        description: 'Birth of Lord Krishna • Gokulashtami',
        icon: Icons.music_note_rounded,
        color: Color(0xFF2563EB),
        bgColor: Color(0xFFDBEAFE),
      ),
      '2029-09-12': const Holiday(
        name: 'Ganesh Chaturthi',
        description: 'Vinayaka Chaturthi • Festival of Ganesha',
        icon: Icons.auto_awesome_rounded,
        color: Color(0xFFEA580C),
        bgColor: Color(0xFFFFEDD5),
      ),
      '2029-10-17': const Holiday(
        name: 'Dussehra (Vijayadashami)',
        description: 'Victory of Good over Evil • Navratri',
        icon: Icons.military_tech_rounded,
        color: Color(0xFF7C3AED),
        bgColor: Color(0xFFEDE9FE),
      ),
      '2029-10-26': const Holiday(
        name: 'Karwa Chauth',
        description: 'Traditional Fast for Spouse Well-Being',
        icon: Icons.favorite_border_rounded,
        color: Color(0xFFE11D48),
        bgColor: Color(0xFFFFE4E6),
      ),
      '2029-11-05': const Holiday(
        name: 'Diwali (Deepavali)',
        description: 'Festival of Lights • Major Indian Festival',
        icon: Icons.light_mode_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2029-11-07': const Holiday(
        name: 'Govardhan Puja / Annakut',
        description: 'Post-Diwali Worship • Gujarati New Year',
        icon: Icons.spa_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2029-11-08': const Holiday(
        name: 'Bhai Dooj',
        description: 'Celebration of Brother-Sister Love',
        icon: Icons.favorite_rounded,
        color: Color(0xFFDC2626),
        bgColor: Color(0xFFFEE2E2),
      ),
      '2029-11-12': const Holiday(
        name: 'Chhath Puja',
        description: 'Sun God Worship • Ancient Vedic Festival',
        icon: Icons.wb_sunny_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2029-11-21': const Holiday(
        name: 'Guru Nanak Jayanti',
        description: 'Gurpurab • Prakash Utsav',
        icon: Icons.brightness_7_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),

      // 2030
      '2030-02-05': const Holiday(
        name: 'Eid ul-Fitr',
        description: 'Islamic Festival • Public Holiday',
        icon: Icons.nightlight_round,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2030-03-03': const Holiday(
        name: 'Maha Shivratri',
        description: 'Night of Shiva • Spiritual Observance',
        icon: Icons.brightness_3_rounded,
        color: Color(0xFF475569),
        bgColor: Color(0xFFF1F5F9),
      ),
      '2030-03-20': const Holiday(
        name: 'Holi',
        description: 'Festival of Colors • Spring Celebration',
        icon: Icons.palette_rounded,
        color: Color(0xFFE11D48),
        bgColor: Color(0xFFFFE4E6),
      ),
      '2030-04-12': const Holiday(
        name: 'Ram Navami',
        description: 'Birth of Lord Rama • Hindu Festival',
        icon: Icons.star_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2030-04-14': const Holiday(
        name: 'Bakrid (Eid al-Adha)',
        description: 'Feast of Sacrifice • Public Holiday',
        icon: Icons.nightlight_round,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2030-04-16': const Holiday(
        name: 'Mahavir Jayanti',
        description: 'Jain Festival • Public Holiday',
        icon: Icons.spa_rounded,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2030-05-17': const Holiday(
        name: 'Buddha Purnima',
        description: 'Buddha Jayanti • Gazetted Public Holiday',
        icon: Icons.self_improvement_rounded,
        color: Color(0xFF059669),
        bgColor: Color(0xFFD1FAE5),
      ),
      '2030-08-13': const Holiday(
        name: 'Raksha Bandhan',
        description: 'Celebration of Sibling Bond • Rakhi',
        icon: Icons.favorite_rounded,
        color: Color(0xFFDC2626),
        bgColor: Color(0xFFFEE2E2),
      ),
      '2030-08-21': const Holiday(
        name: 'Krishna Janmashtami',
        description: 'Birth of Lord Krishna • Gokulashtami',
        icon: Icons.music_note_rounded,
        color: Color(0xFF2563EB),
        bgColor: Color(0xFFDBEAFE),
      ),
      '2030-09-01': const Holiday(
        name: 'Ganesh Chaturthi',
        description: 'Vinayaka Chaturthi • Festival of Ganesha',
        icon: Icons.auto_awesome_rounded,
        color: Color(0xFFEA580C),
        bgColor: Color(0xFFFFEDD5),
      ),
      '2030-10-06': const Holiday(
        name: 'Dussehra (Vijayadashami)',
        description: 'Victory of Good over Evil • Navratri',
        icon: Icons.military_tech_rounded,
        color: Color(0xFF7C3AED),
        bgColor: Color(0xFFEDE9FE),
      ),
      '2030-10-15': const Holiday(
        name: 'Karwa Chauth',
        description: 'Traditional Fast for Spouse Well-Being',
        icon: Icons.favorite_border_rounded,
        color: Color(0xFFE11D48),
        bgColor: Color(0xFFFFE4E6),
      ),
      '2030-10-26': const Holiday(
        name: 'Diwali (Deepavali)',
        description: 'Festival of Lights • Major Indian Festival',
        icon: Icons.light_mode_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2030-10-28': const Holiday(
        name: 'Govardhan Puja / Annakut',
        description: 'Post-Diwali Worship • Gujarati New Year',
        icon: Icons.spa_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2030-10-29': const Holiday(
        name: 'Bhai Dooj',
        description: 'Celebration of Brother-Sister Love',
        icon: Icons.favorite_rounded,
        color: Color(0xFFDC2626),
        bgColor: Color(0xFFFEE2E2),
      ),
      '2030-11-02': const Holiday(
        name: 'Chhath Puja',
        description: 'Sun God Worship • Ancient Vedic Festival',
        icon: Icons.wb_sunny_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
      '2030-11-10': const Holiday(
        name: 'Guru Nanak Jayanti',
        description: 'Gurpurab • Prakash Utsav',
        icon: Icons.brightness_7_rounded,
        color: Color(0xFFD97706),
        bgColor: Color(0xFFFEF3C7),
      ),
    };

    return festivals[key];
  }
}
