import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dawhat_alwilayah/core/location/city_database.dart';
import 'package:dawhat_alwilayah/core/location/global_location_service.dart';
import 'package:dawhat_alwilayah/core/location/location_controller.dart';
import 'package:dawhat_alwilayah/core/prayer/jafari_prayer_calculator.dart';
import 'package:dawhat_alwilayah/core/prayer/timezone_helper.dart';
import 'package:dawhat_alwilayah/core/qibla/geo_bearing.dart';
import 'package:dawhat_alwilayah/features/home/banner_service.dart';
import 'package:dawhat_alwilayah/features/home/widgets/banner_card.dart';
import 'package:dawhat_alwilayah/features/prayer/prayer_controller.dart';
import 'package:dawhat_alwilayah/features/prayer/prayer_times_screen.dart';
import 'package:dawhat_alwilayah/features/tasbeeh/tasbeeh_controller.dart';
import 'package:dawhat_alwilayah/features/tasbeeh/tasbeeh_service.dart';
import 'package:dawhat_alwilayah/l10n/app_localizations.dart';
import 'package:dawhat_alwilayah/l10n/strings_ar.dart';
import 'package:dawhat_alwilayah/models/banner_item.dart';
import 'package:dawhat_alwilayah/models/city_location.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBannerService extends BannerService {
  const _FakeBannerService(this.items);

  final List<BannerItem> items;

  @override
  Future<List<BannerItem>> loadItems() async => items;
}

class _FakeLocationService extends GlobalLocationService {
  _FakeLocationService({required this.gpsResult});

  final GpsResult gpsResult;
  int gpsCalls = 0;

  @override
  Future<GpsResult> fetchGpsLocation({
    required String gpsLabel,
    Future<bool> Function()? onBeforeRequestPermission,
    bool Function()? isCancelled,
  }) async {
    gpsCalls += 1;
    if (gpsResult.status == GpsStatus.success && gpsResult.location != null) {
      await saveLocation(gpsResult.location!);
    }
    return gpsResult;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const sampleNajaf = CityLocation(
    id: 'test_najaf',
    name: 'النجف الأشرف',
    country: 'العراق',
    latitude: 32.0007,
    longitude: 44.3360,
    timezoneOffsetHours: 3.0,
    timeZoneId: 'Asia/Baghdad',
  );

  group('التسبيح', () {
    test('تسبيحة الزهراء عليها السلام تنتقل تلقائياً 34 ثم 33 ثم 33', () async {
      final controller = TasbeehController();
      await controller.load();

      expect(controller.mode, TasbeehMode.zahra);
      expect(controller.zahraPhaseIndex, 0);

      for (int i = 0; i < 33; i++) {
        final transitioned = await controller.increment();
        expect(transitioned, isFalse);
      }
      expect(controller.zahraCount, 33);
      expect(controller.zahraPhaseIndex, 0);

      // الضغطة 34 تنقل تلقائياً إلى الحمد لله
      final toPhase2 = await controller.increment();
      expect(toPhase2, isTrue);
      expect(controller.zahraPhaseIndex, 1);
      expect(controller.zahraPhaseCount, 0);

      for (int i = 0; i < 33; i++) {
        await controller.increment();
      }
      expect(controller.zahraPhaseIndex, 2);
      expect(controller.zahraCount, 67);

      for (int i = 0; i < 33; i++) {
        await controller.increment();
      }
      expect(controller.zahraCount, 100);
      expect(controller.isCurrentCompleted, isTrue);

      final reloaded = TasbeehController();
      await reloaded.load();
      expect(reloaded.zahraCount, 100);

      await reloaded.resetCurrent();
      expect(reloaded.zahraCount, 0);
    });

    test('الوضع المخصص يحفظ الذكر والعدد المطلوب', () async {
      final controller = TasbeehController();
      await controller.load();
      await controller.setMode(TasbeehMode.custom);
      await controller.updateCustom(phrase: 'ذكر تجريبي', target: 5);

      for (int i = 0; i < 5; i++) {
        await controller.increment();
      }
      expect(controller.customCount, 5);
      expect(controller.isCurrentCompleted, isTrue);

      final reloaded = TasbeehController();
      await reloaded.load();
      expect(reloaded.mode, TasbeehMode.custom);
      expect(reloaded.customPhrase, 'ذكر تجريبي');
      expect(reloaded.customTarget, 5);
      expect(reloaded.customCount, 5);
    });
  });

  group('أوقات الصلاة الجعفرية (ليفا، قم)', () {
    void expectOrderedTimes(DailyPrayerTimes times) {
      expect(
        times[PrayerTimeType.fajr].isBefore(times[PrayerTimeType.sunrise]),
        isTrue,
      );
      expect(
        times[PrayerTimeType.sunrise].isBefore(times[PrayerTimeType.dhuhr]),
        isTrue,
      );
      expect(
        times[PrayerTimeType.dhuhr].isBefore(times[PrayerTimeType.asr]),
        isTrue,
      );
      expect(
        times[PrayerTimeType.asr].isBefore(times[PrayerTimeType.maghrib]),
        isTrue,
      );
      expect(
        times[PrayerTimeType.maghrib].isBefore(times[PrayerTimeType.isha]),
        isTrue,
      );
      expect(
        times[PrayerTimeType.isha].isBefore(times[PrayerTimeType.midnight]),
        isTrue,
      );
    }

    test('الأوقات مرتبة منطقياً في نصفي الكرة الشمالي والجنوبي', () {
      // نصف الكرة الشمالي (النجف)
      final northWinter = JafariPrayerCalculator.calculate(
        date: DateTime(2026, 12, 29),
        latitude: sampleNajaf.latitude,
        longitude: sampleNajaf.longitude,
        timezoneOffsetHours: sampleNajaf.timezoneOffsetHours,
      );
      expectOrderedTimes(northWinter);

      // نصف الكرة الجنوبي (ملبورن صيفاً وشتاءً)
      final southSummer = JafariPrayerCalculator.calculate(
        date: DateTime(2026, 1, 15),
        latitude: -37.8136,
        longitude: 144.9631,
        timezoneOffsetHours: 11.0,
      );
      expectOrderedTimes(southSummer);
      expect(southSummer[PrayerTimeType.sunrise].hour, lessThan(8));

      final southWinter = JafariPrayerCalculator.calculate(
        date: DateTime(2026, 7, 15),
        latitude: -37.8136,
        longitude: 144.9631,
        timezoneOffsetHours: 10.0,
      );
      expectOrderedTimes(southWinter);
      expect(southWinter[PrayerTimeType.sunrise].hour, greaterThanOrEqualTo(7));
    });

    test('تعديل الدقائق يغيّر الوقت المطلوب بدقة', () {
      final base = JafariPrayerCalculator.calculate(
        date: DateTime(2026, 12, 29),
        latitude: sampleNajaf.latitude,
        longitude: sampleNajaf.longitude,
        timezoneOffsetHours: sampleNajaf.timezoneOffsetHours,
      );
      final adjusted = JafariPrayerCalculator.calculate(
        date: DateTime(2026, 12, 29),
        latitude: sampleNajaf.latitude,
        longitude: sampleNajaf.longitude,
        timezoneOffsetHours: sampleNajaf.timezoneOffsetHours,
        minuteAdjustments: const <PrayerTimeType, int>{
          PrayerTimeType.maghrib: 5,
          PrayerTimeType.fajr: -3,
        },
      );

      expect(
        adjusted[PrayerTimeType.maghrib]
            .difference(base[PrayerTimeType.maghrib])
            .inMinutes,
        5,
      );
      expect(
        adjusted[PrayerTimeType.fajr]
            .difference(base[PrayerTimeType.fajr])
            .inMinutes,
        -3,
      );
    });

    test('خطوط العرض المرتفعة والقطبية تُعالج بقاعدة واضحة بدون انهيار', () {
      // ستوكهولم في ذروة الصيف: الليل قصير جداً ولا تتحقق زاوية 16° للفجر
      final stockholmSummer = JafariPrayerCalculator.calculate(
        date: DateTime(2026, 6, 21),
        latitude: 59.3293,
        longitude: 18.0686,
        timezoneOffsetHours: 2.0,
      );
      expect(
        stockholmSummer.highLatitudeAdjustment,
        HighLatitudeAdjustment.seventhOfNight,
      );
      expectOrderedTimes(stockholmSummer);

      // ترومسو (الدائرة القطبية): شمس منتصف الليل صيفاً وليل قطبي شتاءً
      final tromsoSummer = JafariPrayerCalculator.calculate(
        date: DateTime(2026, 6, 21),
        latitude: 69.6492,
        longitude: 18.9553,
        timezoneOffsetHours: 2.0,
      );
      expect(
        tromsoSummer.highLatitudeAdjustment,
        HighLatitudeAdjustment.polarFallback,
      );
      expectOrderedTimes(tromsoSummer);

      final tromsoWinter = JafariPrayerCalculator.calculate(
        date: DateTime(2026, 12, 21),
        latitude: 69.6492,
        longitude: 18.9553,
        timezoneOffsetHours: 1.0,
      );
      expect(
        tromsoWinter.highLatitudeAdjustment,
        HighLatitudeAdjustment.polarFallback,
      );
      expectOrderedTimes(tromsoWinter);

      // القطب الجنوبي (-90°): لا انهيار ولا أوقات مقلوبة
      final southPole = JafariPrayerCalculator.calculate(
        date: DateTime(2026, 12, 21),
        latitude: -90.0,
        longitude: 0.0,
        timezoneOffsetHours: 0.0,
      );
      expect(
        southPole.highLatitudeAdjustment,
        HighLatitudeAdjustment.polarFallback,
      );
      expectOrderedTimes(southPole);
    });
  });

  group('القبلة وضريح الإمام الحسين عليه السلام', () {
    test('اتجاه القبلة من النجف (32.00, 44.32) حوالي 202 درجة', () {
      final bearing = GeoBearing.bearingDegrees(
        fromLat: 32.00,
        fromLon: 44.32,
        toLat: GeoBearing.kaabaLat,
        toLon: GeoBearing.kaabaLon,
      );
      expect(bearing, inInclusiveRange(200.0, 204.0));
    });

    test('اتجاه الكعبة من بغداد نحو الجنوب الغربي (قرابة 200°)', () {
      final bearing = GeoBearing.bearingDegrees(
        fromLat: 33.3152,
        fromLon: 44.3661,
        toLat: GeoBearing.kaabaLat,
        toLon: GeoBearing.kaabaLon,
      );
      expect(bearing, inInclusiveRange(190.0, 210.0));
    });

    test('اتجاه ضريح الإمام الحسين عليه السلام من النجف نحو الشمال الغربي', () {
      final bearing = GeoBearing.bearingDegrees(
        fromLat: 32.0007,
        fromLon: 44.3360,
        toLat: GeoBearing.imamHussainShrineLat,
        toLon: GeoBearing.imamHussainShrineLon,
      );
      expect(GeoBearing.imamHussainShrineLat, 32.6164);
      expect(GeoBearing.imamHussainShrineLon, 44.0324);
      expect(bearing, inInclusiveRange(325.0, 350.0));

      final distance = GeoBearing.distanceKm(
        fromLat: 32.0007,
        fromLon: 44.3360,
        toLat: GeoBearing.imamHussainShrineLat,
        toLon: GeoBearing.imamHussainShrineLon,
      );
      expect(distance, inInclusiveRange(65.0, 85.0));
    });
  });

  group('البنر', () {
    test('تحليل JSON المحلي يقرأ النص والقائل والمصدر', () {
      const jsonText = '''
      [
        {"id": "1", "text": "نص تجريبي", "author": "قائل", "source": "مصدر"}
      ]
      ''';
      final items = BannerService.parseJson(jsonText);
      expect(items.length, 1);
      expect(items.first.text, 'نص تجريبي');
      expect(items.first.author, 'قائل');
      expect(items.first.source, 'مصدر');
    });

    testWidgets('البنر يتبدل كل 10 ثوان ويتوقف عند اللمس',
        (WidgetTester tester) async {
      const fakeService = _FakeBannerService(<BannerItem>[
        BannerItem(id: '1', text: 'نص أول', author: 'قائل 1', source: 'مصدر 1'),
        BannerItem(id: '2', text: 'نص ثاني', author: 'قائل 2', source: 'مصدر 2'),
      ]);

      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: <LocalizationsDelegate<dynamic>>[
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: BannerCard(service: fakeService),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('نص أول'), findsOneWidget);

      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      expect(find.text('نص ثاني'), findsOneWidget);

      final secondText = find.text('نص ثاني');
      await tester.ensureVisible(secondText);
      await tester.tap(secondText);
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      expect(find.text('نص ثاني'), findsOneWidget);
      expect(find.text('متوقف'), findsOneWidget);
    });
  });

  group('الانحراف المغناطيسي ودقة البوصلة WMM', () {
    test('يحسب انحرافاً موجباً شرقاً في كربلاء وسالباً غرباً في نيويورك', () {
      final karbalaDec = GeoBearing.magneticDeclinationDegrees(
        latitude: 32.6164,
        longitude: 44.0324,
        date: DateTime(2026, 6, 1),
      );
      expect(karbalaDec, inInclusiveRange(3.5, 7.0));

      final newYorkDec = GeoBearing.magneticDeclinationDegrees(
        latitude: 40.7128,
        longitude: -74.0060,
        date: DateTime(2026, 6, 1),
      );
      expect(newYorkDec, inInclusiveRange(-15.5, -10.5));
    });

    test('تطبيق الانحراف يلف الزوايا حول 0 و360 ويقيّم دقة البوصلة', () {
      expect(
        GeoBearing.applyDeclination(
          magneticHeadingDeg: 358.0,
          declinationDeg: 5.0,
        ),
        closeTo(3.0, 0.001),
      );
      expect(
        GeoBearing.applyDeclination(
          magneticHeadingDeg: 2.0,
          declinationDeg: -5.0,
        ),
        closeTo(357.0, 0.001),
      );
      expect(
        GeoBearing.evaluateCompassAccuracy(
          measuredStrengthUt: 45.0,
          expectedStrengthUt: 46.0,
        ),
        CompassAccuracy.high,
      );
      expect(
        GeoBearing.evaluateCompassAccuracy(
          measuredStrengthUt: 35.0,
          expectedStrengthUt: 46.0,
        ),
        CompassAccuracy.medium,
      );
      expect(
        GeoBearing.evaluateCompassAccuracy(
          measuredStrengthUt: 120.0,
          expectedStrengthUt: 46.0,
        ),
        CompassAccuracy.low,
      );
      expect(
        GeoBearing.evaluateCompassAccuracy(measuredStrengthUt: 0.0),
        CompassAccuracy.unknown,
      );
    });
  });

  group('المناطق الزمنية والتوقيت الصيفي', () {
    test('يعالج فرق التوقيت الصيفي للندن وديترويت وملبورن وبغداد', () {
      final winter = DateTime(2026, 1, 15);
      final summer = DateTime(2026, 7, 15);

      expect(
        TimezoneHelper.offsetHoursForDate(
          timeZoneId: 'Europe/London',
          fallbackOffsetHours: 0.0,
          date: winter,
        ),
        closeTo(0.0, 0.001),
      );
      expect(
        TimezoneHelper.offsetHoursForDate(
          timeZoneId: 'Europe/London',
          fallbackOffsetHours: 0.0,
          date: summer,
        ),
        closeTo(1.0, 0.001),
      );
      expect(
        TimezoneHelper.offsetHoursForDate(
          timeZoneId: 'America/Detroit',
          fallbackOffsetHours: -5.0,
          date: winter,
        ),
        closeTo(-5.0, 0.001),
      );
      expect(
        TimezoneHelper.offsetHoursForDate(
          timeZoneId: 'America/Detroit',
          fallbackOffsetHours: -5.0,
          date: summer,
        ),
        closeTo(-4.0, 0.001),
      );
      expect(
        TimezoneHelper.offsetHoursForDate(
          timeZoneId: 'Australia/Melbourne',
          fallbackOffsetHours: 10.0,
          date: winter,
        ),
        closeTo(11.0, 0.001),
      );
      expect(
        TimezoneHelper.offsetHoursForDate(
          timeZoneId: 'Australia/Melbourne',
          fallbackOffsetHours: 10.0,
          date: summer,
        ),
        closeTo(10.0, 0.001),
      );
      expect(
        TimezoneHelper.offsetHoursForDate(
          timeZoneId: 'Asia/Baghdad',
          fallbackOffsetHours: 3.0,
          date: summer,
        ),
        closeTo(3.0, 0.001),
      );
    });

    test('أوقات صلاة لندن تراعي التوقيت الصيفي تلقائياً من الموقع المحفوظ',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'loc_name': 'لندن',
        'loc_country': 'بريطانيا',
        'loc_lat': 51.5074,
        'loc_lon': -0.1278,
        'loc_tz': 0.0,
        'loc_tz_id': 'Europe/London',
        'loc_is_gps': false,
      });

      final controller = PrayerController();
      await controller.load();
      expect(controller.location?.timeZoneId, 'Europe/London');

      final summerTimes = controller.timesForDate(DateTime(2026, 7, 1))!;
      expect(summerTimes[PrayerTimeType.dhuhr].hour, 13);

      final winterTimes = controller.timesForDate(DateTime(2026, 1, 1))!;
      expect(winterTimes[PrayerTimeType.dhuhr].hour, 12);
    });
  });

  group('نظام الموقع العالمي وعدم افتراض النجف', () {
    test('بدون موقع محفوظ تكون القيمة null وعند رفض الإذن تظهر رسالة عربية واضحة',
        () async {
      final fakeLocation = _FakeLocationService(
        gpsResult: const GpsResult(status: GpsStatus.permissionDenied),
      );
      final locController = LocationController(service: fakeLocation);
      final prayerController =
          PrayerController(locationController: locController);
      await prayerController.load();

      expect(prayerController.location, isNull);
      expect(prayerController.timesForDate(DateTime(2026, 6, 1)), isNull);

      final first = await locController.tryInitialGpsIfNeeded(
        gpsLabel: 'الموقع عبر GPS',
      );
      expect(first?.status, GpsStatus.permissionDenied);
      expect(fakeLocation.gpsCalls, 1);
      expect(locController.location, isNull);

      final second = await locController.tryInitialGpsIfNeeded(
        gpsLabel: 'الموقع عبر GPS',
      );
      expect(second, isNull);
      expect(fakeLocation.gpsCalls, 1);

      const strings = StringsAr();
      expect(
        GlobalLocationService.errorMessage(
          strings,
          GpsStatus.permissionDenied,
        ),
        strings.prayerGpsDenied,
      );
      expect(
        GlobalLocationService.errorMessage(
          strings,
          GpsStatus.permissionDeniedForever,
        ),
        strings.prayerGpsDeniedForever,
      );
      expect(
        GlobalLocationService.errorMessage(
          strings,
          GpsStatus.serviceDisabled,
        ),
        strings.prayerGpsDisabled,
      );
      expect(
        GlobalLocationService.errorMessage(strings, GpsStatus.weakSignal),
        strings.gpsWeakSignal,
      );
    });

    test('يحفظ عدة مواقع ويتحمل تلف JSON المحفوظ بدون انهيار', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'loc_saved_list': '{corrupt-json',
      });
      final locController = LocationController();
      await locController.load();
      expect(locController.savedLocations, isEmpty);

      const locA = CityLocation(
        id: 'city_a',
        name: 'مدينة أ',
        country: 'دولة أ',
        latitude: 33.3,
        longitude: 44.4,
        timezoneOffsetHours: 3.0,
        timeZoneId: 'Asia/Baghdad',
      );
      const locB = CityLocation(
        id: 'city_b',
        name: 'مدينة ب',
        country: 'دولة ب',
        latitude: 51.5,
        longitude: -0.1,
        timezoneOffsetHours: 0.0,
        timeZoneId: 'Europe/London',
      );

      await locController.selectLocation(locA);
      await locController.selectLocation(locB);
      expect(locController.savedLocations.length, 2);
      expect(locController.location?.stableId, 'city_b');

      final reloaded = LocationController();
      await reloaded.load();
      expect(reloaded.savedLocations.length, 2);
      expect(reloaded.location?.stableId, 'city_b');

      await reloaded.removeSavedLocation('city_b');
      expect(reloaded.location, isNull);
      expect(reloaded.savedLocations.length, 1);
    });

    testWidgets('شاشة أوقات الصلاة تطلب اختيار موقع عند عدم وجود موقع محفوظ',
        (WidgetTester tester) async {
      final locController = LocationController(
        service: _FakeLocationService(
          gpsResult: const GpsResult(status: GpsStatus.permissionDenied),
        ),
      );
      final controller = PrayerController(locationController: locController);
      await controller.load();

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: PrayerTimesScreen(controller: controller),
        ),
      );
      await tester.pump();

      expect(find.text('لم يتم تحديد موقع بعد'), findsOneWidget);
      expect(find.text('اختيار المدينة'), findsOneWidget);
      expect(find.text('تحديد بالـ GPS'), findsOneWidget);
    });
  });

  group('قاعدة مدن العالم والبحث بالعربي والإنكليزي', () {
    test('تفك الضغط وتبحث مع تجاهل التشكيل والهمزات وتتحمل التلف', () {
      const tsv = '''
#GEONAMES_CITIES_V1
@C\tIraq\tالعراق
@C\tUnited Kingdom\tالمملكة المتحدة
@Z\tAsia/Baghdad
@Z\tEurope/London
@D
بَغْدَاد\tBaghdad\t0\t333152\t443661\t0
لَنْدَن\tLondon\t1\t515074\t-1278\t1
bad_row_only_two_cols\tbroken
''';
      final gzBytes = Uint8List.fromList(gzip.encode(utf8.encode(tsv)));
      final index = CityDatabase.parseGzipBytes(gzBytes);
      expect(index.hasError, isFalse);
      expect(index.records.length, 2);

      // بحث عربي بدون تشكيل
      final arMatches = CityDatabase.searchRecords(index.records, 'بغداد');
      expect(arMatches.length, 1);
      expect(arMatches.first.nameEn, 'Baghdad');

      // بحث إنكليزي غير حساس لحالة الأحرف
      final enMatches = CityDatabase.searchRecords(index.records, 'london');
      expect(enMatches.length, 1);
      expect(enMatches.first.displayName, 'لَنْدَن');

      // بحث باسم الدولة مع تجاهل الهمزة
      final countryMatches = CityDatabase.searchRecords(index.records, 'العراق');
      expect(countryMatches.length, 1);

      // ملف تالف لا يسبب انهياراً
      final corrupt = CityDatabase.parseGzipBytes(
        Uint8List.fromList(<int>[1, 2, 3, 4]),
      );
      expect(corrupt.hasError, isTrue);
      expect(corrupt.isEmpty, isTrue);
    });

    test('ذكر رخصة GeoNames CC BY 4.0 موجود في نصوص حول التطبيق', () {
      const strings = StringsAr();
      expect(strings.aboutGeoNamesAttribution, contains('GeoNames'));
      expect(strings.aboutGeoNamesAttribution, contains('CC BY 4.0'));
    });

    test('حساب منتصف الليل الشرعي يحافظ على الدقة الفيزيائية ليلة التوقيت الصيفي',
        () {
      final standardNight = JafariPrayerCalculator.calculate(
        date: DateTime(2026, 3, 28),
        latitude: 51.5074,
        longitude: -0.1278,
        timezoneOffsetHours: 0.0,
        tomorrowTimezoneOffsetHours: 0.0,
      );
      final dstSpringNight = JafariPrayerCalculator.calculate(
        date: DateTime(2026, 3, 28),
        latitude: 51.5074,
        longitude: -0.1278,
        timezoneOffsetHours: 0.0,
        tomorrowTimezoneOffsetHours: 1.0,
      );
      final diffMinutes = dstSpringNight[PrayerTimeType.midnight]
          .difference(standardNight[PrayerTimeType.midnight])
          .inMinutes;
      // منتصف الليل الفيزيائي في لندن يوم 28 مارس (~23:13 GMT) يقع قبل تغيير الساعة (01:00 GMT)
      // لذا يجب ألا ينزاح +30 دقيقة بسبب اختلاف فرق توقيت فجر اليوم التالي.
      expect(diffMinutes, 0);
    });

    testWidgets('البنر يعرض عداداً مدمجاً عند وجود عدد كبير من العناصر',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final manyItems = List<BannerItem>.generate(
        50,
        (i) => BannerItem(
          id: 'item_$i',
          text: 'نص تجريبي $i',
          author: '',
          source: 'مصدر $i',
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: BannerCard(service: _FakeBannerService(manyItems)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 / 50'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
