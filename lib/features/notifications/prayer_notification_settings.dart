import 'package:shared_preferences/shared_preferences.dart';

import '../../core/prayer/jafari_prayer_calculator.dart';

/// إعدادات تنبيهات أوقات الصلاة بدون إنترنت (مفاتيح تشغيل لكل وقت + تذكير قبله بالدقائق).
class PrayerNotificationSettings {
  const PrayerNotificationSettings({
    required this.enabledMap,
    required this.reminderMinutesBefore,
  });

  static const String _enabledPrefix = 'notif_enabled_';
  static const String _reminderKey = 'notif_reminder_min';

  static const List<int> allowedReminderMinutes = <int>[0, 5, 10, 15, 20, 30];

  final Map<PrayerTimeType, bool> enabledMap;
  final int reminderMinutesBefore;

  bool isEnabled(PrayerTimeType type) => enabledMap[type] ?? false;
  bool get hasAnyEnabled => enabledMap.values.any((v) => v);

  static const PrayerNotificationSettings defaults = PrayerNotificationSettings(
    enabledMap: <PrayerTimeType, bool>{
      PrayerTimeType.fajr: false,
      PrayerTimeType.sunrise: false,
      PrayerTimeType.dhuhr: false,
      PrayerTimeType.asr: false,
      PrayerTimeType.maghrib: false,
      PrayerTimeType.isha: false,
      PrayerTimeType.midnight: false,
    },
    reminderMinutesBefore: 0,
  );

  PrayerNotificationSettings copyWith({
    Map<PrayerTimeType, bool>? enabledMap,
    int? reminderMinutesBefore,
  }) {
    return PrayerNotificationSettings(
      enabledMap: enabledMap ?? this.enabledMap,
      reminderMinutesBefore:
          reminderMinutesBefore ?? this.reminderMinutesBefore,
    );
  }

  static Future<PrayerNotificationSettings> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final map = <PrayerTimeType, bool>{};
      for (final type in PrayerTimeType.values) {
        map[type] = prefs.getBool('$_enabledPrefix${type.name}') ?? false;
      }
      final rawReminder = prefs.getInt(_reminderKey) ?? 0;
      final reminder = allowedReminderMinutes.contains(rawReminder)
          ? rawReminder
          : 0;
      return PrayerNotificationSettings(
        enabledMap: map,
        reminderMinutesBefore: reminder,
      );
    } catch (_) {
      return defaults;
    }
  }

  Future<void> save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final type in PrayerTimeType.values) {
        await prefs.setBool(
          '$_enabledPrefix${type.name}',
          enabledMap[type] ?? false,
        );
      }
      await prefs.setInt(_reminderKey, reminderMinutesBefore);
    } catch (_) {
      // يستمر التطبيق بالعمل.
    }
  }
}
