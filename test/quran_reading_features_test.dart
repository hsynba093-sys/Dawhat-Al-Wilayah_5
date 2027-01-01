import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dawhat_alwilayah/core/text/arabic_normalizer.dart';
import 'package:dawhat_alwilayah/core/theme/app_theme.dart';
import 'package:dawhat_alwilayah/features/backup/backup_service.dart';
import 'package:dawhat_alwilayah/features/khatmah/khatmah_screen.dart';
import 'package:dawhat_alwilayah/features/khatmah/khatmah_service.dart';
import 'package:dawhat_alwilayah/features/quran/highlighted_quran_text.dart';
import 'package:dawhat_alwilayah/features/quran/quran_ayah_image_service.dart';
import 'package:dawhat_alwilayah/features/quran/quran_metadata.dart';
import 'package:dawhat_alwilayah/features/quran/quran_models.dart';
import 'package:dawhat_alwilayah/features/quran/quran_reading_service.dart';
import 'package:dawhat_alwilayah/features/quran/quran_service.dart';
import 'package:dawhat_alwilayah/features/quran/quran_surah_detail_screen.dart';
import 'package:dawhat_alwilayah/features/quran/quran_surah_list_screen.dart';
import 'package:dawhat_alwilayah/features/quran/quran_wird_stats_screen.dart';
import 'package:dawhat_alwilayah/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeQuranService extends QuranService {
  const _FakeQuranService(this.document);

  final QuranDocument document;

  @override
  Future<QuranDocument> loadDocument({bool useCache = true}) async => document;
}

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

QuranDocument _loadRealQuranDocument() {
  final xml = File(QuranMetadata.assetPath).readAsStringSync();
  final raw = File(QuranService.assetPath).readAsStringSync();
  final metadata = QuranMetadata.parseTanzilXml(xml);
  return QuranService.parseTanzilText(raw, metadata: metadata);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    QuranService.clearCache();
  });

  group('تقسيم الصفحات من quran-data.xml (604 صفحة / 6236 آية)', () {
    test('يغطي ayahsOnPage جميع الـ 6236 آية دون نقص أو تكرار', () {
      final doc = _loadRealQuranDocument();
      expect(doc.metadata.pageStarts.length, 604);

      final page1 = doc.ayahsOnPage(1);
      expect(page1.length, 7);
      expect(page1.first.surahNumber, 1);
      expect(page1.first.ayahNumber, 1);
      expect(page1.last.surahNumber, 1);
      expect(page1.last.ayahNumber, 7);

      final seenKeys = <String>{};
      int total = 0;
      for (int p = 1; p <= 604; p++) {
        final ayahs = doc.ayahsOnPage(p);
        expect(ayahs, isNotEmpty, reason: 'الصفحة $p لا يجب أن تكون فارغة');
        for (final a in ayahs) {
          expect(
            seenKeys.add(a.refKey),
            isTrue,
            reason: 'الآية ${a.refKey} تكررت في الصفحة $p',
          );
          total += 1;
        }
      }
      expect(total, 6236);
      expect(doc.ayahsOnPage(0), isEmpty);
      expect(doc.ayahsOnPage(605), isEmpty);
    });
  });

  group('خدمة تفضيلات القراءة والملاحظات والورد اليومي والإحصائيات', () {
    test('حفظ واسترجاع تفضيلات القراءة والملاحظات الشخصية وإعدادات الورد',
        () async {
      const service = QuranReadingService();

      const customPrefs = QuranReadingPreferences(
        mode: QuranReadingMode.continuousPages,
        background: QuranReadingBackground.sepia,
        lineHeightPercent: 250,
        autoScrollSpeed: 65,
      );
      await service.savePreferences(customPrefs);
      final loadedPrefs = await service.loadPreferences();
      expect(loadedPrefs.mode, QuranReadingMode.continuousPages);
      expect(loadedPrefs.background, QuranReadingBackground.sepia);
      expect(loadedPrefs.lineHeightPercent, 250);
      expect(loadedPrefs.lineHeight, 2.5);
      expect(loadedPrefs.autoScrollSpeed, 65);

      // حفظ وتحديث وحذف ملاحظة شخصية على آية
      await service.saveNote('1:1', '  ملاحظة شخصية تجريبية  ');
      var notes = await service.loadNotes();
      expect(notes['1:1'], 'ملاحظة شخصية تجريبية');

      await service.saveNote('1:1', '');
      notes = await service.loadNotes();
      expect(notes.containsKey('1:1'), isFalse);

      // إعدادات الورد اليومي (بدون استدعاء إشعارات المنصة في الاختبار)
      const wird = QuranWirdSettings(
        dailyGoalPages: 4,
        reminderEnabled: true,
        reminderHour: 21,
        reminderMinute: 30,
      );
      await service.saveWirdSettings(wird, rescheduleNotification: false);
      final loadedWird = await service.loadWirdSettings();
      expect(loadedWird.dailyGoalPages, 4);
      expect(loadedWird.reminderEnabled, isTrue);
      expect(loadedWird.reminderHour, 21);
      expect(loadedWird.reminderMinute, 30);

      // جميع مفاتيح التخزين مشمولة تلقائياً في النسخ الاحتياطي
      final prefs = await SharedPreferences.getInstance();
      final quranKeys = prefs.getKeys().where((k) => k.startsWith('reader_quran_'));
      expect(quranKeys, isNotEmpty);
      for (final key in quranKeys) {
        expect(
          BackupService.isAllowedKey(key),
          isTrue,
          reason: 'المفتاح $key يجب أن يكون مشمولاً في BackupService',
        );
      }
    });

    test('حساب إحصائيات القراءة وأيام المتابعة المتتالية ومنع تكرار الصفحات',
        () {
      final day1 = DateTime(2026, 5, 10, 9, 0);
      final day2 = DateTime(2026, 5, 11, 20, 0);

      var stats = QuranReadingStats.empty;
      stats = stats.recordSession(
        now: day1,
        elapsedSeconds: 120,
        pages: <int>[1, 2, 2, 999], // 2 مكررة و999 غير صالحة
      );
      stats = stats.recordSession(
        now: day2,
        elapsedSeconds: 180,
        pages: <int>[3, 4],
      );

      expect(stats.pagesReadOn(day1), 2);
      expect(stats.pagesReadOn(day2), 2);
      expect(stats.totalPagesRead, 4);
      expect(stats.totalSeconds, 300);
      expect(stats.streakDays(day2), 2);
      expect(stats.goalProgressFor(day2, 4), 0.5);

      // استرجاع JSON سليم وتجاهل JSON تالف
      final restored = QuranReadingStats.fromJson(
        '{"totalSeconds":300,"dailyPages":{"2026-05-11":[3,4]},"dailySeconds":{"2026-05-11":180}}',
      );
      expect(restored.totalSeconds, 300);
      expect(restored.pagesReadOn(day2), 2);
      expect(QuranReadingStats.fromJson('{broken').totalSeconds, 0);
    });

    test('حساب dailyAyahs بدون تكرار الآية نفسها عبر الجلسات وبعد الحفظ والاسترجاع',
        () {
      final day1 = DateTime(2026, 5, 10, 9, 0);
      final day2 = DateTime(2026, 5, 11, 20, 0);

      var stats = QuranReadingStats.empty;
      // نفس الآية 1:1 مكررة داخل الجلسة مع مراجع غير صالحة
      stats = stats.recordSession(
        now: day1,
        ayahRefs: <String>['1:1', '1:2', '1:1', 'invalid', '0:1', '115:1', '1:999'],
      );
      expect(stats.ayahsReadOn(day1), 2);

      // جلسة أخرى في اليوم نفسه تتضمن 1:2 (يجب ألا تُحسب مرتين) و1:3
      stats = stats.recordSession(
        now: day1,
        ayahRefs: <String>['1:2', '1:3'],
      );
      expect(stats.ayahsReadOn(day1), 3);

      // التحقق من بقاء إزالة التكرار بعد الحفظ والاسترجاع عبر JSON
      final restored = QuranReadingStats.fromJson(jsonEncode(stats.toJson()));
      final afterReopen = restored.recordSession(
        now: day1,
        ayahRefs: <String>['1:1', '1:2', '1:3'],
      );
      expect(afterReopen.ayahsReadOn(day1), 3);

      // قراءة الآية نفسها في يوم آخر تُحسب لليوم الجديد بشكل مستقل
      final nextDay = afterReopen.recordSession(
        now: day2,
        ayahRefs: <String>['1:1', '2:1'],
      );
      expect(nextDay.ayahsReadOn(day1), 3);
      expect(nextDay.ayahsReadOn(day2), 2);
      expect(nextDay.totalAyahsRead, 5);
    });
  });

  group('واجهات ميزات القراءة (الأوضاع، الخلفية الورقية، الملاحظة، التمرير، الورد)', () {
    testWidgets('التبديل إلى الصفحات المتصلة، الخلفية الورقية، تباعد الأسطر، وإضافة ملاحظة',
        (WidgetTester tester) async {
      final doc = _loadRealQuranDocument();
      final fatiha = doc.findByNumber(1)!;
      final fakeService = _FakeQuranService(doc);

      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            surah: fatiha,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // إضافة ملاحظة شخصية على الآية الأولى
      final noteBtn = find.byTooltip('ملاحظة شخصية').first;
      await tester.ensureVisible(noteBtn);
      await tester.pumpAndSettle();
      await tester.tap(noteBtn);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        ),
        'ملاحظتي الخاصة',
      );
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(find.text('ملاحظتي الخاصة'), findsOneWidget);
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold)))
          .clearSnackBars();
      await tester.pumpAndSettle();

      // فتح إعدادات القراءة: اختيار الخلفية الورقية ووضع الصفحات المتصلة
      await tester.tap(find.byTooltip('إعدادات القراءة'));
      await tester.pumpAndSettle();

      final sepiaChip = find.text('ورقي');
      await tester.ensureVisible(sepiaChip);
      await tester.pumpAndSettle();
      await tester.tap(sepiaChip);
      await tester.pumpAndSettle();

      final continuousChip = find.text('صفحات متصلة');
      await tester.ensureVisible(continuousChip);
      await tester.pumpAndSettle();
      await tester.tap(continuousChip);
      await tester.pumpAndSettle();

      // إغلاق الورقة السفلية بالرجوع
      Navigator.of(tester.element(find.text('إعدادات القراءة'))).pop();
      await tester.pumpAndSettle();

      // التحقق من عرض صفحة 1 في وضع الصفحات المتصلة
      expect(find.textContaining('صفحة 1'), findsWidgets);

      // التحقق من الخلفية الورقية (#F4ECD8)
      final scaffoldCtx = tester.element(find.byType(Scaffold));
      expect(
        Theme.of(scaffoldCtx).scaffoldBackgroundColor,
        const Color(0xFFF4ECD8),
      );

      // التحقق من تشغيل التمرير التلقائي وإيقافه بأمان
      await tester.tap(find.byTooltip('إعدادات القراءة'));
      await tester.pumpAndSettle();
      final startAutoScrollBtn = find.text('تشغيل التمرير التلقائي');
      await tester.ensureVisible(startAutoScrollBtn);
      await tester.pumpAndSettle();
      await tester.tap(startAutoScrollBtn);
      // ننتظر انتهاء حركة إغلاق الورقة السفلية دون انتظار لا نهائي للمؤقت الدوري.
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byTooltip('إيقاف مؤقت'), findsOneWidget);

      await tester.tap(find.byTooltip('إيقاف مؤقت'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('تشغيل التمرير التلقائي'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });

    testWidgets('شاشة الورد اليومي والإحصائيات تعرض التقدم وتعديل الهدف',
        (WidgetTester tester) async {
      const readingService = QuranReadingService();
      await readingService.recordSession(
        elapsedSeconds: 180,
        pages: <int>[1, 2],
      );
      await readingService.saveNote('1:1', 'تدوين');

      await tester.pumpWidget(
        _wrapRtl(
          const QuranWirdStatsScreen(
            readingService: readingService,
            rescheduleNotification: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('الورد اليومي'), findsOneWidget);
      expect(find.text('2 / 2'), findsOneWidget);
      expect(find.text('إحصائيات القراءة'), findsOneWidget);
      expect(find.text('3 د'), findsOneWidget);

      // زيادة الهدف اليومي من 2 إلى 3
      final addGoalBtn = find.byIcon(Icons.add_circle_outline_rounded);
      await tester.ensureVisible(addGoalBtn);
      await tester.pumpAndSettle();
      await tester.tap(addGoalBtn);
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);

      // تفعيل التذكير اليومي الاختياري يظهر زر وقت التذكير
      final reminderSwitch = find.byType(SwitchListTile);
      await tester.ensureVisible(reminderSwitch);
      await tester.pumpAndSettle();
      await tester.tap(reminderSwitch);
      await tester.pumpAndSettle();
      expect(find.textContaining('وقت التذكير'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('في وضع الصفحات المتصلة: الضغط على الآية يفتح نافذة الملاحظة (إضافة/تعديل/حذف) وتُمرّر الآيات دون تكرار',
        (WidgetTester tester) async {
      final doc = _loadRealQuranDocument();
      final fatiha = doc.findByNumber(1)!;
      final fakeService = _FakeQuranService(doc);
      const readingService = QuranReadingService();

      await readingService.savePreferences(
        const QuranReadingPreferences(mode: QuranReadingMode.continuousPages),
      );

      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            surah: fatiha,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
            readingService: readingService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // العثور على كتلة نص الآيات في وضع الصفحات المتصلة
      TextSpan firstAyahSpan() {
        final richText = tester.widget<Text>(
          find.byWidgetPredicate((w) => w is Text && w.textSpan != null).first,
        );
        final root = richText.textSpan! as TextSpan;
        return root.children!.first as TextSpan;
      }

      bool pageHasNoteDot() {
        final richText = tester.widget<Text>(
          find.byWidgetPredicate((w) => w is Text && w.textSpan != null).first,
        );
        return richText.textSpan!.toPlainText().contains('﴿1•﴾');
      }

      // 1) إضافة ملاحظة بالضغط على الآية الأولى
      final addRecognizer = firstAyahSpan().recognizer! as TapGestureRecognizer;
      addRecognizer.onTap!();
      await tester.pumpAndSettle();
      expect(find.text('ملاحظة شخصية (الفاتحة: 1)'), findsOneWidget);

      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        ),
        'ملاحظة من الوضع المتصل',
      );
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(pageHasNoteDot(), isTrue);
      expect((await readingService.loadNotes())['1:1'], 'ملاحظة من الوضع المتصل');

      // 2) تعديل الملاحظة بنفس النافذة
      final editRecognizer = firstAyahSpan().recognizer! as TapGestureRecognizer;
      editRecognizer.onTap!();
      await tester.pumpAndSettle();
      expect(find.text('ملاحظة شخصية (الفاتحة: 1)'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        ),
        'ملاحظة معدلة',
      );
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect((await readingService.loadNotes())['1:1'], 'ملاحظة معدلة');

      // 3) حذف الملاحظة بنفس النافذة
      final delRecognizer = firstAyahSpan().recognizer! as TapGestureRecognizer;
      delRecognizer.onTap!();
      await tester.pumpAndSettle();
      await tester.tap(find.text('حذف'));
      await tester.pumpAndSettle();
      expect(pageHasNoteDot(), isFalse);
      expect((await readingService.loadNotes()).containsKey('1:1'), isFalse);

      // البقاء على الصفحة 5 ثوانٍ على الأقل حتى تُحتسب فعلياً ضمن الإحصائيات
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();

      // إغلاق الشاشة لتفريغ إحصائيات الجلسة الأولى
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final statsAfterFirst = await readingService.loadStats();
      final firstCount = statsAfterFirst.ayahsReadOn(DateTime.now());
      expect(firstCount, greaterThanOrEqualTo(7));

      // إعادة فتح السورة نفسها في اليوم نفسه لا يضاعف عداد dailyAyahs
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            surah: fatiha,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
            readingService: readingService,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      final statsAfterSecond = await readingService.loadStats();
      expect(statsAfterSecond.ayahsReadOn(DateTime.now()), firstCount);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'لا تُحسب الصفحة أو الآية بمجرد البناء أو التمرير السريع قبل 5 ثوانٍ من الظهور الفعلي',
        (WidgetTester tester) async {
      final doc = _loadRealQuranDocument();
      final fatiha = doc.findByNumber(1)!;
      final baqarah = doc.findByNumber(2)!;
      final fakeService = _FakeQuranService(doc);
      const readingService = QuranReadingService();

      // 1) وضع آية آية: بقاء أقل من 5 ثوانٍ مع تمرير سريع لا يحسب أي صفحة أو آية
      await readingService.savePreferences(
        const QuranReadingPreferences(mode: QuranReadingMode.ayahByAyah),
      );
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            surah: baqarah,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
            readingService: readingService,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));

      final ayahScrollable = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byWidgetPredicate((w) => w is ScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      final ayahMax = ayahScrollable.position.maxScrollExtent;
      for (final frac in <double>[0.15, 0.35, 0.6, 0.85, 1.0]) {
        ayahScrollable.position.jumpTo(ayahMax * frac);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      final statsAfterAyahFastScroll = await readingService.loadStats();
      expect(statsAfterAyahFastScroll.totalPagesRead, 0);
      expect(statsAfterAyahFastScroll.ayahsReadOn(DateTime.now()), 0);
      expect(statsAfterAyahFastScroll.completedSurahs, isEmpty);

      // 2) وضع الصفحات المتصلة: بقاء أقل من 5 ثوانٍ مع تمرير سريع لا يحسب شيئاً
      await readingService.savePreferences(
        const QuranReadingPreferences(mode: QuranReadingMode.continuousPages),
      );
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            surah: fatiha,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
            readingService: readingService,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));

      final pageScrollable = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byWidgetPredicate((w) => w is ScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      final pageMax = pageScrollable.position.maxScrollExtent;
      for (final frac in <double>[0.05, 0.12, 0.2, 0.3]) {
        pageScrollable.position.jumpTo(pageMax * frac);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      final statsAfterPageFastScroll = await readingService.loadStats();
      expect(statsAfterPageFastScroll.totalPagesRead, 0);
      expect(statsAfterPageFastScroll.ayahsReadOn(DateTime.now()), 0);
      expect(statsAfterPageFastScroll.completedSurahs, isEmpty);

      // 3) البقاء فعلياً 5 ثوانٍ على الصفحة الأولى يحتسبها وآياتها ويكمل الفاتحة فقط
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            surah: fatiha,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
            readingService: readingService,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      final statsAfterDwell = await readingService.loadStats();
      final today = DateTime.now();
      expect(statsAfterDwell.pagesReadOn(today), greaterThanOrEqualTo(1));
      expect(statsAfterDwell.pagesReadOn(today), lessThanOrEqualTo(4));
      expect(statsAfterDwell.ayahsReadOn(today), greaterThanOrEqualTo(7));
      expect(statsAfterDwell.completedSurahs, <int>{1});
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'في وضع الصفحات المتصلة: فتح السور 1 و2 و36 و114 يهبط مباشرة على عنوان السورة حتى لو وسط الصفحة',
        (WidgetTester tester) async {
      final doc = _loadRealQuranDocument();
      final fakeService = _FakeQuranService(doc);
      const readingService = QuranReadingService();
      await readingService.savePreferences(
        const QuranReadingPreferences(mode: QuranReadingMode.continuousPages),
      );

      for (final surahNumber in <int>[1, 2, 36, 114]) {
        final surah = doc.findByNumber(surahNumber)!;
        final expectedPage = doc.metadata.pageForAyah(surahNumber, 1)!;

        await tester.pumpWidget(
          _wrapRtl(
            QuranSurahDetailScreen(
              key: ValueKey<String>('continuous_open_$surahNumber'),
              surah: surah,
              initialFavorite: false,
              allSurahs: doc.surahs,
              metadata: doc.metadata,
              service: fakeService,
              readingService: readingService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final scrollViewFinder = find.byWidgetPredicate((w) => w is ScrollView);
        expect(scrollViewFinder, findsOneWidget);
        final viewportBox =
            tester.renderObject<RenderBox>(scrollViewFinder);
        final viewportHeight = viewportBox.size.height;

        final headingFinder = find.descendant(
          of: scrollViewFinder,
          matching: find.text(
            QuranService.formatSurahHeadingForFont(surah.number, surah.name),
          ),
        );
        expect(
          headingFinder,
          findsOneWidget,
          reason: 'عنوان سورة $surahNumber (صفحة $expectedPage) يجب أن يكون ظاهراً',
        );

        final headingBox = tester.renderObject<RenderBox>(headingFinder);
        final top =
            headingBox.localToGlobal(Offset.zero, ancestor: viewportBox).dy;
        final bottom = top + headingBox.size.height;
        expect(
          top,
          greaterThanOrEqualTo(-2.0),
          reason: 'عنوان سورة $surahNumber مقصوص من الأعلى ($top)',
        );
        expect(
          bottom,
          lessThanOrEqualTo(viewportHeight + 2.0),
          reason: 'عنوان سورة $surahNumber خارج الشاشة من الأسفل ($bottom)',
        );
        if (surahNumber != 114) {
          expect(
            top,
            lessThan(viewportHeight * 0.4),
            reason:
                'عنوان سورة $surahNumber يجب أن يظهر قرب أعلى الشاشة (top=$top)',
          );
        }
        expect(find.textContaining('صفحة $expectedPage'), findsWidgets);
        expect(tester.takeException(), isNull);
      }
    });

    test('فصل البسملة وتنسيق نسخ الآية والسورة بالأرقام العربية (1 و2 و9 و95 و97)', () {
      final doc = _loadRealQuranDocument();

      // الفاتحة (1): البسملة تبقى آية 1 ولا تتكرر
      final fatiha = doc.findByNumber(1)!;
      final fatihaCopy = QuranService.formatSurahForShare(fatiha);
      final fatihaLines = fatihaCopy.split('\n');
      expect(fatihaLines.first, 'الفاتحة');
      expect(fatihaLines[1], '${QuranService.basmalaText} ﴿١﴾');
      expect(fatihaLines[2], endsWith(' ﴿٢﴾'));
      expect(
        QuranService.formatAyahForShare(fatiha, fatiha.ayahs.first),
        '${QuranService.basmalaText} ﴿١﴾\nالفاتحة',
      );

      // البقرة (2): البسملة منفصلة في سطر وحدها
      final baqarah = doc.findByNumber(2)!;
      final baqarahSplit = QuranService.splitLeadingBasmala(
        2,
        1,
        baqarah.ayahs.first.text,
      );
      expect(baqarahSplit.basmala, QuranService.basmalaText);
      expect(baqarahSplit.text, 'الٓمٓ');
      expect(
        QuranService.formatAyahForShare(baqarah, baqarah.ayahs.first),
        'الٓمٓ ﴿١﴾\nالبقرة',
      );
      final baqarahLines = QuranService.formatSurahForShare(baqarah).split('\n');
      expect(baqarahLines[0], 'البقرة');
      expect(baqarahLines[1], QuranService.basmalaText);
      expect(baqarahLines[2], 'الٓمٓ ﴿١﴾');

      // التوبة (9): بلا بسملة
      final tawbah = doc.findByNumber(9)!;
      final tawbahSplit = QuranService.splitLeadingBasmala(
        9,
        1,
        tawbah.ayahs.first.text,
      );
      expect(tawbahSplit.basmala, isNull);
      expect(tawbahSplit.text, tawbah.ayahs.first.text);
      final tawbahLines = QuranService.formatSurahForShare(tawbah).split('\n');
      expect(tawbahLines[0], 'التوبة');
      expect(tawbahLines[1], '${tawbah.ayahs.first.text} ﴿١﴾');

      // التين (95) والقدر (97): مراعاة الشدة على الباء في رسم التنزيل
      for (final num in <int>[95, 97]) {
        final surah = doc.findByNumber(num)!;
        final split = QuranService.splitLeadingBasmala(
          num,
          1,
          surah.ayahs.first.text,
        );
        expect(split.basmala, QuranService.basmalaWithShaddaText);
        expect(split.text, isNot(contains(QuranService.basmalaWithShaddaText)));
        expect(split.text.isNotEmpty, isTrue);
        final lines = QuranService.formatSurahForShare(surah).split('\n');
        expect(lines[0], surah.name);
        expect(lines[1], QuranService.basmalaWithShaddaText);
        expect(lines[2], '${split.text} ﴿١﴾');
        expect(
          QuranService.formatAyahForShare(surah, surah.ayahs.first),
          '${split.text} ﴿١﴾\n${surah.name}',
        );
      }

      // الأرقام العربية
      expect(QuranService.toArabicDigits(255), '٢٥٥');
      expect(
        QuranService.formatAyahForShare(baqarah, baqarah.ayahs[254]),
        '${baqarah.ayahs[254].text} ﴿٢٥٥﴾\nالبقرة',
      );
    });

    testWidgets(
        'وضعا القراءة: لا تحديد ولا نسخ بالضغط المطول، وعنوان SurahNames والبسملة المتمركزة',
        (WidgetTester tester) async {
      final doc = _loadRealQuranDocument();
      final fakeService = _FakeQuranService(doc);
      const readingService = QuranReadingService();
      final copiedTexts = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<dynamic, dynamic>;
            copiedTexts.add(args['text'] as String);
          }
          return null;
        },
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final tin = doc.findByNumber(95)!;
      final tinSplit = QuranService.splitLeadingBasmala(
        95,
        1,
        tin.ayahs.first.text,
      );
      final tawbah = doc.findByNumber(9)!;

      // 1) وضع آية آية - سورة التين (95)
      await readingService.savePreferences(
        const QuranReadingPreferences(mode: QuranReadingMode.ayahByAyah),
      );
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            key: const ValueKey<String>('ayah_mode_tin'),
            surah: tin,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
            readingService: readingService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SelectableText), findsNothing);
      expect(find.byType(SelectionArea), findsNothing);
      final tinHeading = tester.widget<Text>(
        find.descendant(
          of: find.byWidgetPredicate((w) => w is ScrollView),
          matching: find.text(
            QuranService.formatSurahHeadingForFont(tin.number, tin.name),
          ),
        ),
      );
      expect(tinHeading.style?.fontFamily, QuranService.surahNamesFontFamily);
      expect(tinHeading.style?.letterSpacing, 0);
      final tinBasmala = tester.widget<Text>(
        find.text(QuranService.basmalaWithShaddaText),
      );
      expect(tinBasmala.textAlign, TextAlign.center);
      expect(find.text(tinSplit.text), findsOneWidget);

      // الضغط المطول على الآية لا يحدد ولا ينسخ (بل يفتح قائمة الإجراءات)
      await tester.longPress(find.text(tinSplit.text));
      await tester.pumpAndSettle();
      expect(copiedTexts, isEmpty);
      if (find.byType(BottomSheet).evaluate().isNotEmpty) {
        Navigator.of(tester.element(find.byType(BottomSheet).first)).pop();
        await tester.pumpAndSettle();
      }

      // النسخ من زر نسخ السورة فقط
      await tester.tap(find.byTooltip('نسخ'));
      await tester.pumpAndSettle();
      expect(copiedTexts.single, QuranService.formatSurahForShare(tin));

      // 2) وضع آية آية - سورة التوبة (9) بلا بسملة
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            key: const ValueKey<String>('ayah_mode_tawbah'),
            surah: tawbah,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
            readingService: readingService,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(QuranService.basmalaText), findsNothing);
      expect(find.text(QuranService.basmalaWithShaddaText), findsNothing);

      // 3) وضع الصفحات المتصلة - سورة القدر (97)
      final qadr = doc.findByNumber(97)!;
      copiedTexts.clear();
      await readingService.savePreferences(
        const QuranReadingPreferences(mode: QuranReadingMode.continuousPages),
      );
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            key: const ValueKey<String>('cont_mode_qadr'),
            surah: qadr,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
            readingService: readingService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SelectableText), findsNothing);
      expect(find.byType(SelectionArea), findsNothing);
      final qadrHeading = tester.widget<Text>(
        find.descendant(
          of: find.byWidgetPredicate((w) => w is ScrollView),
          matching: find.text(
            QuranService.formatSurahHeadingForFont(qadr.number, qadr.name),
          ),
        ),
      );
      expect(qadrHeading.style?.fontFamily, QuranService.surahNamesFontFamily);
      expect(qadrHeading.style?.letterSpacing, 0);
      final qadrBasmala = tester.widget<Text>(
        find.text(QuranService.basmalaWithShaddaText),
      );
      expect(qadrBasmala.textAlign, TextAlign.center);

      // الضغط المطول على نص الصفحات المتصلة لا ينسخ
      await tester.longPress(
        find.byWidgetPredicate((w) => w is Text && w.textSpan != null).first,
      );
      await tester.pumpAndSettle();
      expect(copiedTexts, isEmpty);
      if (find.byType(BottomSheet).evaluate().isNotEmpty) {
        Navigator.of(tester.element(find.byType(BottomSheet).first)).pop();
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('مواضع السور، آية اليوم، النسخ الاحتياطي الشامل، وصورة الآية', () {
    test('حفظ واسترجاع موضع القراءة لكل سورة بشكل مستقل وتجاهل البيانات التالفة',
        () async {
      const quranService = QuranService();

      await quranService.saveSurahPosition(2, 150, 1234.56);
      await quranService.saveSurahPosition(18, 40, 500.0);
      // قيم غير صالحة يجب تجاهلها
      await quranService.saveSurahPosition(0, 1, 0.0);
      await quranService.saveSurahPosition(115, 1, 0.0);
      await quranService.saveSurahPosition(2, 0, 0.0);
      await quranService.saveSurahPosition(2, 287, 0.0);
      await quranService.saveSurahPosition(2, 5, -10.0);
      await quranService.saveSurahPosition(2, 5, double.nan);

      final p2 = await quranService.loadSurahPosition(2);
      final p18 = await quranService.loadSurahPosition(18);
      final p1 = await quranService.loadSurahPosition(1);

      expect(p2?.ayahNumber, 150);
      expect(p2?.scrollOffset, 1234.6);
      expect(p18?.ayahNumber, 40);
      expect(p18?.scrollOffset, 500.0);
      expect(p1, isNull);

      // حفظ متزامن لعدة سور دون فقدان أي تحديث
      await Future.wait<void>(<Future<void>>[
        quranService.saveSurahPosition(3, 12, 110.0),
        quranService.saveSurahPosition(4, 24, 220.0),
        quranService.saveSurahPosition(36, 58, 330.0),
      ]);
      expect((await quranService.loadSurahPosition(3))?.ayahNumber, 12);
      expect((await quranService.loadSurahPosition(4))?.ayahNumber, 24);
      expect((await quranService.loadSurahPosition(36))?.ayahNumber, 58);

      // التحقق من الصمود أمام JSON تالف
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('reader_quran_surah_positions', '{broken_json');
      expect(await quranService.loadSurahPositions(), isEmpty);
    });

    test('آية اليوم حتمية من ملف القرآن نفسه وتعمل بدون إنترنت', () {
      expect(
        QuranService.pickDailyAyah(QuranDocument.empty, DateTime(2026, 6, 1)),
        isNull,
      );

      final doc = _loadRealQuranDocument();
      final day1Morning = DateTime(2026, 6, 1, 6, 0);
      final day1Night = DateTime(2026, 6, 1, 23, 59);
      final day2 = DateTime(2026, 6, 2, 6, 0);

      final m1a = QuranService.pickDailyAyah(doc, day1Morning)!;
      final m1b = QuranService.pickDailyAyah(doc, day1Night)!;
      final m2 = QuranService.pickDailyAyah(doc, day2)!;

      expect(m1a.surah.number, m1b.surah.number);
      expect(m1a.ayah.ayahNumber, m1b.ayah.ayahNumber);
      expect(m1a.ayah.text, m1b.ayah.text);
      expect(
        m1a.surah.number != m2.surah.number ||
            m1a.ayah.ayahNumber != m2.ayah.ayahNumber,
        isTrue,
      );
      expect(
        doc.findAyah(m1a.surah.number, m1a.ayah.ayahNumber)?.text,
        m1a.ayah.text,
      );
    });

    test('النسخ الاحتياطي والاستعادة يشملان الملاحظات والمفضلة والختمة والورد ومواضع السور',
        () async {
      const quranService = QuranService();
      const readingService = QuranReadingService();
      const khatmahService = KhatmahService();
      const backupService = BackupService();

      await quranService.saveFavorites(<String>{'quran_surah_2', 'quran_surah_36'});
      await quranService.saveAyahBookmarks(<String>{'2:255', '36:1'});
      await quranService.saveSurahPosition(2, 150, 980.5);
      await readingService.saveNote('2:255', 'ملاحظة مهمة للنسخ الاحتياطي');
      await readingService.saveWirdSettings(
        const QuranWirdSettings(
          dailyGoalPages: 5,
          reminderEnabled: true,
          reminderHour: 20,
          reminderMinute: 45,
        ),
        rescheduleNotification: false,
      );
      await readingService.recordSession(
        now: DateTime(2026, 6, 1, 10, 0),
        elapsedSeconds: 240,
        pages: <int>[1, 2],
        ayahRefs: <String>['1:1', '1:2'],
      );
      await khatmahService.save(
        const KhatmahState(
          completedParts: <int>{1, 2, 30},
          targetDays: 15,
        ),
      );

      final exportedJson = await backupService.buildBackupJson();
      final validated = BackupService.validateJson(exportedJson);
      expect(validated.isValid, isTrue);

      // مسح البيانات ثم استعادتها
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      expect(await quranService.loadFavorites(), isEmpty);
      expect(await readingService.loadNotes(), isEmpty);
      expect((await khatmahService.load()).completedParts, isEmpty);

      final restoredOk = await backupService.applyValidatedData(validated.data);
      expect(restoredOk, isTrue);

      expect(
        await quranService.loadFavorites(),
        <String>{'quran_surah_2', 'quran_surah_36'},
      );
      expect(
        await quranService.loadAyahBookmarks(),
        <String>{'2:255', '36:1'},
      );
      final restoredPos = await quranService.loadSurahPosition(2);
      expect(restoredPos?.ayahNumber, 150);
      expect(restoredPos?.scrollOffset, 980.5);
      expect(
        (await readingService.loadNotes())['2:255'],
        'ملاحظة مهمة للنسخ الاحتياطي',
      );
      final restoredWird = await readingService.loadWirdSettings();
      expect(restoredWird.dailyGoalPages, 5);
      expect(restoredWird.reminderEnabled, isTrue);
      expect(restoredWird.reminderHour, 20);
      expect(restoredWird.reminderMinute, 45);
      final restoredStats = await readingService.loadStats();
      expect(restoredStats.totalSeconds, 240);
      expect(restoredStats.ayahsReadOn(DateTime(2026, 6, 1)), 2);
      final restoredKhatmah = await khatmahService.load();
      expect(restoredKhatmah.completedParts, <int>{1, 2, 30});
      expect(restoredKhatmah.targetDays, 15);
    });

    test('استعادة نسخة احتياطية قديمة بدون المفاتيح الجديدة دون فقدان بيانات',
        () async {
      const quranService = QuranService();
      const readingService = QuranReadingService();
      const khatmahService = KhatmahService();
      const backupService = BackupService();

      // محاكاة نسخة احتياطية قديمة (الإصدار 1) تفتقد reader_quran_surah_positions وdailyAyahRanges
      final legacyBackup = jsonEncode(<String, dynamic>{
        'app': BackupService.appTag,
        'version': 1,
        'createdAt': '2025-10-01T00:00:00Z',
        'data': <String, dynamic>{
          'font_scale': 1,
          'reader_fav_quran': <String>['quran_surah_1'],
          'reader_last_entry_quran': 'quran_surah_2',
          'reader_last_offset_quran': 450,
          'reader_quran_last_ayah': '2:25',
          'reader_quran_stats_json':
              '{"totalSeconds":120,"dailyAyahs":{"2025-10-01":14}}',
          'khatmah_completed_parts': <String>['1', '5'],
          'khatmah_target_days': 20,
        },
      });

      final validated = BackupService.validateJson(legacyBackup);
      expect(validated.isValid, isTrue);
      expect(await backupService.applyValidatedData(validated.data), isTrue);

      expect(await quranService.loadFavorites(), <String>{'quran_surah_1'});
      final last = await quranService.loadLastRead();
      expect(last?.entryId, 'quran_surah_2');
      expect(last?.scrollOffset, 450.0);
      final lastAyah = await quranService.loadLastReadAyah();
      expect(lastAyah?.surahNumber, 2);
      expect(lastAyah?.ayahNumber, 25);
      expect(await quranService.loadSurahPositions(), isEmpty);
      final stats = await readingService.loadStats();
      expect(stats.totalSeconds, 120);
      expect(stats.ayahsReadOn(DateTime(2025, 10, 1)), 14);
      final khatmah = await khatmahService.load();
      expect(khatmah.completedParts, <int>{1, 5});
      expect(khatmah.targetDays, 20);
    });

    testWidgets('توليد صورة الآية PNG بنفس الخط دون قص للآيات الطويلة (مثل آية الدَّين 2:282)',
        (WidgetTester tester) async {
      final doc = _loadRealQuranDocument();
      final fatiha = doc.findByNumber(1)!;
      final baqarah = doc.findByNumber(2)!;
      final shortAyah = fatiha.ayahs.first;
      final longAyah = doc.findAyah(2, 282)!;

      final rendered = (await tester.runAsync(() async {
        final s = await QuranAyahImageService.renderAyahPng(
          surah: fatiha,
          ayah: shortAyah,
          isDark: true,
        );
        final l = await QuranAyahImageService.renderAyahPng(
          surah: baqarah,
          ayah: longAyah,
          isSepia: true,
        );
        return (s, l);
      }))!;
      final shortPng = rendered.$1;
      final longPng = rendered.$2;

      bool hasPngSignature(Uint8List bytes) =>
          bytes.length > 24 &&
          bytes[0] == 0x89 &&
          bytes[1] == 0x50 &&
          bytes[2] == 0x4E &&
          bytes[3] == 0x47 &&
          bytes[4] == 0x0D &&
          bytes[5] == 0x0A &&
          bytes[6] == 0x1A &&
          bytes[7] == 0x0A;

      int pngDimension(Uint8List bytes, int offset) =>
          ByteData.sublistView(bytes).getUint32(offset, Endian.big);

      expect(hasPngSignature(shortPng), isTrue);
      expect(hasPngSignature(longPng), isTrue);
      expect(pngDimension(shortPng, 16), 1080);
      expect(pngDimension(longPng, 16), 1080);

      final shortHeight = pngDimension(shortPng, 20);
      final longHeight = pngDimension(longPng, 20);
      expect(longHeight, greaterThan(shortHeight));
      expect(
        longHeight,
        lessThanOrEqualTo(QuranAyahImageService.maxCanvasHeight.round()),
      );
    });

    testWidgets('بطاقة آية اليوم تفتح السورة والآية مباشرة وزر مشاركة الصورة يعمل',
        (WidgetTester tester) async {
      final doc = _loadRealQuranDocument();
      final fakeService = _FakeQuranService(doc);

      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahListScreen(service: fakeService),
        ),
      );
      await tester.pumpAndSettle();

      final dailyCard = find.textContaining('آية اليوم');
      expect(dailyCard, findsOneWidget);
      await tester.ensureVisible(dailyCard);
      await tester.pumpAndSettle();
      await tester.tap(dailyCard);
      await tester.pumpAndSettle();
      expect(find.byType(QuranSurahDetailScreen), findsOneWidget);

      // التحقق من زر مشاركة الآية كصورة
      Uint8List? sharedBytes;
      String? sharedName;
      var isDone = false;
      final fatiha = doc.findByNumber(1)!;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            key: const ValueKey<String>('share_img_test'),
            surah: fatiha,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
            onShareAyahImage: (bytes, fileName) async {
              sharedBytes = bytes;
              sharedName = fileName;
              isDone = true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final shareTooltip = find.byTooltip('مشاركة الآية كصورة').first;
      await tester.ensureVisible(shareTooltip);
      await tester.pumpAndSettle();
      final shareBtnFinder = find.ancestor(
        of: shareTooltip,
        matching: find.byType(IconButton),
      );
      final shareBtn = tester.widget<IconButton>(shareBtnFinder.first);
      expect(shareBtn.onPressed, isNotNull);
      await tester.runAsync(() async {
        shareBtn.onPressed!();
      });
      for (var i = 0; i < 800 && !isDone; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
      }
      expect(isDone, isTrue);

      expect(sharedName, 'ayah_1_1.png');
      expect(sharedBytes, isNotNull);
      expect(sharedBytes!.length, greaterThan(100));
      expect(sharedBytes![0], 0x89);
      expect(sharedBytes![1], 0x50);
      expect(tester.takeException(), isNull);
    });
  });

  group('الانتقال السريع، مجلدات المفضلة، وضع الحفظ، وإمكانية الوصول', () {
    test('محلل الأرقام وبدايات الجزء والحزب والصفحة يرفض الأرقام الخاطئة', () {
      expect(QuranService.parseArabicOrAsciiInt('٢٥٥'), 255);
      expect(QuranService.parseArabicOrAsciiInt('۶۰۴'), 604);
      expect(QuranService.parseArabicOrAsciiInt('12'), 12);
      expect(QuranService.parseArabicOrAsciiInt(''), isNull);
      expect(QuranService.parseArabicOrAsciiInt('abc'), isNull);

      final doc = _loadRealQuranDocument();
      expect(doc.metadata.juzStartFor(0), isNull);
      expect(doc.metadata.juzStartFor(31), isNull);
      expect(doc.metadata.juzStartFor(1)?.surahNumber, 1);
      expect(doc.metadata.juzStartFor(30)?.surahNumber, 78);

      expect(doc.metadata.hizbStartFor(0), isNull);
      expect(doc.metadata.hizbStartFor(61), isNull);
      expect(doc.metadata.hizbStartFor(1)?.surahNumber, 1);
      expect(doc.metadata.hizbStartFor(60), isNotNull);

      expect(doc.metadata.pageStartFor(0), isNull);
      expect(doc.metadata.pageStartFor(605), isNull);
      expect(doc.metadata.pageStartFor(604)?.surahNumber, 112);
    });

    test('مجلدات المفضلة تحافظ على المفضلة القديمة وتشملها النسخة الاحتياطية',
        () async {
      const quranService = QuranService();
      const backupService = BackupService();

      await quranService.saveFavorites(<String>{'quran_surah_1'});
      await quranService.saveAyahBookmarks(<String>{'2:255'});

      await quranService.createFavoriteFolder('الحفظ');
      await Future.wait<void>(<Future<void>>[
        quranService.toggleItemInFolder('الحفظ', '2:255'),
        quranService.toggleItemInFolder('الحفظ', 'quran_surah_1'),
      ]);
      // تجاهل مفتاح غير صالح واسم مجلد فارغ
      await quranService.createFavoriteFolder('   ');
      await quranService.toggleItemInFolder('الحفظ', 'bad_key');

      final folders = await quranService.loadFavoriteFolders();
      expect(folders['الحفظ'], <String>{'2:255', 'quran_surah_1'});

      // التحقق من النسخ الاحتياطي والاستعادة
      final jsonStr = await backupService.buildBackupJson();
      final validated = BackupService.validateJson(jsonStr);
      expect(validated.isValid, isTrue);

      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      expect(await quranService.loadFavoriteFolders(), isEmpty);

      expect(await backupService.applyValidatedData(validated.data), isTrue);
      expect(
        (await quranService.loadFavoriteFolders())['الحفظ'],
        <String>{'2:255', 'quran_surah_1'},
      );

      // حذف المجلد لا يحذف المفضلة القديمة
      await quranService.deleteFavoriteFolder('الحفظ');
      expect(await quranService.loadFavoriteFolders(), isEmpty);
      expect(await quranService.loadFavorites(), <String>{'quran_surah_1'});
      expect(await quranService.loadAyahBookmarks(), <String>{'2:255'});

      // JSON تالف لا يسبب انهياراً ولا يحذف المفضلة
      await prefs.setString('reader_quran_fav_folders', '{broken');
      expect(await quranService.loadFavoriteFolders(), isEmpty);
      expect(await quranService.loadFavorites(), <String>{'quran_surah_1'});

      // استعادة نسخة احتياطية قديمة بدون مفتاح المجلدات تحافظ على المفضلة القديمة
      final oldBackup = BackupService.validateJson('''
{
  "app": "dawhat_alwilayah_backup",
  "version": 1,
  "data": {
    "reader_fav_quran": ["quran_surah_1"],
    "reader_quran_ayah_bookmarks": ["2:255"]
  }
}
''');
      expect(oldBackup.isValid, isTrue);
      expect(await backupService.applyValidatedData(oldBackup.data), isTrue);
      expect(await quranService.loadFavoriteFolders(), isEmpty);
      expect(await quranService.loadFavorites(), <String>{'quran_surah_1'});
      expect(await quranService.loadAyahBookmarks(), <String>{'2:255'});

      // حد المجلدات يُحترم حتى عبر toggleItemInFolder
      for (int i = 0; i < QuranService.maxFolderCount; i++) {
        await quranService.createFavoriteFolder('مجلد $i');
      }
      await quranService.toggleItemInFolder('مجلد إضافي', '2:255');
      expect(
        (await quranService.loadFavoriteFolders()).length,
        QuranService.maxFolderCount,
      );
      expect(
        (await quranService.loadFavoriteFolders()).containsKey('مجلد إضافي'),
        isFalse,
      );
    });

    testWidgets('الانتقال السريع يرفض القيم الخاطئة وينتقل للسورة/الآية والجزء والحزب',
        (WidgetTester tester) async {
      final doc = _loadRealQuranDocument();
      final fakeService = _FakeQuranService(doc);

      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahListScreen(service: fakeService),
        ),
      );
      await tester.pumpAndSettle();

      // فتح الانتقال السريع واختيار "سورة وآية"
      await tester.tap(find.byIcon(Icons.menu_book_rounded));
      await tester.pumpAndSettle();

      final surahAyahChip = find.text('سورة وآية');
      await tester.ensureVisible(surahAyahChip);
      await tester.pumpAndSettle();
      await tester.tap(surahAyahChip);
      await tester.pumpAndSettle();

      final primaryField = find.byKey(
        const ValueKey<String>('quick_jump_primary_surahAyah'),
      );
      final ayahField = find.byKey(const ValueKey<String>('quick_jump_ayah'));

      // رقم سورة غير صالح (115)
      await tester.enterText(primaryField, '115');
      await tester.tap(find.text('انتقال'));
      await tester.pumpAndSettle();
      expect(find.text('أدخل رقم سورة صحيحاً من 1 إلى 114.'), findsOneWidget);

      // رقم آية غير صالح لسورة الإخلاص (112 بها 4 آيات فقط)
      await tester.enterText(primaryField, '112');
      await tester.enterText(ayahField, '99');
      await tester.tap(find.text('انتقال'));
      await tester.pumpAndSettle();
      expect(
        find.text('أدخل رقم آية صحيحاً ضمن هذه السورة.'),
        findsOneWidget,
      );

      // انتقال صحيح إلى الإخلاص: 2
      await tester.enterText(ayahField, '2');
      await tester.tap(find.text('انتقال'));
      await tester.pumpAndSettle();
      expect(find.byType(QuranSurahDetailScreen), findsOneWidget);
      expect(find.text('الإخلاص'), findsOneWidget);

      // العودة واختبار رفض جزء 31 وحزب 61 ثم الانتقال الصحيح
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.menu_book_rounded));
      await tester.pumpAndSettle();

      final juzChip = find.text('جزء');
      await tester.ensureVisible(juzChip);
      await tester.pumpAndSettle();
      await tester.tap(juzChip);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('quick_jump_primary_juz')),
        '31',
      );
      await tester.tap(find.text('انتقال'));
      await tester.pumpAndSettle();
      expect(find.text('أدخل رقم جزء صحيحاً من 1 إلى 30.'), findsOneWidget);

      final hizbChip = find.text('حزب');
      await tester.ensureVisible(hizbChip);
      await tester.pumpAndSettle();
      await tester.tap(hizbChip);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('quick_jump_primary_hizb')),
        '61',
      );
      await tester.tap(find.text('انتقال'));
      await tester.pumpAndSettle();
      expect(find.text('أدخل رقم حزب صحيحاً من 1 إلى 60.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey<String>('quick_jump_primary_hizb')),
        '1',
      );
      await tester.tap(find.text('انتقال'));
      await tester.pumpAndSettle();
      expect(find.byType(QuranSurahDetailScreen), findsOneWidget);
      expect(find.text('الفاتحة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('وضع الحفظ يخفي الآيات ويكشفها بالضغط ويحسب دورات المراجعة مع أزرار لمس >= 48dp',
        (WidgetTester tester) async {
      final doc = _loadRealQuranDocument();
      final fatiha = doc.findByNumber(1)!;
      final fakeService = _FakeQuranService(doc);

      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            surah: fatiha,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // التحقق من أن أزرار بطاقة الآية بحجم لمس مناسب (>= 48x48)
      for (final tip in <String>[
        'ملاحظة شخصية',
        'حفظ الآية',
        'نسخ الآية',
        'مشاركة الآية',
        'مشاركة الآية كصورة',
      ]) {
        final size = tester.getSize(find.byTooltip(tip).first);
        expect(size.width, greaterThanOrEqualTo(48.0), reason: tip);
        expect(size.height, greaterThanOrEqualTo(48.0), reason: tip);
      }

      // تفعيل وضع الحفظ من إعدادات القراءة
      await tester.tap(find.byTooltip('إعدادات القراءة'));
      await tester.pumpAndSettle();
      final memoSwitch = find.widgetWithText(SwitchListTile, 'وضع الحفظ');
      await tester.ensureVisible(memoSwitch);
      await tester.pumpAndSettle();
      await tester.tap(memoSwitch);
      await tester.pumpAndSettle();

      Navigator.of(tester.element(find.text('إعدادات القراءة'))).pop();
      await tester.pumpAndSettle();

      // التحقق من إخفاء الآيات وظهور عداد التكرار
      expect(find.text('التكرار: 0 / 3'), findsOneWidget);
      expect(find.text('اضغط لكشف الآية'), findsWidgets);

      // الضغط على أول آية مخفية لكشفها
      final firstHidden = find.text('اضغط لكشف الآية').first;
      await tester.ensureVisible(firstHidden);
      await tester.pumpAndSettle();
      await tester.tap(firstHidden);
      await tester.pumpAndSettle();
      expect(find.text(fatiha.ayahs.first.text), findsOneWidget);

      // كشف الكل ثم إتمام دورة لإخفاء الآيات وزيادة العداد
      final revealAllBtn = find.text('كشف الكل');
      await tester.ensureVisible(revealAllBtn);
      await tester.pumpAndSettle();
      await tester.tap(revealAllBtn);
      await tester.pumpAndSettle();
      expect(find.text('إخفاء الكل'), findsOneWidget);

      final completeRoundBtn = find.text('إتمام دورة');
      await tester.ensureVisible(completeRoundBtn);
      await tester.pumpAndSettle();
      await tester.tap(completeRoundBtn);
      await tester.pumpAndSettle();
      expect(find.text('التكرار: 1 / 3'), findsOneWidget);
      expect(find.text('اضغط لكشف الآية'), findsWidgets);

      // إغلاق وضع الحفظ
      final closeMemoBtn = find.byTooltip('إغلاق وضع الحفظ');
      await tester.ensureVisible(closeMemoBtn);
      await tester.pumpAndSettle();
      await tester.tap(closeMemoBtn);
      await tester.pumpAndSettle();
      expect(find.text('اضغط لكشف الآية'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('الختمات المتعددة، الإحصائيات الدورية، السور المكتملة، وتمييز البحث', () {
    test('الختمات المتعددة ترحّل الختمة القديمة وتشملها النسخة الاحتياطية وتقبل النسخ القديمة',
        () async {
      KhatmahService.clearQueue();
      const khatmahService = KhatmahService();
      const backupService = BackupService();
      final prefs = await SharedPreferences.getInstance();

      // محاكاة ختمة قديمة قبل وجود قائمة الختمات
      await prefs.setStringList(KhatmahService.partsKey, <String>['1', '2', '3']);
      await prefs.setInt(KhatmahService.targetDaysKey, 20);

      final migrated = await khatmahService.loadAll();
      expect(migrated.entries.length, 1);
      expect(migrated.entries.first.state.completedParts, <int>{1, 2, 3});
      expect(migrated.entries.first.state.targetDays, 20);

      // إنشاء ختمة ثانية وتقدم مستقل
      final afterCreate = await khatmahService.createKhatmah(
        'ختمة رمضان',
        targetDays: 15,
      );
      expect(afterCreate.entries.length, 2);
      expect(afterCreate.activeId, isNot(KhatmahService.defaultId));
      await khatmahService.save(
        const KhatmahState(completedParts: <int>{30}, targetDays: 15),
      );

      // الختمة القديمة لم تتأثر
      final checkAll = await khatmahService.loadAll();
      final defaultEntry = checkAll.entries
          .firstWhere((e) => e.id == KhatmahService.defaultId);
      final secondEntry = checkAll.entries
          .firstWhere((e) => e.id == afterCreate.activeId);
      expect(defaultEntry.state.completedParts, <int>{1, 2, 3});
      expect(secondEntry.name, 'ختمة رمضان');
      expect(secondEntry.state.completedParts, <int>{30});

      // تعديل الاسم والهدف
      await khatmahService.updateKhatmah(
        secondEntry.id,
        name: 'ختمة التدبر',
        targetDays: 60,
      );
      final renamed = (await khatmahService.loadAll())
          .entries
          .firstWhere((e) => e.id == secondEntry.id);
      expect(renamed.name, 'ختمة التدبر');
      expect(renamed.state.targetDays, 60);

      // النسخ الاحتياطي والاستعادة يشملان جميع الختمات
      final backupJson = await backupService.buildBackupJson();
      final validated = BackupService.validateJson(backupJson);
      expect(validated.isValid, isTrue);
      await prefs.clear();
      expect(await backupService.applyValidatedData(validated.data), isTrue);
      final restored = await khatmahService.loadAll();
      expect(restored.entries.length, 2);
      expect(
        restored.entries
            .firstWhere((e) => e.name == 'ختمة التدبر')
            .state
            .completedParts,
        <int>{30},
      );

      // استعادة نسخة قديمة بلا khatmah_list_json
      final legacyBackup = BackupService.validateJson('''
{
  "app": "dawhat_alwilayah_backup",
  "version": 1,
  "data": {
    "khatmah_completed_parts": ["4", "5"],
    "khatmah_target_days": 10
  }
}
''');
      expect(legacyBackup.isValid, isTrue);
      expect(await backupService.applyValidatedData(legacyBackup.data), isTrue);
      final fromLegacy = await khatmahService.loadAll();
      expect(fromLegacy.entries.length, 1);
      expect(fromLegacy.entries.first.state.completedParts, <int>{4, 5});
      expect(fromLegacy.entries.first.state.targetDays, 10);

      // حذف آخر ختمة متبقية مرفوض، وJSON التالف لا يسبب انهياراً
      await khatmahService.deleteKhatmah(fromLegacy.activeId);
      expect((await khatmahService.loadAll()).entries.length, 1);
      await prefs.setString(KhatmahService.multiKey, '{broken');
      expect(
        (await khatmahService.load()).completedParts,
        <int>{4, 5},
      );
    });

    testWidgets('شاشة الختمة تدعم إنشاء ختمة ثانية والتبديل بينهما بتقدم مستقل',
        (WidgetTester tester) async {
      KhatmahService.clearQueue();
      const khatmahService = KhatmahService();
      await khatmahService.save(
        const KhatmahState(completedParts: <int>{1, 2}, targetDays: 30),
      );

      await tester.pumpWidget(_wrapRtl(const KhatmahScreen()));
      await tester.pumpAndSettle();

      expect(find.text('2/30 (7%)'), findsOneWidget);

      final newKhatmahBtn = find.text('ختمة جديدة');
      await tester.ensureVisible(newKhatmahBtn);
      await tester.pumpAndSettle();
      await tester.tap(newKhatmahBtn);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('khatmah_name_field')),
        'ختمة المراجعة',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('khatmah_days_field')),
        '15',
      );
      await tester.tap(find.text('إنشاء'));
      await tester.pumpAndSettle();

      expect(find.text('0/30 (0%)'), findsOneWidget);
      final partOne = find.byKey(const ValueKey<String>('khatmah_part_1'));
      await tester.ensureVisible(partOne);
      await tester.pumpAndSettle();
      await tester.tap(partOne);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('1/30 (3%)', skipOffstage: false));
      await tester.pumpAndSettle();
      expect(find.text('1/30 (3%)'), findsOneWidget);

      // العودة للختمة الأساسية والتأكد من بقاء تقدمها كما هو
      final mainChip =
          find.textContaining('الختمة الأساسية', skipOffstage: false);
      await tester.ensureVisible(mainChip);
      await tester.pumpAndSettle();
      await tester.tap(mainChip);
      await tester.pumpAndSettle();
      expect(find.text('2/30 (7%)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('الإحصائيات الأسبوعية والشهرية والكلية والأرشفة والسور المكتملة',
        (WidgetTester tester) async {
      const readingService = QuranReadingService();
      const backupService = BackupService();
      final now = DateTime.now();

      final stats0 = QuranReadingStats.empty
          .recordSession(
            now: now.subtract(const Duration(days: 100)),
            elapsedSeconds: 600,
            pages: <int>[10, 11],
            ayahsCount: 5,
          )
          .recordSession(
            now: now.subtract(const Duration(days: 15)),
            elapsedSeconds: 120,
            pages: <int>[3],
            ayahRefs: <String>['1:1', '1:2', '1:3', '1:4'],
            surahAyahCounts: <int, int>{1: 7},
          )
          .recordSession(
            now: now,
            elapsedSeconds: 180,
            pages: <int>[1, 2],
            ayahRefs: <String>['1:5', '1:6', '1:7'],
            surahAyahCounts: <int, int>{1: 7},
          );

      // الأرشفة تحفظ الإجمالي الكلي بعد تجاوز 90 يوماً
      expect(stats0.archivedPages, 2);
      expect(stats0.archivedAyahs, 5);
      expect(stats0.totalPagesRead, 5);
      expect(stats0.totalAyahsRead, 12);
      expect(stats0.totalSeconds, 900);
      expect(stats0.windowSummary(now, 7).pages, 2);
      expect(stats0.windowSummary(now, 30).pages, 3);
      expect(stats0.completedSurahs, <int>{1});

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'reader_quran_stats_json',
        jsonEncode(stats0.toJson()),
      );

      // النسخ الاحتياطي يحفظ السور المكتملة والأرشيف
      final backupJson = await backupService.buildBackupJson();
      final validated = BackupService.validateJson(backupJson);
      expect(validated.isValid, isTrue);
      await prefs.clear();
      expect(await backupService.applyValidatedData(validated.data), isTrue);
      final restoredStats = await readingService.loadStats();
      expect(restoredStats.completedSurahs, <int>{1});
      expect(restoredStats.totalPagesRead, 5);

      await tester.pumpWidget(
        _wrapRtl(
          const QuranWirdStatsScreen(
            readingService: readingService,
            rescheduleNotification: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // التبديل بين أسبوعي / شهري / كلي + عرض السورة المكتملة
      expect(find.text('1 / 114'), findsOneWidget);
      final fatihaChip = find.text('الفاتحة');
      await tester.ensureVisible(fatihaChip);
      await tester.pumpAndSettle();
      expect(fatihaChip, findsOneWidget);

      final monthlyChip = find.text('شهري');
      await tester.ensureVisible(monthlyChip);
      await tester.pumpAndSettle();
      await tester.tap(monthlyChip);
      await tester.pumpAndSettle();
      expect(find.text('3'), findsOneWidget);

      final allTimeChip = find.text('كلي');
      await tester.ensureVisible(allTimeChip);
      await tester.pumpAndSettle();
      await tester.tap(allTimeChip);
      await tester.pumpAndSettle();
      expect(find.text('5'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('تمييز كلمات البحث يتجاهل التشكيل والهمزات والرسم العثماني دون تعديل النص',
        (WidgetTester tester) async {
      // 1) اختبار نقي لنطاقات التمييز مع بقاء النص حرفياً دون تعديل
      const samples = <({String text, String query})>[
        (text: 'وَيُقِيمُونَ ٱلصَّلَوٰةَ', query: 'الصلاة'),
        (text: 'وَيُقِيمُونَ ٱلصَّلَوٰةَ', query: 'الصلاه'),
        (text: 'ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ', query: 'العالمين'),
        (text: 'ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ', query: 'الرحمن'),
        (text: 'أَوْلَـٰٓئِكَ عَلَىٰ هُدًى', query: 'على هدى'),
      ];
      for (final s in samples) {
        final ranges = ArabicNormalizer.findHighlightRanges(s.text, s.query);
        expect(ranges, isNotEmpty, reason: '${s.query} in ${s.text}');
        // التحقق من صحة النطاقات وعدم التداخل وسلامة إعادة بناء النص حرفياً
        final rebuilt = StringBuffer();
        int cursor = 0;
        for (final r in ranges) {
          expect(r.start, greaterThanOrEqualTo(cursor));
          expect(r.end, greaterThan(r.start));
          expect(r.end, lessThanOrEqualTo(s.text.length));
          rebuilt.write(s.text.substring(cursor, r.start));
          rebuilt.write(s.text.substring(r.start, r.end));
          cursor = r.end;
        }
        rebuilt.write(s.text.substring(cursor));
        expect(rebuilt.toString(), s.text);
      }

      // 2) التحقق من ظهور HighlightedQuranText داخل نتائج البحث
      final doc = _loadRealQuranDocument();
      await tester.pumpWidget(
        _wrapRtl(QuranSurahListScreen(service: _FakeQuranService(doc))),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'الصلاة');
      await tester.pumpAndSettle();
      expect(find.byType(HighlightedQuranText), findsWidgets);
      final firstHighlighted = tester.widget<RichText>(
        find.descendant(
          of: find.byType(HighlightedQuranText).first,
          matching: find.byType(RichText),
        ),
      );
      final rootSpan = firstHighlighted.text;
      bool containsHighlight(InlineSpan span) {
        if (span is TextSpan) {
          if (span.style?.backgroundColor != null) {
            return true;
          }
          return span.children?.any(containsHighlight) ?? false;
        }
        return false;
      }

      expect(containsHighlight(rootSpan), isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('البسملة المزخرفة وقائمة الضغط المطول على الآية', () {
    test('حفظ واسترجاع تخصيص أزرار قائمة الآية مع مقاومة البيانات التالفة',
        () async {
      const readingService = QuranReadingService();
      // الافتراضي: جميع الأزرار ظاهرة
      final defaults = await readingService.loadVisibleAyahMenuActions();
      expect(defaults, equals(QuranAyahMenuAction.values.toSet()));

      // حفظ مجموعة جزئية واسترجاعها
      final subset = <QuranAyahMenuAction>{
        QuranAyahMenuAction.copy,
        QuranAyahMenuAction.note,
      };
      await readingService.saveVisibleAyahMenuActions(subset);
      expect(await readingService.loadVisibleAyahMenuActions(), equals(subset));

      // منع حفظ مجموعة فارغة (تبقى القيمة السابقة كما هي)
      await readingService.saveVisibleAyahMenuActions(<QuranAyahMenuAction>{});
      expect(await readingService.loadVisibleAyahMenuActions(), equals(subset));

      // قيم تالفة أو غير معروفة تعود للافتراضي بأمان
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        'reader_quran_ayah_menu_actions',
        <String>['unknown_action', 'invalid_item'],
      );
      expect(
        await readingService.loadVisibleAyahMenuActions(),
        equals(QuranAyahMenuAction.values.toSet()),
      );
    });

    test('formatMultipleAyahsForShare يرتب الآيات ويفصل البسملة بالأرقام العربية',
        () {
      final doc = _loadRealQuranDocument();
      final ikhlas = doc.findByNumber(112)!;
      final falaq = doc.findByNumber(113)!;

      expect(
        QuranService.formatMultipleAyahsForShare(
          const <QuranAyah>[],
          (n) => doc.findByNumber(n)?.name ?? '',
        ),
        isEmpty,
      );

      final singleSurah = QuranService.formatMultipleAyahsForShare(
        <QuranAyah>[ikhlas.ayahs[2], ikhlas.ayahs[0]],
        (n) => doc.findByNumber(n)?.name ?? '',
      );
      final ikhlasFirstBody = QuranService.splitLeadingBasmala(
        112,
        1,
        ikhlas.ayahs[0].text,
      ).text;
      expect(
        singleSurah,
        '$ikhlasFirstBody ﴿١﴾\n${ikhlas.ayahs[2].text} ﴿٣﴾\n${ikhlas.name}',
      );

      final multiSurah = QuranService.formatMultipleAyahsForShare(
        <QuranAyah>[falaq.ayahs[0], ikhlas.ayahs[3]],
        (n) => doc.findByNumber(n)?.name ?? '',
      );
      final falaqFirstBody = QuranService.splitLeadingBasmala(
        113,
        1,
        falaq.ayahs[0].text,
      ).text;
      expect(
        multiSurah,
        '${ikhlas.ayahs[3].text} ﴿٤﴾\n${ikhlas.name}\n\n'
        '$falaqFirstBody ﴿١﴾\n${falaq.name}',
      );
    });

    testWidgets(
        'الضغط المطول في وضعي القراءة يفتح القائمة دون أزرار غير مبنية ويدعم التحديد المتعدد والتخصيص',
        (tester) async {
      final copiedTexts = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<dynamic, dynamic>?;
            copiedTexts.add(args?['text']?.toString() ?? '');
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      final doc = _loadRealQuranDocument();
      final ikhlas = doc.findByNumber(112)!;
      final fakeService = _FakeQuranService(doc);
      const readingService = QuranReadingService();

      // 1) وضع آية آية
      await readingService.savePreferences(
        const QuranReadingPreferences(mode: QuranReadingMode.ayahByAyah),
      );
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            key: const ValueKey<String>('menu_ayah_mode'),
            surah: ikhlas,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
            readingService: readingService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // البسملة متمركزة في سطر واحد داخل زخرفة بسيطة دون تغيير النص
      final basmalaFinder = find.text(QuranService.basmalaText);
      expect(basmalaFinder, findsOneWidget);
      final basmalaWidget = tester.widget<Text>(basmalaFinder);
      expect(basmalaWidget.textAlign, TextAlign.center);
      expect(basmalaWidget.maxLines, 1);

      final firstBody = QuranService.splitLeadingBasmala(
        112,
        1,
        ikhlas.ayahs[0].text,
      ).text;
      await tester.longPress(find.text(firstBody));
      await tester.pumpAndSettle();

      final sheet = find.byType(BottomSheet);
      expect(sheet, findsOneWidget);
      expect(copiedTexts, isEmpty);
      expect(find.byType(SelectableText), findsNothing);
      expect(find.byType(SelectionArea), findsNothing);

      // الخيارات الجاهزة فقط داخل القائمة السفلية
      expect(find.descendant(of: sheet, matching: find.text('نسخ الآية')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('مشاركة الآية')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('تحديد عدة آيات')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('حفظ الآية')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('تنظيم في مجلدات')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('ملاحظة شخصية')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('تخصيص')), findsOneWidget);
      // لا أزرار لميزات غير مبنية داخل القائمة
      expect(find.descendant(of: sheet, matching: find.text('مشاركة الآية كصورة')), findsNothing);
      expect(find.descendant(of: sheet, matching: find.text('التفسير')), findsNothing);
      expect(find.descendant(of: sheet, matching: find.text('كلمة بكلمة')), findsNothing);
      expect(find.descendant(of: sheet, matching: find.text('الاستماع')), findsNothing);

      // تفعيل التحديد المتعدد ثم اختيار آية ثانية ونسخهما معاً
      await tester.tap(find.descendant(of: sheet, matching: find.text('تحديد عدة آيات')));
      await tester.pumpAndSettle();
      expect(find.text('المحدد: ١'), findsOneWidget);

      final readingScrollable = find
          .descendant(
            of: find.byWidgetPredicate((w) => w is ListView),
            matching: find.byType(Scrollable),
          )
          .first;

      await tester.scrollUntilVisible(
        find.text(ikhlas.ayahs[1].text),
        200,
        scrollable: readingScrollable,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(ikhlas.ayahs[1].text));
      await tester.pumpAndSettle();
      await tester.tap(find.text(ikhlas.ayahs[1].text));
      await tester.pumpAndSettle();
      expect(find.text('المحدد: ٢'), findsOneWidget);

      await tester.tap(find.text('نسخ المحدد'));
      await tester.pumpAndSettle();
      expect(
        copiedTexts.single,
        QuranService.formatMultipleAyahsForShare(
          <QuranAyah>[ikhlas.ayahs[0], ikhlas.ayahs[1]],
          (n) => doc.findByNumber(n)?.name ?? '',
        ),
      );
      expect(find.text('المحدد: ٢'), findsNothing);

      // التخصيص: إخفاء زر "تنظيم في مجلدات" وحفظ الاختيار
      await tester.scrollUntilVisible(
        find.text(firstBody),
        -200,
        scrollable: readingScrollable,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(firstBody));
      await tester.pumpAndSettle();
      await tester.longPress(find.text(firstBody));
      await tester.pumpAndSettle();
      final customizeItem = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('تخصيص'),
      );
      final sheetScrollable = find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        customizeItem,
        200,
        scrollable: sheetScrollable,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(customizeItem);
      await tester.pumpAndSettle();
      await tester.tap(customizeItem);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('تنظيم في مجلدات')));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('حفظ')));
      await tester.pumpAndSettle();

      // فتح القائمة مجدداً يؤكد اختفاء الخيار المخفي
      await tester.scrollUntilVisible(
        find.text(firstBody),
        -200,
        scrollable: readingScrollable,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(firstBody));
      await tester.pumpAndSettle();
      await tester.longPress(find.text(firstBody));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(BottomSheet), matching: find.text('تنظيم في مجلدات')),
        findsNothing,
      );
      Navigator.of(tester.element(find.byType(BottomSheet).first)).pop();
      await tester.pumpAndSettle();

      // 2) وضع الصفحات المتصلة: الضغط المطول يفتح القائمة ويحترم التخصيص المحفوظ
      copiedTexts.clear();
      await readingService.savePreferences(
        const QuranReadingPreferences(mode: QuranReadingMode.continuousPages),
      );
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            key: const ValueKey<String>('menu_continuous_mode'),
            surah: ikhlas,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
            readingService: readingService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.longPress(
        find.byWidgetPredicate((w) => w is Text && w.textSpan != null).first,
      );
      await tester.pumpAndSettle();
      final contSheet = find.byType(BottomSheet);
      expect(contSheet, findsOneWidget);
      expect(copiedTexts, isEmpty);
      expect(find.descendant(of: contSheet, matching: find.text('نسخ الآية')), findsOneWidget);
      expect(find.descendant(of: contSheet, matching: find.text('تنظيم في مجلدات')), findsNothing);
      Navigator.of(tester.element(contSheet.first)).pop();
      await tester.pumpAndSettle();

      // 3) الفاتحة (صفحة 1) تبقى بسملتها آية 1 برقمها فقط، والتوبة (صفحة 187) بلا بسملة
      final fatiha = doc.findByNumber(1)!;
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            key: const ValueKey<String>('basmala_fatiha'),
            surah: fatiha,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
            readingService: readingService,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final fatihaPage = find.byKey(const ValueKey<int>(1));
      expect(fatihaPage, findsOneWidget);
      expect(
        find.descendant(
          of: fatihaPage,
          matching: find.text(QuranService.basmalaText),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: fatihaPage,
          matching: find.text(QuranService.basmalaWithShaddaText),
        ),
        findsNothing,
      );
      final fatihaPlain = tester
          .widgetList<Text>(
            find.descendant(
              of: fatihaPage,
              matching: find.byWidgetPredicate((w) => w is Text && w.textSpan != null),
            ),
          )
          .map((w) => w.textSpan!.toPlainText())
          .join(' ');
      expect(fatihaPlain.contains(fatiha.ayahs.first.text), isTrue);
      expect(fatihaPlain.contains('${fatiha.ayahs.first.text} ﴿1﴾'), isTrue);

      final tawbah = doc.findByNumber(9)!;
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            key: const ValueKey<String>('basmala_tawbah'),
            surah: tawbah,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
            readingService: readingService,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final tawbahPage = find.byKey(const ValueKey<int>(187));
      expect(tawbahPage, findsOneWidget);
      expect(
        find.descendant(
          of: tawbahPage,
          matching: find.text(QuranService.basmalaText),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: tawbahPage,
          matching: find.text(QuranService.basmalaWithShaddaText),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    test('يصحّح عرض أسماء السور (إبراهيم، سبأ، الإنسان، النبأ) مع الحفاظ على 82 و84 للخط',
        () {
      expect(QuranService.normalizeDisplaySurahName(14, 'ابراهيم'), 'إبراهيم');
      expect(QuranService.normalizeDisplaySurahName(34, 'سبإ'), 'سبأ');
      expect(QuranService.normalizeDisplaySurahName(76, 'الانسان'), 'الإنسان');
      expect(QuranService.normalizeDisplaySurahName(78, 'النبإ'), 'النبأ');
      expect(QuranService.normalizeDisplaySurahName(1, 'الفاتحة'), 'الفاتحة');

      expect(QuranService.displaySurahNameForFont(14, 'ابراهيم'), 'إبراهيم');
      expect(QuranService.displaySurahNameForFont(34, 'سبإ'), 'سبأ');
      expect(QuranService.displaySurahNameForFont(76, 'الانسان'), 'الإنسان');
      expect(QuranService.displaySurahNameForFont(78, 'النبإ'), 'النبأ');
      expect(QuranService.displaySurahNameForFont(82, 'الانفطار'), 'الإنفطار');
      expect(QuranService.displaySurahNameForFont(84, 'الانشقاق'), 'الإنشقاق');

      const rawMetadata = QuranMetadata(
        surahNames: <int, String>{
          14: 'ابراهيم',
          34: 'سبإ',
          76: 'الانسان',
          78: 'النبإ',
          82: 'الإنفطار',
          84: 'الإنشقاق',
        },
        revelationTypes: <int, RevelationType>{},
        juzStarts: <QuranJuzStart>[],
        hizbQuarters: <QuranDivisionStart>[],
        pageStarts: <QuranDivisionStart>[],
        sajdas: <QuranSajda>[],
        sajdasByKey: <String, QuranSajda>{},
      );
      final parsed = QuranService.parseTanzilText(
        '14|1|الٓر\n34|1|ٱلْحَمْدُ لِلَّهِ\n76|1|هَلْ أَتَىٰ\n78|1|عَمَّ يَتَسَآءَلُونَ\n',
        metadata: rawMetadata,
      );
      expect(parsed.findByNumber(14)?.name, 'إبراهيم');
      expect(parsed.findByNumber(34)?.name, 'سبأ');
      expect(parsed.findByNumber(76)?.name, 'الإنسان');
      expect(parsed.findByNumber(78)?.name, 'النبأ');

      final realDoc = _loadRealQuranDocument();
      expect(realDoc.findByNumber(14)?.name, 'إبراهيم');
      expect(realDoc.findByNumber(34)?.name, 'سبأ');
      expect(realDoc.findByNumber(76)?.name, 'الإنسان');
      expect(realDoc.findByNumber(78)?.name, 'النبأ');
    });

    testWidgets('يتمركز حقل البسملة المستقل بتناظر هندسي على شاشة ضيقة دون قص',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final doc = _loadRealQuranDocument();
      final ikhlas = doc.findByNumber(112)!;
      final fakeService = _FakeQuranService(doc);
      const readingService = QuranReadingService();

      await readingService.savePreferences(
        const QuranReadingPreferences(mode: QuranReadingMode.ayahByAyah),
      );
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            key: const ValueKey<String>('narrow_basmala_ikhlas'),
            surah: ikhlas,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
            readingService: readingService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final blockFinder = find.byKey(const ValueKey<String>('basmala_block_112'));
      final rightWingFinder =
          find.byKey(const ValueKey<String>('basmala_wing_right'));
      final leftWingFinder =
          find.byKey(const ValueKey<String>('basmala_wing_left'));
      final basmalaFinder = find.descendant(
        of: blockFinder,
        matching: find.text(QuranService.basmalaText),
      );

      expect(blockFinder, findsOneWidget);
      expect(rightWingFinder, findsOneWidget);
      expect(leftWingFinder, findsOneWidget);
      expect(basmalaFinder, findsOneWidget);

      final basmalaWidget = tester.widget<Text>(basmalaFinder);
      expect(basmalaWidget.textAlign, TextAlign.center);
      expect(basmalaWidget.maxLines, 1);

      final rightRect = tester.getRect(rightWingFinder);
      final leftRect = tester.getRect(leftWingFinder);
      final blockCenterX = tester.getCenter(blockFinder).dx;
      final basmalaCenterX = tester.getCenter(basmalaFinder).dx;

      expect((rightRect.width - leftRect.width).abs(), lessThan(1.0));
      expect((basmalaCenterX - blockCenterX).abs(), lessThan(1.0));
      expect(rightRect.center.dx, greaterThan(basmalaCenterX));
      expect(leftRect.center.dx, lessThan(basmalaCenterX));

      final rightDiamondX = tester
          .getCenter(
            find.descendant(
              of: rightWingFinder,
              matching: find.byType(Transform),
            ),
          )
          .dx;
      final rightLineX = tester
          .getCenter(
            find.descendant(
              of: rightWingFinder,
              matching: find.byType(Divider),
            ),
          )
          .dx;
      final leftDiamondX = tester
          .getCenter(
            find.descendant(
              of: leftWingFinder,
              matching: find.byType(Transform),
            ),
          )
          .dx;
      final leftLineX = tester
          .getCenter(
            find.descendant(
              of: leftWingFinder,
              matching: find.byType(Divider),
            ),
          )
          .dx;

      // المعينان على الحافتين الداخليتين بجوار نص البسملة في كلا الجناحين.
      expect(rightDiamondX, lessThan(rightLineX));
      expect(leftDiamondX, greaterThan(leftLineX));
      expect(tester.takeException(), isNull);

      // الفاتحة والتوبة تبقيان بلا حقل بسملة مستقل.
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            key: const ValueKey<String>('narrow_basmala_fatiha'),
            surah: doc.findByNumber(1)!,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
            readingService: readingService,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('basmala_block_1')), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            key: const ValueKey<String>('narrow_basmala_tawbah'),
            surah: doc.findByNumber(9)!,
            initialFavorite: false,
            allSurahs: doc.surahs,
            metadata: doc.metadata,
            service: fakeService,
            readingService: readingService,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('basmala_block_9')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
