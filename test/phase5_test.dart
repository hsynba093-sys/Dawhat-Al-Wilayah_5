import 'dart:convert';

import 'package:dawhat_alwilayah/core/calendar/hijri_calendar.dart';
import 'package:dawhat_alwilayah/core/prayer/jafari_prayer_calculator.dart';
import 'package:dawhat_alwilayah/core/theme/app_theme.dart';
import 'package:dawhat_alwilayah/features/backup/backup_service.dart';
import 'package:dawhat_alwilayah/features/calendar/hijri_calendar_service.dart';
import 'package:dawhat_alwilayah/features/khatmah/khatmah_service.dart';
import 'package:dawhat_alwilayah/features/notifications/prayer_notification_service.dart';
import 'package:dawhat_alwilayah/features/notifications/prayer_notification_settings.dart';
import 'package:dawhat_alwilayah/features/onboarding/onboarding_service.dart';
import 'package:dawhat_alwilayah/features/onboarding/welcome_screen.dart';
import 'package:dawhat_alwilayah/features/search/global_search_service.dart';
import 'package:dawhat_alwilayah/features/settings/settings_controller.dart';
import 'package:dawhat_alwilayah/features/settings/settings_screen.dart';
import 'package:dawhat_alwilayah/features/tracker/prayer_tracker_service.dart';
import 'package:dawhat_alwilayah/l10n/app_localizations.dart';
import 'package:dawhat_alwilayah/models/city_location.dart';
import 'package:dawhat_alwilayah/models/reader_entry.dart';
import 'package:dawhat_alwilayah/models/section_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrapRtl(Widget child) {
  return MaterialApp(
    locale: const Locale('ar'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: AppTheme.light(),
    home: child,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('إصلاح حساب العد التنازلي للمناطق البعيدة', () {
    test('nextPrayer يحسب الفرق الزمني بدقة بناءً على الوقت الحائطي للمدينة', () {
      final today = DailyPrayerTimes(
        date: DateTime(2025, 3, 29),
        times: <PrayerTimeType, DateTime>{
          PrayerTimeType.fajr: DateTime(2025, 3, 29, 5, 0),
          PrayerTimeType.sunrise: DateTime(2025, 3, 29, 6, 30),
          PrayerTimeType.dhuhr: DateTime(2025, 3, 29, 12, 15),
          PrayerTimeType.asr: DateTime(2025, 3, 29, 15, 30),
          PrayerTimeType.maghrib: DateTime(2025, 3, 29, 18, 45),
          PrayerTimeType.isha: DateTime(2025, 3, 29, 20, 0),
          PrayerTimeType.midnight: DateTime(2025, 3, 29, 23, 50),
        },
      );
      final tomorrow = DailyPrayerTimes(
        date: DateTime(2025, 3, 30),
        times: <PrayerTimeType, DateTime>{
          PrayerTimeType.fajr: DateTime(2025, 3, 30, 5, 10),
          PrayerTimeType.sunrise: DateTime(2025, 3, 30, 6, 40),
          PrayerTimeType.dhuhr: DateTime(2025, 3, 30, 12, 15),
          PrayerTimeType.asr: DateTime(2025, 3, 30, 15, 30),
          PrayerTimeType.maghrib: DateTime(2025, 3, 30, 18, 47),
          PrayerTimeType.isha: DateTime(2025, 3, 30, 20, 2),
          PrayerTimeType.midnight: DateTime(2025, 3, 30, 23, 55),
        },
      );

      final info = JafariPrayerCalculator.nextPrayer(
        now: DateTime(2025, 3, 29, 22, 10),
        today: today,
        tomorrow: tomorrow,
      );

      expect(info.type, PrayerTimeType.fajr);
      expect(info.isTomorrow, isTrue);
      expect(info.remaining, const Duration(hours: 7));
    });
  });

  group('تنبيهات الصلاة بدون إنترنت', () {
    test('حفظ واسترجاع إعدادات التنبيهات وتصحيح القيم الشاذة', () async {
      final settings = PrayerNotificationSettings(
        enabledMap: <PrayerTimeType, bool>{
          for (final t in PrayerTimeType.values)
            t: t == PrayerTimeType.fajr || t == PrayerTimeType.maghrib,
        },
        reminderMinutesBefore: 10,
      );
      await settings.save();

      final loaded = await PrayerNotificationSettings.load();
      expect(loaded.isEnabled(PrayerTimeType.fajr), isTrue);
      expect(loaded.isEnabled(PrayerTimeType.maghrib), isTrue);
      expect(loaded.isEnabled(PrayerTimeType.dhuhr), isFalse);
      expect(loaded.reminderMinutesBefore, 10);

      SharedPreferences.setMockInitialValues(<String, Object>{
        'notif_reminder_min': 999,
      });
      final sanitized = await PrayerNotificationSettings.load();
      expect(sanitized.reminderMinutesBefore, 0);
    });

    test('buildSchedulePlan يحترم التفعيل والتذكير والتوقيت الصيفي (لندن)', () {
      const london = CityLocation(
        id: 'london_test',
        name: 'لندن',
        country: 'المملكة المتحدة',
        latitude: 51.5072,
        longitude: -0.1276,
        timezoneOffsetHours: 0.0,
        timeZoneId: 'Europe/London',
      );

      // بدون أي تنبيه مفعّل تعود القائمة فارغة.
      final emptyPlan = PrayerNotificationService.buildSchedulePlan(
        location: london,
        settings: PrayerNotificationSettings.defaults,
        minuteAdjustments: const <PrayerTimeType, int>{},
        referenceNowUtc: DateTime.utc(2025, 7, 1, 0, 0),
        daysAhead: 2,
      );
      expect(emptyPlan, isEmpty);

      final enabledDhuhr = PrayerNotificationSettings(
        enabledMap: <PrayerTimeType, bool>{
          for (final t in PrayerTimeType.values) t: t == PrayerTimeType.dhuhr,
        },
        reminderMinutesBefore: 15,
      );

      final summerPlan = PrayerNotificationService.buildSchedulePlan(
        location: london,
        settings: enabledDhuhr,
        minuteAdjustments: const <PrayerTimeType, int>{},
        referenceNowUtc: DateTime.utc(2025, 7, 1, 0, 0),
        daysAhead: 2,
      );
      // يومان × (تنبيه وقت الصلاة + تنبيه تذكير مسبق) = 4 تنبيهات.
      expect(summerPlan.length, 4);
      final firstExact = summerPlan.firstWhere((e) => !e.isReminder);
      final firstReminder = summerPlan.firstWhere((e) => e.isReminder);
      expect(
        firstExact.scheduledUtc.difference(firstReminder.scheduledUtc),
        const Duration(minutes: 15),
      );
      // صيف لندن BST (UTC+1) -> الظهر يكون حول 12:04 UTC وليس 13:04 UTC.
      expect(firstExact.scheduledUtc.hour, 12);

      final winterPlan = PrayerNotificationService.buildSchedulePlan(
        location: london,
        settings: enabledDhuhr,
        minuteAdjustments: const <PrayerTimeType, int>{},
        referenceNowUtc: DateTime.utc(2025, 1, 15, 0, 0),
        daysAhead: 1,
      );
      final winterExact = winterPlan.firstWhere((e) => !e.isReminder);
      // شتاء لندن GMT (UTC+0) -> الظهر يكون حول 12:10 UTC.
      expect(winterExact.scheduledUtc.hour, 12);
      expect(winterExact.body, contains('12:'));
      expect(firstExact.body, contains('13:'));
    });
  });

  group('التقويم الهجري والمناسبات التجريبية', () {
    test('التعديل اليدوي (-2 إلى +2) وتقييد القيم الخارجية', () {
      final baseDate = DateTime(2025, 6, 15);
      final normal = HijriCalendar.fromGregorian(baseDate, adjustmentDays: 0);
      final plusTwo = HijriCalendar.fromGregorian(baseDate, adjustmentDays: 2);
      final clampedHigh =
          HijriCalendar.fromGregorian(baseDate, adjustmentDays: 10);
      final minusTwo =
          HijriCalendar.fromGregorian(baseDate, adjustmentDays: -2);
      final clampedLow =
          HijriCalendar.fromGregorian(baseDate, adjustmentDays: -9);

      expect(plusTwo, equals(clampedHigh));
      expect(minusTwo, equals(clampedLow));
      expect(normal.formatAr(), contains('هـ'));
      expect(plusTwo, isNot(equals(minusTwo)));
    });

    test('HijriCalendarService يقرأ ويصفّي المناسبات التجريبية ويرتبها', () {
      const sampleJson = '''
      [
        {"id": "e2", "month": 2, "day": 10, "title": "نص تجريبي 2", "note": "ملاحظة"},
        {"id": "bad", "month": 15, "day": 1, "title": "غير صالح"},
        {"id": "e1", "month": 1, "day": 5, "title": "نص تجريبي 1", "note": ""}
      ]
      ''';
      final events = HijriCalendarService.parseEventsJson(sampleJson);
      expect(events.length, 2);
      expect(events.first.id, 'e1');
      expect(events.last.id, 'e2');
      expect(HijriCalendarService.parseEventsJson('invalid{'), isEmpty);
    });
  });

  group('متابعة الصلوات اليومية والقضاء', () {
    test('يحسب الإحصائية لآخر 7 و30 يوماً ويتعامل مع JSON التالف', () async {
      final today = DateTime(2025, 5, 10);
      final yesterday = DateTime(2025, 5, 9);
      final state = PrayerTrackerState(
        dailyLog: <String, Set<TrackedPrayer>>{
          PrayerTrackerState.dateKey(today): <TrackedPrayer>{
            TrackedPrayer.fajr,
            TrackedPrayer.dhuhr,
            TrackedPrayer.maghrib,
          },
          PrayerTrackerState.dateKey(yesterday): <TrackedPrayer>{
            TrackedPrayer.fajr,
            TrackedPrayer.asr,
          },
        },
        qadaCounts: const <TrackedPrayer, int>{
          TrackedPrayer.fajr: 2,
          TrackedPrayer.dhuhr: 1,
          TrackedPrayer.asr: 0,
          TrackedPrayer.maghrib: 0,
          TrackedPrayer.isha: 3,
        },
      );

      const service = PrayerTrackerService();
      await service.save(state);
      final loaded = await service.load();

      expect(loaded.isCompleted(today, TrackedPrayer.fajr), isTrue);
      expect(loaded.isCompleted(today, TrackedPrayer.isha), isFalse);
      expect(loaded.totalQada, 6);
      expect(loaded.summaryForDays(today, 7).completed, 5);
      expect(loaded.summaryForDays(today, 7).possible, 35);
      expect(loaded.summaryForDays(today, 30).possible, 150);

      expect(PrayerTrackerService.parseDailyLog('{broken'), isEmpty);
      expect(PrayerTrackerService.parseQadaCounts('{"fajr": -5, "dhuhr": 4}')[TrackedPrayer.fajr], 0);
      expect(PrayerTrackerService.parseQadaCounts('{"fajr": -5, "dhuhr": 4}')[TrackedPrayer.dhuhr], 4);
    });
  });

  group('تقدم الختمة', () {
    test('يحفظ الأجزاء المكتملة ويحسب النسبة المئوية بدقة', () async {
      const service = KhatmahService();
      await service.save(
        const KhatmahState(completedParts: <int>{1, 2, 3}, targetDays: 30),
      );
      final loaded = await service.load();
      expect(loaded.completedCount, 3);
      expect(loaded.percent, 10);
      expect(loaded.isCompleted, isFalse);
    });
  });

  group('البحث الشامل والمفضلة الموحدة', () {
    test('يبحث بتجاهل التشكيل والهمزات ويفصل المفضلة الموحدة', () {
      final items = <GlobalSearchResult>[
        GlobalSearchResult(
          kind: SearchResultKind.reader,
          id: 'duas:d1',
          title: 'دُعَاءُ الأَمَل',
          subtitle: 'مصدر تجريبي',
          isFavorite: true,
          sectionId: AppSectionId.duas,
          entry: ReaderEntry(
            id: 'd1',
            title: 'دُعَاءُ الأَمَل',
            text: 'نص تجريبي',
            source: 'مصدر تجريبي',
          ),
        ),
        const GlobalSearchResult(
          kind: SearchResultKind.hijriEvent,
          id: 'event:1',
          title: 'مناسبة تجريبية',
          subtitle: 'نص تجريبي',
          isFavorite: false,
        ),
      ];

      final byQuery = GlobalSearchService.filterResults(
        items,
        query: 'دعاء الامل',
      );
      expect(byQuery.length, 1);
      expect(byQuery.first.id, 'duas:d1');

      final favsOnly = GlobalSearchService.filterResults(
        items,
        favoritesOnly: true,
      );
      expect(favsOnly.length, 1);
      expect(favsOnly.first.id, 'duas:d1');
    });
  });

  group('النسخ الاحتياطي والتحقق الصارم', () {
    test('يقبل النسخة الصالحة ويزيل المفاتيح الغريبة ويرفض الملفات التالفة', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'theme_mode': 'dark',
        'khatmah_completed_parts': <String>['1', '5'],
        'foreign_key': 'ignore_me',
      });
      const service = BackupService();
      final jsonStr = await service.buildBackupJson();
      final valid = BackupService.validateJson(jsonStr);

      expect(valid.isValid, isTrue);
      expect(valid.data['theme_mode'], 'dark');
      expect(valid.data.containsKey('foreign_key'), isFalse);

      // رفض معرف تطبيق خاطئ أو إصدار غير مدعوم أو نوع غير صالح.
      expect(
        BackupService.validateJson(
          jsonEncode(<String, dynamic>{
            'app': 'other_app',
            'version': 1,
            'data': <String, dynamic>{},
          }),
        ).isValid,
        isFalse,
      );
      expect(
        BackupService.validateJson(
          jsonEncode(<String, dynamic>{
            'app': BackupService.appTag,
            'version': 99,
            'data': <String, dynamic>{},
          }),
        ).isValid,
        isFalse,
      );
      expect(
        BackupService.validateJson(
          jsonEncode(<String, dynamic>{
            'app': BackupService.appTag,
            'version': 1,
            'data': <String, dynamic>{
              'theme_mode': <String, dynamic>{'nested': true},
            },
          }),
        ).isValid,
        isFalse,
      );
      expect(BackupService.validateJson('').isValid, isFalse);

      // تحويل القيم الصحيحة إلى double للمفاتيح العشرية عند الاستيراد.
      final coerced = BackupService.validateJson(
        jsonEncode(<String, dynamic>{
          'app': BackupService.appTag,
          'version': 1,
          'data': <String, dynamic>{
            'font_scale': 1,
            'loc_lat': 32,
            'reader_last_offset_quran': 0,
            'hijri_adjustment_days': 1,
          },
        }),
      );
      expect(coerced.isValid, isTrue);
      expect(coerced.data['font_scale'], isA<double>());
      expect(coerced.data['loc_lat'], isA<double>());
      expect(coerced.data['reader_last_offset_quran'], isA<double>());
      expect(coerced.data['hijri_adjustment_days'], isA<int>());
    });
  });

  group('شاشة الترحيب والإعدادات', () {
    testWidgets('زر تخطي يحفظ حالة المشاهدة وينتقل للشاشة الرئيسية',
        (WidgetTester tester) async {
      final settings = SettingsController();
      await settings.load();
      const onboarding = OnboardingService();

      await tester.pumpWidget(
        _wrapRtl(
          WelcomeScreen(
            settingsController: settings,
            service: onboarding,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final skipButton = find.text('تخطي');
      await tester.ensureVisible(skipButton);
      await tester.tap(skipButton);
      await tester.pumpAndSettle();

      expect(await onboarding.hasSeenWelcome(), isTrue);
      expect(find.text('دوحة الولاية'), findsOneWidget);
    });

    testWidgets('شاشة الإعدادات تعرض أزرار التنبيهات والنسخ الاحتياطي والترحيب',
        (WidgetTester tester) async {
      final settings = SettingsController();
      await settings.load();

      await tester.pumpWidget(_wrapRtl(SettingsScreen(controller: settings)));
      await tester.pumpAndSettle();

      final exportBtn = find.text('تصدير ملف');
      await tester.scrollUntilVisible(
        exportBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(exportBtn);
      expect(exportBtn, findsOneWidget);
      expect(find.text('استيراد ملف'), findsOneWidget);
      expect(find.text('تنبيهات الصلاة'), findsWidgets);

      final replayBtn = find.text('عرض شاشة الترحيب');
      await tester.scrollUntilVisible(
        replayBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(replayBtn);
      expect(replayBtn, findsOneWidget);
    });
  });
}
