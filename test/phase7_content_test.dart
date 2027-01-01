import 'package:dawhat_alwilayah/core/text/arabic_normalizer.dart';
import 'package:dawhat_alwilayah/core/theme/app_theme.dart';
import 'package:dawhat_alwilayah/features/home/banner_service.dart';
import 'package:dawhat_alwilayah/features/home/widgets/banner_card.dart';
import 'package:dawhat_alwilayah/features/reader/reader_detail_screen.dart';
import 'package:dawhat_alwilayah/l10n/app_localizations.dart';
import 'package:dawhat_alwilayah/models/banner_item.dart';
import 'package:dawhat_alwilayah/models/reader_entry.dart';
import 'package:dawhat_alwilayah/models/section_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ThousandBannerService extends BannerService {
  const _ThousandBannerService(this.items);

  final List<BannerItem> items;

  @override
  Future<List<BannerItem>> loadItems() async => items;
}

Widget _wrapArabic(Widget child) {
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

  group('المرحلة 7: حالة التدقيق والبنر الكبير والبحث', () {
    test('تحليل review_status في ReaderEntry وBannerItem متوافق مع الملفات القديمة',
        () {
      final verified = ReaderEntry.fromJson(const <String, dynamic>{
        'id': 'e1',
        'title': 'عنوان تجريبي',
        'text': 'نص تجريبي',
        'source': 'مصدر تجريبي',
        'review_status': 'verified',
      });
      expect(verified.reviewStatus, 'verified');

      final pending = ReaderEntry.fromJson(const <String, dynamic>{
        'id': 'e2',
        'title': 'عنوان',
        'text': 'نص',
        'source': 'مصدر',
        'review_status': ' PENDING ',
      });
      expect(pending.reviewStatus, 'pending');

      final legacy = ReaderEntry.fromJson(const <String, dynamic>{
        'id': 'e3',
        'title': 'عنوان',
        'text': 'نص',
        'source': 'مصدر',
      });
      expect(legacy.reviewStatus, isEmpty);

      final invalid = BannerItem.fromJson(const <String, dynamic>{
        'id': 'b1',
        'text': 'نص تجريبي',
        'author': '',
        'source': 'مصدر',
        'review_status': 'unknown',
      });
      expect(invalid.reviewStatus, isEmpty);
    });

    testWidgets('شاشة تفاصيل القارئ تعرض المصدر وحالة التدقيق',
        (WidgetTester tester) async {
      final entry = ReaderEntry(
        id: 'doc_1',
        title: 'عنوان تجريبي',
        text: 'نص تجريبي للعرض داخل القارئ الموحد.',
        source: 'مصدر موثق تجريبي',
        reviewStatus: 'draft',
      );

      await tester.pumpWidget(
        _wrapArabic(
          ReaderDetailScreen(
            sectionId: AppSectionId.guide,
            entry: entry,
            initialFavorite: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('المصدر: مصدر موثق تجريبي'), findsOneWidget);
      expect(find.text('حالة التدقيق: مسودة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('البنر يتحمل 1000 عنصر ويتبدل بعد 10 ثوان بدون أخطاء',
        (WidgetTester tester) async {
      final items = List<BannerItem>.generate(
        1000,
        (i) => BannerItem(
          id: 'b_$i',
          text: 'نص تجريبي ${i + 1}',
          author: '',
          source: 'مصدر ${i + 1}',
          reviewStatus: 'draft',
        ),
      );

      await tester.pumpWidget(
        _wrapArabic(
          Scaffold(
            body: BannerCard(service: _ThousandBannerService(items)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1 / 1000'), findsOneWidget);
      expect(find.text('نص تجريبي 1'), findsOneWidget);

      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      expect(find.text('2 / 1000'), findsOneWidget);
      expect(find.text('نص تجريبي 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('البحث العربي يعثر على الكلمة بدون تشكيل أو همزات', () {
      final entry = ReaderEntry(
        id: 'n1',
        title: 'إِضَاءَةٌ تَجْرِيبِيَّةٌ',
        text: 'أَوَّلُ نَصٍّ مُتَكَرِّرٍ لِلِاخْتِبَارِ',
        source: 'المصدر الأول',
        reviewStatus: 'pending',
      );
      final query = ArabicNormalizer.normalize('اضاءه اول للاختبار');
      final parts = query.split(' ');
      expect(entry.matchesNormalizedQuery(parts[0]), isTrue);
      expect(entry.matchesNormalizedQuery(parts[1]), isTrue);
      expect(entry.matchesNormalizedQuery(parts[2]), isTrue);
    });
  });
}
