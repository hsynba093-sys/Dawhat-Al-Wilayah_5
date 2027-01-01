import '../../l10n/app_localizations.dart';
import 'jafari_prayer_calculator.dart';

/// ترجمة موحدة لأسماء أوقات الصلاة بدل تكرار جملة switch في عدة ملفات.
String prayerTimeLabel(AppStrings l10n, PrayerTimeType type) {
  switch (type) {
    case PrayerTimeType.fajr:
      return l10n.prayerFajr;
    case PrayerTimeType.sunrise:
      return l10n.prayerSunrise;
    case PrayerTimeType.dhuhr:
      return l10n.prayerDhuhr;
    case PrayerTimeType.asr:
      return l10n.prayerAsr;
    case PrayerTimeType.maghrib:
      return l10n.prayerMaghrib;
    case PrayerTimeType.isha:
      return l10n.prayerIsha;
    case PrayerTimeType.midnight:
      return l10n.prayerMidnight;
  }
}
