import 'package:dawhat_alwilayah/core/text/arabic_normalizer.dart';
import 'package:dawhat_alwilayah/features/reader/reader_list_screen.dart';
import 'package:dawhat_alwilayah/features/reader/reader_service.dart';
import 'package:dawhat_alwilayah/l10n/app_localizations.dart';
import 'package:dawhat_alwilayah/models/reader_entry.dart';
import 'package:dawhat_alwilayah/models/section_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeReaderService extends ReaderService {
  const _FakeReaderService(this.entries);

  final List<ReaderEntry> entries;

  @override
  Future<List<ReaderEntry>> loadEntries(AppSectionId sectionId) async {
    return entries;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('تطبيع البحث العربي وتقسيم النصوص', () {
    test('يتجاهل التشكيل والتطويل واختلاف الهمزات والألف', () {
      expect(
        ArabicNormalizer.normalize('إِبْرَاهِيمُ وَآلُ أَحْمَدَ'),
        'ابراهيم وال احمد',
      );
      expect(
        ArabicNormalizer.normalize('مَسْؤُولِيَّةٌ — نَصٌّ تَجْرِيبِيٌّ'),
        'مسووليه — نص تجريبي',
      );
      expect(
        ArabicNormalizer.normalize('عَلَى قُرْءَانٍ'),
        'علي قرءان',
      );
      expect(
        ArabicNormalizer.normalize('بِئْر'),
        'بير',
      );
      expect(
        ArabicNormalizer.normalize('\uFEFFنَصّ\u200B\u200F تَجْرِيبِيّ'),
        'نص تجريبي',
      );
    });

    test('يقسم النص الطويل جداً إلى فقرات صغيرة بدون فقدان كلمات', () {
      final longParagraph = List<String>.filled(250, 'نص تجريبي طويل').join(' ');
      final chunks = ArabicNormalizer.splitIntoChunks(
        longParagraph,
        maxChunkLength: 300,
      );

      expect(chunks.length, greaterThan(5));
      for (final chunk in chunks) {
        expect(chunk.length, lessThanOrEqualTo(300));
      }
      expect(chunks.join(' '), longParagraph);
    });
  });

  group('خدمة القارئ والبحث', () {
    test('تحلل JSON وتبحث مع تجاهل التشكيل والهمزات', () {
      const jsonText = '''
      [
        {
          "id": "t1",
          "title": "أَوَّلُ عُنْوَانٍ تَجْرِيبِيٍّ",
          "text": "نص تجريبي لاختبار البحث",
          "source": "مصدر تجريبي"
        }
      ]
      ''';
      final items = ReaderService.parseJson(jsonText);
      expect(items.length, 1);

      final query = ArabicNormalizer.normalize('اول عنوان');
      expect(items.first.matchesNormalizedQuery(query), isTrue);
    });

    test('تحفظ المفضلة وحجم خط القارئ وآخر موضع قراءة', () async {
      const service = ReaderService();

      await service.saveFavorites(AppSectionId.duas, <String>{'dua_1'});
      final favs = await service.loadFavorites(AppSectionId.duas);
      expect(favs.contains('dua_1'), isTrue);

      await service.saveFontScale(1.45);
      final scale = await service.loadFontScale();
      expect(scale, closeTo(1.45, 0.001));

      await service.saveLastRead(AppSectionId.duas, 'dua_2', 180.5);
      final last = await service.loadLastRead(AppSectionId.duas);
      expect(last, isNotNull);
      expect(last!.entryId, 'dua_2');
      expect(last.scrollOffset, closeTo(180.5, 0.001));
    });
  });

  group('واجهات القارئ الموحد', () {
    testWidgets('البحث يتجاهل التشكيل والهمزات ويفتح القارئ مع المفضلة والتكبير',
        (WidgetTester tester) async {
      final fakeService = _FakeReaderService(<ReaderEntry>[
        ReaderEntry(
          id: 'e1',
          title: 'أَوَّلُ عُنْوَانٍ تَجْرِيبِيٍّ',
          text: 'نص تجريبي أول',
          source: 'مصدر 1',
        ),
        ReaderEntry(
          id: 'e2',
          title: 'إِشَارَةٌ أُخْرَى',
          text: 'نص تجريبي ثانٍ',
          source: 'مصدر 2',
        ),
      ]);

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
          home: ReaderListScreen(
            section: const SectionItem(
              id: AppSectionId.quran,
              icon: Icons.menu_book_rounded,
            ),
            service: fakeService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('أَوَّلُ عُنْوَانٍ تَجْرِيبِيٍّ'), findsOneWidget);
      expect(find.text('إِشَارَةٌ أُخْرَى'), findsOneWidget);

      // بحث بدون همزة ولا تشكيل
      await tester.enterText(find.byType(TextField), 'اول عنوان');
      await tester.pumpAndSettle();
      expect(find.text('أَوَّلُ عُنْوَانٍ تَجْرِيبِيٍّ'), findsOneWidget);
      expect(find.text('إِشَارَةٌ أُخْرَى'), findsNothing);

      // فتح العنصر بدون حوار تأكيد
      final firstEntry = find.text('أَوَّلُ عُنْوَانٍ تَجْرِيبِيٍّ');
      await tester.ensureVisible(firstEntry);
      await tester.tap(firstEntry);
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('نص تجريبي أول'), findsOneWidget);
      expect(find.text('حجم خط القارئ: 100%'), findsOneWidget);

      // تكبير الخط
      final zoomIn = find.byIcon(Icons.add_circle_outline_rounded);
      await tester.ensureVisible(zoomIn);
      await tester.tap(zoomIn);
      await tester.pumpAndSettle();
      expect(find.text('حجم خط القارئ: 115%'), findsOneWidget);

      // إضافة للمفضلة
      final favButton = find.byIcon(Icons.bookmark_border_rounded);
      await tester.ensureVisible(favButton);
      await tester.tap(favButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byIcon(Icons.bookmark_rounded), findsOneWidget);

      final savedFavs = await fakeService.loadFavorites(AppSectionId.quran);
      expect(savedFavs.contains('e1'), isTrue);

      final lastRead = await fakeService.loadLastRead(AppSectionId.quran);
      expect(lastRead?.entryId, 'e1');
    });
  });
}
