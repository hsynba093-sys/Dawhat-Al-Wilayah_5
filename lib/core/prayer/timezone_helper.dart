import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../models/city_location.dart';

/// مساعد خفيف للتعامل مع المناطق الزمنية والتوقيت الصيفي بدون إنترنت
/// باستخدام قاعدة بيانات العشر سنوات (`latest_10y.dart`) لتقليل حجم التطبيق.
abstract final class TimezoneHelper {
  static bool _initialized = false;
  static List<String>? _cachedIds;

  /// تهيئة قاعدة المناطق الزمنية مرة واحدة بشكل آمن (تعمل في التطبيق والاختبارات).
  static void ensureInitialized() {
    if (_initialized) {
      return;
    }
    tz_data.initializeTimeZones();
    _initialized = true;
  }

  /// قائمة معرّفات IANA المتوفرة في حزمة `timezone` (مرتبة أبجدياً).
  static List<String> availableTimeZoneIds() {
    ensureInitialized();
    final cached = _cachedIds;
    if (cached != null) {
      return cached;
    }
    final sorted = tz.timeZoneDatabase.locations.keys.toList()..sort();
    _cachedIds = List<String>.unmodifiable(sorted);
    return _cachedIds!;
  }

  /// التحقق من أن معرّف المنطقة الزمنية موجود وصالح في القاعدة المحلية.
  static bool isValidTimeZone(String? timeZoneId) {
    if (timeZoneId == null || timeZoneId.trim().isEmpty) {
      return false;
    }
    ensureInitialized();
    return tz.timeZoneDatabase.locations.containsKey(timeZoneId.trim());
  }

  /// يعيد فرق التوقيت عن UTC بالساعات لتاريخ معين مع مراعاة التوقيت الصيفي.
  static double offsetHoursForDate({
    required String? timeZoneId,
    required double fallbackOffsetHours,
    required DateTime date,
  }) {
    if (timeZoneId == null || timeZoneId.isEmpty) {
      return fallbackOffsetHours;
    }
    ensureInitialized();
    try {
      final location = tz.getLocation(timeZoneId);
      // استخدام منتصف اليوم لتفادي ساعات الانتقال الملتبسة للتوقيت الصيفي.
      final midday = tz.TZDateTime(
        location,
        date.year,
        date.month,
        date.day,
        12,
      );
      return midday.timeZoneOffset.inMinutes / 60.0;
    } catch (_) {
      return fallbackOffsetHours;
    }
  }

  /// يحدد ما إذا كان الموقع يعتمد على المنطقة الزمنية للجهاز (GPS أو يدوي بدون IANA).
  static bool useDeviceTimeZone(CityLocation location) {
    return location.isGps ||
        (location.isManualCoords &&
            (location.timeZoneId == null || location.timeZoneId!.isEmpty));
  }

  /// يحسب فرق التوقيت عن UTC بالساعات لموقع وتاريخ محددين (مع دعم التوقيت الصيفي).
  static double offsetHoursForLocationAndDate({
    required CityLocation location,
    required DateTime date,
  }) {
    final fallbackOffset = useDeviceTimeZone(location)
        ? DateTime(date.year, date.month, date.day, 12)
                .timeZoneOffset
                .inMinutes /
            60.0
        : location.timezoneOffsetHours;
    return offsetHoursForDate(
      timeZoneId: location.timeZoneId,
      fallbackOffsetHours: fallbackOffset,
      date: date,
    );
  }

  /// يحوّل اللحظة المرجعية إلى التاريخ والوقت المحلي (وقت الحائط) للموقع المحدد.
  /// مع GPS يُستخدم وقت الجهاز المحلي دائماً.
  static DateTime localNowForLocation({
    required CityLocation location,
    required DateTime referenceNow,
  }) {
    final timeZoneId = location.timeZoneId;
    if (location.isGps || timeZoneId == null || timeZoneId.isEmpty) {
      return referenceNow;
    }
    ensureInitialized();
    try {
      final tzLocation = tz.getLocation(timeZoneId);
      final converted = tz.TZDateTime.from(referenceNow.toUtc(), tzLocation);
      return DateTime(
        converted.year,
        converted.month,
        converted.day,
        converted.hour,
        converted.minute,
        converted.second,
        converted.millisecond,
      );
    } catch (_) {
      return referenceNow;
    }
  }
}
