import 'dart:io';

import 'package:dawhat_alwilayah/core/theme/app_theme.dart';
import 'package:dawhat_alwilayah/features/quran/quran_metadata.dart';
import 'package:dawhat_alwilayah/features/quran/quran_models.dart';
import 'package:dawhat_alwilayah/features/quran/quran_service.dart';
import 'package:dawhat_alwilayah/features/quran/quran_surah_detail_screen.dart';
import 'package:dawhat_alwilayah/features/quran/quran_surah_list_screen.dart';
import 'package:dawhat_alwilayah/features/settings/settings_controller.dart';
import 'package:dawhat_alwilayah/features/settings/settings_screen.dart';
import 'package:dawhat_alwilayah/l10n/app_localizations.dart';
import 'package:dawhat_alwilayah/main.dart';
import 'package:flutter/foundation.dart';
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

String _buildSyntheticTestXml() {
  final buffer = StringBuffer('<quran><suras>');
  for (int i = 1; i <= 114; i++) {
    final type = i == 2 ? 'Medinan' : 'Meccan';
    buffer.write('<sura index="$i" type="$type"/>');
  }
  buffer.write('</suras><juzs>');
  for (int j = 1; j <= 30; j++) {
    final sura = j <= 2 ? j : ((j - 1) * 3).clamp(1, 114);
    final aya = j == 2 ? 2 : 1;
    buffer.write("<juz index='$j' sura='$sura' aya='$aya'/>");
  }
  buffer.write('</juzs></quran>');
  return buffer.toString();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    QuranService.clearCache();
  });

  group('التحقق من ملف tanzil.net (114 سورة و6236 آية)', () {
    test('يحتوي assets/data/quran-uthmani.txt على 114 سورة و6236 آية وإشعار حقوق', () {
      final file = File(QuranService.assetPath);
      expect(
        file.existsSync(),
        isTrue,
        reason: 'يجب توفر الملف ${QuranService.assetPath} في المستودع دون تعديل.',
      );

      final raw = file.readAsStringSync();
      final doc = QuranService.parseTanzilText(raw);

      expect(doc.surahs.length, 114);
      expect(doc.totalAyahs, 6236);

      for (int i = 0; i < doc.surahs.length; i++) {
        final surah = doc.surahs[i];
        expect(surah.number, i + 1);
        expect(surah.name.trim(), isNotEmpty);
        expect(surah.ayahs, isNotEmpty);
        for (int j = 0; j < surah.ayahs.length; j++) {
          final ayah = surah.ayahs[j];
          expect(ayah.surahNumber, i + 1);
          expect(ayah.ayahNumber, j + 1);
          expect(ayah.text, isNotEmpty);
          expect(ayah.text.trimLeft().startsWith('#'), isFalse);
        }
      }

      expect(doc.noticeLines, isNotEmpty);
      expect(
        doc.noticeLines.join('\n').toLowerCase(),
        contains('tanzil.net'),
      );
    });

    test('البحث بدون تشكيل يعمل رغم الرسم العثماني (الرحمن، الصلاة، العالمين...)', () {
      final raw = File(QuranService.assetPath).readAsStringSync();
      final doc = QuranService.parseTanzilText(raw);

      final rahman = doc.searchAyahs('الرحمن');
      expect(rahman, isNotEmpty);
      expect(
        rahman.any((m) => m.surah.number == 1 && m.ayah.ayahNumber == 1),
        isTrue,
      );
      expect(
        rahman.any((m) => m.surah.number == 1 && m.ayah.ayahNumber == 3),
        isTrue,
      );

      final salat = doc.searchAyahs('الصلاة');
      expect(salat, isNotEmpty);
      expect(
        salat.any((m) => m.surah.number == 2 && m.ayah.ayahNumber == 3),
        isTrue,
      );
      expect(
        salat.any((m) => m.surah.number == 2 && m.ayah.ayahNumber == 43),
        isTrue,
      );
      // صيغة الرسم العثماني المباشرة أيضاً تعمل
      expect(doc.searchAyahs('الصلوة').length, salat.length);
      expect(doc.searchAyahs('الصلاه').length, salat.length);

      final alamin = doc.searchAyahs('العالمين');
      expect(alamin, isNotEmpty);
      expect(
        alamin.any((m) => m.surah.number == 1 && m.ayah.ayahNumber == 2),
        isTrue,
      );

      for (final word in <String>[
        'الزكاة',
        'الحياة',
        'السماوات',
        'الكتاب',
        'إبراهيم',
        'الملائكة',
        'القيامة',
      ]) {
        expect(
          doc.searchAyahs(word),
          isNotEmpty,
          reason: 'يجب أن يعثر البحث العثماني على نتائج لكلمة: $word',
        );
      }

      // النص الأصلي محفوظ حرفياً بدون تعديل
      expect(doc.findAyah(1, 2)?.text, contains('ٱلْعَـٰلَمِينَ'));
      expect(doc.findAyah(2, 3)?.text, contains('ٱلصَّلَوٰةَ'));
    });
  });

  group('تحليل بيانات tanzil quran-data.xml (30 جزءاً ومكان النزول والأحزاب والصفحات والسجدات)', () {
    test('يقرأ assets/data/quran-data.xml الحقيقي: 114 سورة، 30 جزءاً، 60 حزباً، 604 صفحة، 15 سجدة', () {
      final file = File(QuranMetadata.assetPath);
      expect(
        file.existsSync(),
        isTrue,
        reason: 'يجب توفر الملف ${QuranMetadata.assetPath} دون تعديل.',
      );

      final xml = file.readAsStringSync();
      // التأكد من بقاء الملف الأصلي غير معدّل (يسجل سجدة فصلت عند 38).
      expect(
        xml,
        contains('sura="41" aya="38" type="obligatory"'),
      );

      final metadata = QuranMetadata.parseTanzilXml(xml);
      expect(metadata.surahNames.length, 114);
      expect(metadata.revelationTypes.length, 114);
      expect(metadata.surahNameFor(1), 'الفاتحة');
      expect(metadata.surahNameFor(114), 'الناس');
      expect(metadata.revelationTypeFor(1), RevelationType.meccan);
      expect(metadata.revelationTypeFor(2), RevelationType.medinan);

      expect(metadata.juzStarts.length, 30);
      expect(metadata.juzStarts.first.number, 1);
      expect(metadata.juzStarts.last.number, 30);
      expect(metadata.juzForAyah(1, 1), 1);
      expect(metadata.juzForAyah(78, 1), 30);

      expect(metadata.hizbQuarters.length, 240);
      expect(metadata.hizbStarts.length, 60);
      expect(metadata.hizbStarts.first.number, 1);
      expect(metadata.hizbStarts.last.number, 60);
      expect(metadata.hizbForAyah(1, 1), (hizb: 1, quarter: 1));
      expect(metadata.hizbForAyah(2, 26), (hizb: 1, quarter: 2));

      expect(metadata.pageStarts.length, 604);
      expect(metadata.pageForAyah(1, 1), 1);
      expect(metadata.pageForAyah(114, 1), 604);
      expect(metadata.pageStartFor(1)?.surahNumber, 1);
      expect(metadata.pageStartFor(1)?.ayahNumber, 1);
      expect(metadata.pageStartFor(604)?.surahNumber, 112);
      expect(metadata.pageStartFor(604)?.ayahNumber, 1);
      expect(metadata.pageStartFor(0), isNull);
      expect(metadata.pageStartFor(605), isNull);

      expect(metadata.sajdas.length, 15);
      final obligatory = metadata.obligatorySajdas;
      final recommended = metadata.recommendedSajdas;
      expect(obligatory.length, 4);
      expect(recommended.length, 11);

      expect(
        obligatory.map((s) => s.refKey).toSet(),
        <String>{'32:15', '41:37', '53:62', '96:19'},
      );
      expect(metadata.sajdaForAyah(41, 37)?.isObligatory, isTrue);
      expect(metadata.sajdaForAyah(41, 38), isNull);
      expect(metadata.sajdaForAyah(7, 206)?.isObligatory, isFalse);
    });

    test('يحلل XML تجريبي بعلامات اقتباس مفردة ومزدوجة ويحسب النطاقات', () {
      final metadata = QuranMetadata.parseTanzilXml(_buildSyntheticTestXml());

      expect(metadata.revelationTypes.length, 114);
      expect(metadata.revelationTypeFor(1), RevelationType.meccan);
      expect(metadata.revelationTypeFor(2), RevelationType.medinan);
      expect(metadata.juzStarts.length, 30);
      expect(metadata.juzForAyah(1, 1), 1);
      expect(metadata.juzForAyah(2, 1), 1);
      expect(metadata.juzForAyah(2, 2), 2);
      expect(metadata.juzRangeForSurah(2, 5), (start: 1, end: 2));
    });

    test('يتعامل بأمان مع XML فارغ أو تالف دون انهيار', () {
      expect(QuranMetadata.parseTanzilXml('').isAvailable, isFalse);
      expect(QuranMetadata.parseTanzilXml('<broken>').isAvailable, isFalse);
    });

    testWidgets('يعرض علامة السجدة الواجبة عند فصلت 37 وليس 38 ويعرض تنبيه السورتين',
        (WidgetTester tester) async {
      final xml = File(QuranMetadata.assetPath).readAsStringSync();
      final quranRaw = File(QuranService.assetPath).readAsStringSync();
      final metadata = QuranMetadata.parseTanzilXml(xml);
      final doc = QuranService.parseTanzilText(quranRaw, metadata: metadata);

      // فتح سورة فصلت عند الآية 37
      final fussilat = doc.findByNumber(41)!;
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            surah: fussilat,
            initialFavorite: false,
            initialAyahQuery: '37',
            metadata: metadata,
            allSurahs: doc.surahs,
            service: _FakeQuranService(doc),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('سجدة واجبة'), findsOneWidget);
      expect(find.text('آية سجدة واجبة'), findsOneWidget);

      // التأكد أن الآية 38 لا تحمل علامة سجدة
      await tester.enterText(find.byType(TextField), '38');
      await tester.pumpAndSettle();
      expect(find.text('سجدة واجبة'), findsNothing);

      // تنبيه الصلاة الواجبة في سورة الضحى (93)
      final duha = doc.findByNumber(93)!;
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            key: const ValueKey<int>(93),
            surah: duha,
            initialFavorite: false,
            metadata: metadata,
            allSurahs: doc.surahs,
            service: _FakeQuranService(doc),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('الضحى والشرح سورة واحدة'),
        findsOneWidget,
      );
      expect(
        find.textContaining('الفيل وقريش'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('تحليل صيغة سورة|آية|نص والواجهات', () {
    test('قائمة أسماء السور تحتوي 114 اسماً فريداً', () {
      expect(QuranSurahNames.arabic.length, 114);
      expect(QuranSurahNames.arabic.toSet().length, 114);
      expect(QuranSurahNames.nameFor(1), 'الفاتحة');
      expect(QuranSurahNames.nameFor(114), 'الناس');
    });

    test('يتجاهل أسطر التعليقات (#) وBOM ويحفظ النص حرفياً', () {
      const sample = '\uFEFF'
          '# Tanzil sample notice line\r\n'
          '# https://tanzil.net\r\n'
          '\r\n'
          '1|1|نص تجريبي أول | علامة\r\n'
          '1|2|نص تجريبي ثانٍ\r\n'
          '# تعليق وسط الملف\r\n'
          '2|1|إِضَاءَةٌ تَجْرِيبِيَّةٌ\r\n';

      final doc = QuranService.parseTanzilText(sample);
      expect(doc.surahs.length, 2);
      expect(doc.totalAyahs, 3);
      expect(doc.noticeLines.length, 3);
      expect(doc.surahs[0].ayahs[0].text, 'نص تجريبي أول | علامة');
      expect(doc.surahs[0].ayahs[1].text, 'نص تجريبي ثانٍ');
      expect(doc.surahs[1].ayahs[0].text, 'إِضَاءَةٌ تَجْرِيبِيَّةٌ');
      expect(doc.surahs[1].search('اضاءه').matchCount, 1);
    });

    testWidgets('التبويبات الثلاثة والبحث العثماني والعلامات والسورة التالية/السابقة',
        (WidgetTester tester) async {
      final metadata = QuranMetadata.parseTanzilXml(_buildSyntheticTestXml());
      final doc = QuranService.parseTanzilText(
        '# Notice from https://tanzil.net\n'
        '1|1|ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ\n'
        '2|1|إِضَاءَةٌ تَجْرِيبِيَّةٌ\n'
        '2|2|وَيُقِيمُونَ ٱلصَّلَوٰةَ\n',
        metadata: metadata,
      );
      final fakeService = _FakeQuranService(doc);

      await tester.pumpWidget(
        _wrapRtl(QuranSurahListScreen(service: fakeService)),
      );
      await tester.pumpAndSettle();

      // التبويبات الأربعة
      expect(find.text('السور'), findsOneWidget);
      expect(find.text('الأجزاء'), findsOneWidget);
      expect(find.text('الأحزاب'), findsOneWidget);
      expect(find.text('المفضلة'), findsOneWidget);

      // بيانات السورة (الاسم، عدد الآيات، مكية/مدنية، الجزء)
      expect(find.text('سورة الفاتحة'), findsOneWidget);
      expect(find.text('سورة البقرة'), findsOneWidget);
      expect(find.textContaining('مكية'), findsWidgets);
      expect(find.textContaining('مدنية'), findsOneWidget);
      expect(find.textContaining('جزء 1–2'), findsOneWidget);
      expect(find.text('https://tanzil.net'), findsNothing);

      // تبويب الأجزاء يعرض 30 جزءاً من ملف البيانات
      await tester.tap(find.text('الأجزاء'));
      await tester.pumpAndSettle();
      expect(find.text('الجزء 1'), findsOneWidget);

      await tester.tap(find.text('السور'));
      await tester.pumpAndSettle();

      // بحث بدون تشكيل يعمل رغم الرسم العثماني (الصلاة)
      await tester.enterText(find.byType(TextField), 'الصلاة');
      await tester.pumpAndSettle();
      expect(find.text('الفاتحة'), findsNothing);
      expect(find.text('البقرة'), findsOneWidget);
      expect(find.text('آية 2'), findsOneWidget);

      // فتح الآية المطابقة مباشرة
      final baqarahTile = find.text('البقرة');
      await tester.ensureVisible(baqarahTile);
      await tester.pumpAndSettle();
      await tester.tap(baqarahTile);
      await tester.pumpAndSettle();

      expect(find.byType(QuranSurahDetailScreen), findsOneWidget);
      expect(find.text('وَيُقِيمُونَ ٱلصَّلَوٰةَ'), findsOneWidget);
      expect(find.text('https://tanzil.net'), findsNothing);

      // إضافة علامة على الآية
      final ayahBookmarkButtons = find.byIcon(Icons.bookmark_add_outlined);
      await tester.ensureVisible(ayahBookmarkButtons.last);
      await tester.tap(ayahBookmarkButtons.last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byIcon(Icons.bookmark_added_rounded), findsOneWidget);

      // إضافة السورة للمفضلة أيضاً
      final favButton = find.byIcon(Icons.bookmark_border_rounded);
      await tester.tap(favButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byIcon(Icons.bookmark_rounded), findsOneWidget);

      // الانتقال إلى السورة السابقة
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold)))
          .clearSnackBars();
      await tester.pumpAndSettle();
      final prevButton = find.text('السورة السابقة');
      await tester.ensureVisible(prevButton);
      await tester.pumpAndSettle();
      await tester.tap(prevButton);
      await tester.pumpAndSettle();
      expect(find.text('الفاتحة'), findsOneWidget);
      expect(find.text('ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ'), findsOneWidget);

      // الانتقال إلى السورة التالية
      final nextButton = find.text('السورة التالية');
      await tester.ensureVisible(nextButton);
      await tester.pumpAndSettle();
      await tester.tap(nextButton);
      await tester.pumpAndSettle();
      expect(find.text('البقرة'), findsOneWidget);

      final favs = await fakeService.loadFavorites();
      expect(favs.contains('quran_surah_2'), isTrue);
      final bookmarks = await fakeService.loadAyahBookmarks();
      expect(bookmarks.contains('2:2'), isTrue);
      final last = await fakeService.loadLastRead();
      expect(last?.entryId, 'quran_surah_2');

      // الرجوع والتحقق من زر "تابع القراءة" وتبويب المفضلة
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(find.text('تابع القراءة'), findsOneWidget);

      await tester.tap(find.text('المفضلة'));
      await tester.pumpAndSettle();
      expect(find.text('وَيُقِيمُونَ ٱلصَّلَوٰةَ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('يعرض تنبيهاً واضحاً عند غياب quran-data.xml بدون اختلاق بيانات',
        (WidgetTester tester) async {
      final doc = QuranService.parseTanzilText('1|1|نص تجريبي\n');
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahListScreen(service: _FakeQuranService(doc)),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('assets/data/quran-data.xml'),
        findsOneWidget,
      );
      await tester.tap(find.text('الأجزاء'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('assets/data/quran-data.xml'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('يتعامل بلطف عند غياب ملف القرآن بدون انهيار',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        _wrapRtl(
          const QuranSurahListScreen(
            service: _FakeQuranService(QuranDocument.empty),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'ملف القرآن (assets/data/quran-uthmani.txt) غير متوفر حالياً في هذه النسخة.',
        ),
        findsOneWidget,
      );
      expect(find.text('https://tanzil.net'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('الإعدادات تعرض مصدر القرآن بسطر مختصر ورابط tanzil.net فقط',
        (WidgetTester tester) async {
      final settings = SettingsController();
      await settings.load();

      await tester.pumpWidget(
        _wrapRtl(SettingsScreen(controller: settings)),
      );
      await tester.pumpAndSettle();

      final sourcesHeader = find.text('المصادر');
      await tester.scrollUntilVisible(sourcesHeader, 300);
      await tester.pumpAndSettle();

      expect(sourcesHeader, findsOneWidget);
      expect(find.text('نص القرآن: tanzil.net'), findsOneWidget);
      final link = find.text('https://tanzil.net');
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      expect(link, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('إكمال ميزات قسم القرآن (الأحزاب، الانتقال، الختمة، المشاركة، الوضع الليلي)', () {
    test('formatAyahForShare يحفظ نص الآية حرفياً مع اسم السورة ورقم الآية', () {
      final surah = QuranSurah(
        number: 1,
        name: 'الفاتحة',
        ayahs: <QuranAyah>[
          const QuranAyah(
            surahNumber: 1,
            ayahNumber: 2,
            text: 'ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ',
          ),
        ],
        normalizedAyahs: <String>[''],
        imlaeiAyahs: <String>[''],
      );
      expect(
        QuranService.formatAyahForShare(surah, surah.ayahs.first),
        'ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ ﴿٢﴾\nالفاتحة',
      );
    });

    testWidgets('تبويب الأحزاب والانتقال إلى صفحة ونسبة إنجاز الختمة',
        (WidgetTester tester) async {
      final xml = File(QuranMetadata.assetPath).readAsStringSync();
      final quranRaw = File(QuranService.assetPath).readAsStringSync();
      final metadata = QuranMetadata.parseTanzilXml(xml);
      final doc = QuranService.parseTanzilText(quranRaw, metadata: metadata);

      await tester.pumpWidget(
        _wrapRtl(QuranSurahListScreen(service: _FakeQuranService(doc))),
      );
      await tester.pumpAndSettle();

      // تبويب الأجزاء: التحقق من بطاقة الختمة وتحديث النسبة عند تحديد الجزء 1
      await tester.tap(find.text('الأجزاء'));
      await tester.pumpAndSettle();
      expect(find.text('0 / 30 (0%)'), findsOneWidget);

      final firstCheckbox = find.byType(Checkbox).first;
      await tester.ensureVisible(firstCheckbox);
      await tester.pumpAndSettle();
      await tester.tap(firstCheckbox);
      await tester.pumpAndSettle();
      expect(find.text('1 / 30 (3%)'), findsOneWidget);

      // تبويب الأحزاب (60 حزباً)
      await tester.tap(find.text('الأحزاب'));
      await tester.pumpAndSettle();
      final firstHizb = find.text('الحزب 1');
      expect(firstHizb, findsOneWidget);
      await tester.ensureVisible(firstHizb);
      await tester.pumpAndSettle();
      await tester.tap(firstHizb);
      await tester.pumpAndSettle();
      expect(find.byType(QuranSurahDetailScreen), findsOneWidget);
      expect(find.text('الفاتحة'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      // الانتقال إلى الصفحة 604 (سورة الإخلاص، آية 1)
      await tester.tap(find.byIcon(Icons.menu_book_rounded));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        '604',
      );
      await tester.tap(find.text('انتقال'));
      await tester.pumpAndSettle();
      expect(find.byType(QuranSurahDetailScreen), findsOneWidget);
      expect(find.text('الإخلاص'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('الانتقال لآية والوضع الليلي ونسخ/مشاركة الآية مع المرجع',
        (WidgetTester tester) async {
      final xml = File(QuranMetadata.assetPath).readAsStringSync();
      final quranRaw = File(QuranService.assetPath).readAsStringSync();
      final metadata = QuranMetadata.parseTanzilXml(xml);
      final doc = QuranService.parseTanzilText(quranRaw, metadata: metadata);
      final fatiha = doc.findByNumber(1)!;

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

      final settings = SettingsController();
      await settings.load();

      final sharedTexts = <String>[];
      final wakelockEvents = <bool>[];

      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            surah: fatiha,
            initialFavorite: false,
            metadata: metadata,
            allSurahs: doc.surahs,
            service: _FakeQuranService(doc),
            settingsController: settings,
            onShareAyah: (text) async => sharedTexts.add(text),
            onWakelockChanged: (enabled) async => wakelockEvents.add(enabled),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // إبقاء الشاشة مضاءة يعمل عند الدخول لشاشة قراءة القرآن
      expect(wakelockEvents, <bool>[true]);

      // الانتقال إلى الآية 2 داخل السورة (مع رفض رقم غير صالح أولاً)
      await tester.tap(find.byIcon(Icons.pin_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        '999',
      );
      await tester.tap(find.text('انتقال'));
      await tester.pumpAndSettle();
      expect(
        find.text('أدخل رقم آية صحيحاً ضمن هذه السورة.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        '2',
      );
      await tester.tap(find.text('انتقال'));
      await tester.pumpAndSettle();

      // تبديل الوضع الليلي عبر SettingsController
      expect(settings.themeMode, ThemeMode.light);
      await tester.tap(find.byIcon(Icons.dark_mode_outlined));
      await tester.pumpAndSettle();
      expect(settings.themeMode, ThemeMode.dark);
      expect(find.byIcon(Icons.light_mode_rounded), findsOneWidget);
      final scaffoldCtx = tester.element(find.byType(Scaffold));
      expect(Theme.of(scaffoldCtx).brightness, Brightness.dark);

      // نسخ الآية ومشاركتها عبر share_plus مع اسم السورة ورقمها
      final copyBtn = find.byTooltip('نسخ الآية').first;
      await tester.ensureVisible(copyBtn);
      await tester.pumpAndSettle();
      await tester.tap(copyBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        copiedTexts.last,
        '${fatiha.ayahs.first.text} ﴿١﴾\nالفاتحة',
      );

      ScaffoldMessenger.of(tester.element(find.byType(Scaffold)))
          .clearSnackBars();
      await tester.pumpAndSettle();
      final shareBtn = find.byTooltip('مشاركة الآية').first;
      await tester.ensureVisible(shareBtn);
      await tester.pumpAndSettle();
      await tester.tap(shareBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(sharedTexts.length, 1);
      expect(sharedTexts.single, '${fatiha.ayahs.first.text} ﴿١﴾\nالفاتحة');

      // إطفاء wakelock عند مغادرة التطبيق للخلفية وإعادته عند الرجوع (بتسلسل حالات Flutter الصحيح)
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(wakelockEvents.last, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(wakelockEvents.last, isTrue);

      // التحقق من إطفاء wakelock عند الخروج من شاشة القراءة + الوضع الليلي المحلي
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            key: const ValueKey<String>('local_night'),
            surah: fatiha,
            initialFavorite: false,
            metadata: metadata,
            allSurahs: doc.surahs,
            service: _FakeQuranService(doc),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(wakelockEvents.last, isFalse);

      await tester.tap(find.byIcon(Icons.dark_mode_outlined));
      await tester.pumpAndSettle();
      final localScaffoldCtx = tester.element(find.byType(Scaffold));
      expect(Theme.of(localScaffoldCtx).brightness, Brightness.dark);
      expect(tester.takeException(), isNull);
    });
  });

  group('خط Amiri Quran للآيات ورخصته في LicenseRegistry', () {
    test('ملف الخط موجود ومعرّف في pubspec.yaml ورخصته مسجلة في LicenseRegistry',
        () async {
      const fontAssetPath = 'assets/data/AmiriQuran-Regular.ttf';
      expect(File(fontAssetPath).existsSync(), isTrue);

      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('family: AmiriQuran'));
      expect(pubspec, contains('asset: $fontAssetPath'));
      expect(QuranService.quranFontFamily, 'AmiriQuran');

      registerAmiriQuranLicense();
      final entries = await LicenseRegistry.licenses.toList();
      final amiriEntries = entries.where(
        (entry) => entry.packages.contains('Amiri Quran'),
      );
      expect(amiriEntries, isNotEmpty);
      final licenseText = amiriEntries.first.paragraphs
          .map((paragraph) => paragraph.text)
          .join('\n');
      expect(licenseText, contains('SIL Open Font License, Version 1.1'));
      expect(licenseText, contains('The Amiri Project Authors'));
    });

    testWidgets('يُطبَّق خط AmiriQuran على نص الآيات فقط دون عنوان السورة',
        (WidgetTester tester) async {
      final doc = QuranService.parseTanzilText(
        '1|1|بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ\n',
      );
      final fatiha = doc.findByNumber(1)!;
      await tester.pumpWidget(
        _wrapRtl(
          QuranSurahDetailScreen(
            surah: fatiha,
            initialFavorite: false,
            allSurahs: doc.surahs,
            service: _FakeQuranService(doc),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SelectableText), findsNothing);
      final ayahWidget = tester.widget<Text>(
        find.text('بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ'),
      );
      expect(ayahWidget.style?.fontFamily, QuranService.quranFontFamily);

      final appBarTitle = tester.widget<Text>(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('الفاتحة'),
        ),
      );
      expect(appBarTitle.style?.fontFamily, isNot(QuranService.quranFontFamily));

      final headingTitle = tester.widget<Text>(
        find.descendant(
          of: find.byWidgetPredicate((w) => w is ScrollView),
          matching: find.text('سورة الفاتحة'),
        ),
      );
      expect(headingTitle.style?.fontFamily, QuranService.surahNamesFontFamily);
      expect(headingTitle.style?.letterSpacing, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('الإعدادات تحتوي على زر يفتح شاشة التراخيص',
        (WidgetTester tester) async {
      final settings = SettingsController();
      await settings.load();

      await tester.pumpWidget(
        _wrapRtl(SettingsScreen(controller: settings)),
      );
      await tester.pumpAndSettle();

      final licensesBtn = find.text('تراخيص الخطوط والمكتبات');
      await tester.scrollUntilVisible(licensesBtn, 300);
      await tester.ensureVisible(licensesBtn);
      await tester.pumpAndSettle();
      expect(licensesBtn, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
