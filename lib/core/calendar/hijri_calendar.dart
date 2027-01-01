/// تاريخ هجري بسيط ومحسوب محلياً بدون إنترنت (الحساب المدني الإسلامي)
/// مع دعم تعديل يدوي بين -2 و +2 يوم.
class HijriDate {
  const HijriDate({
    required this.year,
    required this.month,
    required this.day,
  });

  final int year;
  final int month;
  final int day;

  static const List<String> arabicMonths = <String>[
    'محرم',
    'صفر',
    'ربيع الأول',
    'ربيع الآخر',
    'جمادى الأولى',
    'جمادى الآخرة',
    'رجب',
    'شعبان',
    'رمضان',
    'شوال',
    'ذو القعدة',
    'ذو الحجة',
  ];

  String get monthNameAr {
    final idx = (month - 1).clamp(0, arabicMonths.length - 1);
    return arabicMonths[idx];
  }

  String formatAr() => '$day $monthNameAr $year هـ';

  @override
  bool operator ==(Object other) {
    return other is HijriDate &&
        other.year == year &&
        other.month == month &&
        other.day == day;
  }

  @override
  int get hashCode => Object.hash(year, month, day);
}

/// تحويل نقي بين الميلادي والهجري بدون مكتبات خارجية (خوارزمية Fliegel-Van Flandern المدنية).
abstract final class HijriCalendar {
  static const int minAdjustmentDays = -2;
  static const int maxAdjustmentDays = 2;

  static HijriDate fromGregorian(
    DateTime gregorian, {
    int adjustmentDays = 0,
  }) {
    final safeAdj = adjustmentDays.clamp(minAdjustmentDays, maxAdjustmentDays);
    final shifted = DateTime.utc(
      gregorian.year,
      gregorian.month,
      gregorian.day + safeAdj,
    );
    final jd = _gregorianToJulianDay(shifted.year, shifted.month, shifted.day);
    return _julianDayToHijri(jd);
  }

  static int _gregorianToJulianDay(int year, int month, int day) {
    int y = year;
    int m = month;
    if (m < 3) {
      y -= 1;
      m += 12;
    }
    final a = (y / 100).floor();
    final b = 2 - a + (a / 4).floor();
    return (365.25 * (y + 4716)).floor() +
        (30.6001 * (m + 1)).floor() +
        day +
        b -
        1524;
  }

  static HijriDate _julianDayToHijri(int jd) {
    int l = jd - 1948440 + 10632;
    final n = ((l - 1) / 10631).floor();
    l = l - 10631 * n + 354;
    final j = (((10985 - l) / 5316).floor()) *
            (((50 * l) / 17719).floor()) +
        ((l / 5670).floor()) * (((43 * l) / 15238).floor());
    l = l -
        (((30 - j) / 15).floor()) * (((17719 * j) / 50).floor()) -
        ((j / 16).floor()) * (((15238 * j) / 43).floor()) +
        29;
    final month = ((24 * l) / 709).floor();
    final day = l - ((709 * month) / 24).floor();
    final year = 30 * n + j - 30;
    return HijriDate(year: year, month: month, day: day);
  }
}
