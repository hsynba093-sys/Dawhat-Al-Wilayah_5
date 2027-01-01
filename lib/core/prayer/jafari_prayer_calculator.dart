import 'dart:math' as math;

/// أنواع الأوقات الشرعية المعروضة في التطبيق.
enum PrayerTimeType {
  fajr,
  sunrise,
  dhuhr,
  asr,
  maghrib,
  isha,
  midnight,
}

/// نوع المعالجة المطبقة عند خطوط العرض المرتفعة أو القريبة من القطبين.
enum HighLatitudeAdjustment {
  /// لا توجد حاجة لمعالجة خاصة (كل الزوايا الفلكية متحققة).
  none,

  /// قاعدة سُبع الليل لعدم تحقق زاوية الفجر أو المغرب أو العشاء فلكياً.
  seventhOfNight,

  /// قاعدة العرض القطبي التقديرية (مرجع 48°) لعدم شروق أو غروب الشمس فلكياً.
  polarFallback,
}

/// نتيجة حساب أوقات الصلاة ليوم محدد.
class DailyPrayerTimes {
  const DailyPrayerTimes({
    required this.date,
    required this.times,
    this.highLatitudeAdjustment = HighLatitudeAdjustment.none,
  });

  final DateTime date;
  final Map<PrayerTimeType, DateTime> times;
  final HighLatitudeAdjustment highLatitudeAdjustment;

  DateTime operator [](PrayerTimeType type) => times[type]!;
}

/// معلومات الصلاة القادمة والعد التنازلي لها.
class NextPrayerInfo {
  const NextPrayerInfo({
    required this.type,
    required this.time,
    required this.remaining,
    required this.isTomorrow,
  });

  final PrayerTimeType type;
  final DateTime time;
  final Duration remaining;
  final bool isTomorrow;
}

/// حاسبة أوقات الصلاة بدون إنترنت بالطريقة الجعفرية (معهد ليفا، قم):
/// - الفجر: 16° تحت الأفق
/// - المغرب: 4° تحت الأفق
/// - العشاء: 14° تحت الأفق
/// - العصر: ظل المثل الواحد
/// - منتصف الليل الشرعي (الجعفري): منتصف المسافة بين الغروب وفجر اليوم التالي
/// - خطوط العرض المرتفعة: قاعدة سُبع الليل، وعند المناطق القطبية مرجع 48° مع توضيح للمستخدم.
abstract final class JafariPrayerCalculator {
  static const double fajrAngle = 16.0;
  static const double sunriseAngle = 0.833;
  static const double maghribAngle = 4.0;
  static const double ishaAngle = 14.0;
  static const double polarReferenceLatitude = 48.0;

  static const List<PrayerTimeType> nextPrayerOrder = <PrayerTimeType>[
    PrayerTimeType.fajr,
    PrayerTimeType.dhuhr,
    PrayerTimeType.asr,
    PrayerTimeType.maghrib,
    PrayerTimeType.isha,
  ];

  static DailyPrayerTimes calculate({
    required DateTime date,
    required double latitude,
    required double longitude,
    required double timezoneOffsetHours,
    double? tomorrowTimezoneOffsetHours,
    Map<PrayerTimeType, int> minuteAdjustments = const <PrayerTimeType, int>{},
  }) {
    final safeLat =
        latitude.isFinite ? latitude.clamp(-89.9, 89.9) : 0.0;
    final safeLon =
        longitude.isFinite ? longitude.clamp(-180.0, 180.0) : 0.0;
    final safeTz =
        timezoneOffsetHours.isFinite ? timezoneOffsetHours : 0.0;

    final dayOnly = DateTime(date.year, date.month, date.day);
    final jd = _julianDate(dayOnly.year, dayOnly.month, dayOnly.day) -
        safeLon / (15.0 * 24.0);
    final nextDay = DateTime(dayOnly.year, dayOnly.month, dayOnly.day + 1);
    final nextJd = _julianDate(nextDay.year, nextDay.month, nextDay.day) -
        safeLon / (15.0 * 24.0);

    final double offset = safeTz - safeLon / 15.0;
    final double refLat =
        safeLat >= 0 ? polarReferenceLatitude : -polarReferenceLatitude;

    HighLatitudeAdjustment adjustment = HighLatitudeAdjustment.none;

    final double? rawSunrise = _sunAngleTimeOrNull(
      jd,
      safeLat,
      sunriseAngle,
      6.0 / 24.0,
      isMorning: true,
    );
    final double? rawSunset = _sunAngleTimeOrNull(
      jd,
      safeLat,
      sunriseAngle,
      18.0 / 24.0,
      isMorning: false,
    );
    final double? rawNextSunrise = _sunAngleTimeOrNull(
      nextJd,
      safeLat,
      sunriseAngle,
      6.0 / 24.0,
      isMorning: true,
    );

    final bool isPolar =
        rawSunrise == null || rawSunset == null || rawNextSunrise == null;
    final double calcLat = isPolar ? refLat : safeLat;
    if (isPolar) {
      adjustment = HighLatitudeAdjustment.polarFallback;
    }

    final double sunriseHours = (rawSunrise ??
            _sunAngleTimeOrFallback(
              jd,
              refLat,
              sunriseAngle,
              6.0 / 24.0,
              isMorning: true,
            )) +
        offset;
    final double sunsetHours = (rawSunset ??
            _sunAngleTimeOrFallback(
              jd,
              refLat,
              sunriseAngle,
              18.0 / 24.0,
              isMorning: false,
            )) +
        offset;
    final double nextSunriseHours = (rawNextSunrise ??
            _sunAngleTimeOrFallback(
              nextJd,
              refLat,
              sunriseAngle,
              6.0 / 24.0,
              isMorning: true,
            )) +
        offset;

    final double dhuhrHours = _midDay(jd + 12.0 / 24.0) + offset;

    final double validNight =
        _fixHour(nextSunriseHours - sunsetHours).clamp(2.0, 22.0);
    final double nightSeventh = validNight / 7.0;

    final double? rawFajr = isPolar
        ? null
        : _sunAngleTimeOrNull(
            jd,
            calcLat,
            fajrAngle,
            5.0 / 24.0,
            isMorning: true,
          );
    final double? rawMaghrib = isPolar
        ? null
        : _sunAngleTimeOrNull(
            jd,
            calcLat,
            maghribAngle,
            18.0 / 24.0,
            isMorning: false,
          );
    final double? rawIsha = isPolar
        ? null
        : _sunAngleTimeOrNull(
            jd,
            calcLat,
            ishaAngle,
            19.0 / 24.0,
            isMorning: false,
          );

    if (!isPolar &&
        (rawFajr == null || rawMaghrib == null || rawIsha == null)) {
      adjustment = HighLatitudeAdjustment.seventhOfNight;
    }

    double fajrHours = rawFajr != null
        ? rawFajr + offset
        : sunriseHours - nightSeventh;
    double ishaHours = rawIsha != null
        ? rawIsha + offset
        : sunsetHours + nightSeventh;
    double maghribHours = rawMaghrib != null
        ? rawMaghrib + offset
        : sunsetHours + (ishaHours - sunsetHours) * (maghribAngle / ishaAngle);

    // التأكد من عدم انقلاب الترتيب في أي حالة شاذة عند خطوط العرض المرتفعة.
    if (fajrHours >= sunriseHours) {
      fajrHours = sunriseHours - nightSeventh;
    }
    if (maghribHours <= sunsetHours) {
      maghribHours =
          sunsetHours + (ishaHours - sunsetHours) * (maghribAngle / ishaAngle);
    }
    if (ishaHours <= maghribHours) {
      ishaHours = maghribHours + 0.25;
    }

    final double? rawAsr = _asrTimeOrNull(
      jd,
      calcLat,
      13.0 / 24.0,
      shadowFactor: 1.0,
    );
    double asrHours = rawAsr != null
        ? rawAsr + offset
        : dhuhrHours + (sunsetHours - dhuhrHours) * 0.55;
    if (asrHours <= dhuhrHours || asrHours >= sunsetHours) {
      asrHours = dhuhrHours + (sunsetHours - dhuhrHours) * 0.55;
    }

    // فجر اليوم التالي لحساب منتصف الليل الشرعي الجعفري.
    final double? rawTomorrowFajr = isPolar
        ? null
        : _sunAngleTimeOrNull(
            nextJd,
            calcLat,
            fajrAngle,
            5.0 / 24.0,
            isMorning: true,
          );
    final double tomorrowFajrHours = rawTomorrowFajr != null
        ? rawTomorrowFajr + offset
        : nextSunriseHours - nightSeventh;

    final double nightDuration = _fixHour(tomorrowFajrHours - sunsetHours);
    final double midnightHours = sunsetHours + nightDuration / 2.0;
    if (ishaHours >= midnightHours && midnightHours > maghribHours + 0.05) {
      ishaHours = (maghribHours + midnightHours) / 2.0;
    }

    DateTime toDateTime(PrayerTimeType type, double hours) {
      final safeHours = hours.isFinite ? hours : 12.0;
      final adj = minuteAdjustments[type] ?? 0;
      final totalMinutes = (safeHours * 60.0).round() + adj;
      final wall = DateTime.utc(dayOnly.year, dayOnly.month, dayOnly.day)
          .add(Duration(minutes: totalMinutes));
      return DateTime(wall.year, wall.month, wall.day, wall.hour, wall.minute);
    }

    return DailyPrayerTimes(
      date: dayOnly,
      highLatitudeAdjustment: adjustment,
      times: <PrayerTimeType, DateTime>{
        PrayerTimeType.fajr: toDateTime(PrayerTimeType.fajr, fajrHours),
        PrayerTimeType.sunrise:
            toDateTime(PrayerTimeType.sunrise, sunriseHours),
        PrayerTimeType.dhuhr: toDateTime(PrayerTimeType.dhuhr, dhuhrHours),
        PrayerTimeType.asr: toDateTime(PrayerTimeType.asr, asrHours),
        PrayerTimeType.maghrib:
            toDateTime(PrayerTimeType.maghrib, maghribHours),
        PrayerTimeType.isha: toDateTime(PrayerTimeType.isha, ishaHours),
        PrayerTimeType.midnight:
            toDateTime(PrayerTimeType.midnight, midnightHours),
      },
    );
  }

  static Duration _wallClockDiff(DateTime target, DateTime now) {
    final targetUtc = DateTime.utc(
      target.year,
      target.month,
      target.day,
      target.hour,
      target.minute,
      target.second,
    );
    final nowUtc = DateTime.utc(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
      now.second,
    );
    return targetUtc.difference(nowUtc);
  }

  static NextPrayerInfo nextPrayer({
    required DateTime now,
    required DailyPrayerTimes today,
    required DailyPrayerTimes tomorrow,
  }) {
    for (final type in nextPrayerOrder) {
      final prayerTime = today[type];
      final diff = _wallClockDiff(prayerTime, now);
      if (!diff.isNegative && diff > Duration.zero) {
        return NextPrayerInfo(
          type: type,
          time: prayerTime,
          remaining: diff,
          isTomorrow: false,
        );
      }
    }

    final nextFajr = tomorrow[PrayerTimeType.fajr];
    final nextDiff = _wallClockDiff(nextFajr, now);
    return NextPrayerInfo(
      type: PrayerTimeType.fajr,
      time: nextFajr,
      remaining: nextDiff.isNegative ? Duration.zero : nextDiff,
      isTomorrow: true,
    );
  }

  static double _julianDate(int year, int month, int day) {
    int y = year;
    int m = month;
    if (m <= 2) {
      y -= 1;
      m += 12;
    }
    final int a = (y / 100).floor();
    final int b = 2 - a + (a / 4).floor();
    return (365.25 * (y + 4716)).floor() +
        (30.6001 * (m + 1)).floor() +
        day +
        b -
        1524.5;
  }

  static ({double decl, double eqt}) _sunPosition(double jd) {
    final double d = jd - 2451545.0;
    final double g = _fixAngle(357.529 + 0.98560028 * d);
    final double q = _fixAngle(280.459 + 0.98564736 * d);
    final double l = _fixAngle(q + 1.915 * _sinD(g) + 0.020 * _sinD(2 * g));
    final double e = 23.439 - 0.00000036 * d;

    final double ra = _atan2D(_cosD(e) * _sinD(l), _cosD(l)) / 15.0;
    final double decl = _asinD(_sinD(e) * _sinD(l));
    final double eqt = _fixSignedHour(q / 15.0 - ra);
    return (decl: decl, eqt: eqt);
  }

  static double _midDay(double jd) {
    final double eqt = _sunPosition(jd).eqt;
    return _fixHour(12.0 - eqt);
  }

  static double? _sunAngleTimeOrNull(
    double baseJd,
    double latitude,
    double angle,
    double dayPortion, {
    required bool isMorning,
  }) {
    final double decl = _sunPosition(baseJd + dayPortion).decl;
    final double noon = _midDay(baseJd + dayPortion);
    final double numerator = -_sinD(angle) - _sinD(decl) * _sinD(latitude);
    final double denominator = _cosD(decl) * _cosD(latitude);
    if (denominator.abs() < 1e-10) {
      return null;
    }
    final double cosH = numerator / denominator;
    if (!cosH.isFinite || cosH < -1.0 || cosH > 1.0) {
      return null;
    }
    final double hourAngle = _acosD(cosH) / 15.0;
    return noon + (isMorning ? -hourAngle : hourAngle);
  }

  static double _sunAngleTimeOrFallback(
    double baseJd,
    double refLatitude,
    double angle,
    double dayPortion, {
    required bool isMorning,
  }) {
    final exact = _sunAngleTimeOrNull(
      baseJd,
      refLatitude,
      angle,
      dayPortion,
      isMorning: isMorning,
    );
    if (exact != null) {
      return exact;
    }
    final noon = _midDay(baseJd + dayPortion);
    return noon + (isMorning ? -6.0 : 6.0);
  }

  static double? _asrTimeOrNull(
    double baseJd,
    double latitude,
    double dayPortion, {
    required double shadowFactor,
  }) {
    final double decl = _sunPosition(baseJd + dayPortion).decl;
    final double angle =
        -_atanD(1.0 / (shadowFactor + _tanD((latitude - decl).abs())));
    return _sunAngleTimeOrNull(
      baseJd,
      latitude,
      angle,
      dayPortion,
      isMorning: false,
    );
  }

  static double _fixAngle(double a) => a - 360.0 * (a / 360.0).floor();

  static double _fixHour(double h) => h - 24.0 * (h / 24.0).floor();

  static double _fixSignedHour(double h) {
    double v = h % 24.0;
    if (v > 12.0) {
      v -= 24.0;
    } else if (v < -12.0) {
      v += 24.0;
    }
    return v;
  }

  static double _degToRad(double d) => d * math.pi / 180.0;
  static double _radToDeg(double r) => r * 180.0 / math.pi;

  static double _sinD(double d) => math.sin(_degToRad(d));
  static double _cosD(double d) => math.cos(_degToRad(d));
  static double _tanD(double d) => math.tan(_degToRad(d));
  static double _asinD(double x) => _radToDeg(math.asin(x.clamp(-1.0, 1.0)));
  static double _acosD(double x) => _radToDeg(math.acos(x.clamp(-1.0, 1.0)));
  static double _atanD(double x) => _radToDeg(math.atan(x));
  static double _atan2D(double y, double x) => _radToDeg(math.atan2(y, x));
}
