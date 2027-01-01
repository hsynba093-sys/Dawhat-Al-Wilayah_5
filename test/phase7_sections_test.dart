import 'dart:io';

import 'package:dawhat_alwilayah/core/theme/app_theme.dart';
import 'package:dawhat_alwilayah/features/home/home_screen.dart';
import 'package:dawhat_alwilayah/features/reader/reader_list_screen.dart';
import 'package:dawhat_alwilayah/features/reader/reader_service.dart';
import 'package:dawhat_alwilayah/features/search/global_search_service.dart';
import 'package:dawhat_alwilayah/features/settings/settings_controller.dart';
import 'package:dawhat_alwilayah/l10n/app_localizations.dart';
import 'package:dawhat_alwilayah/models/section_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('أقسام المرحلة السابعة (الروايات، الأعمال، عدد الركعات، الدليل)', () {
    const expectedSections = <(AppSectionId id, String label, String asset)>[
      (AppSectionId.narrations, 'الروايات', 'assets/data/narrations.json'),
      (AppSectionId.deeds, 'الأعمال', 'assets/data/deeds.json'),
      (AppSectionId.rakaat, 'عدد الركعات', 'assets/data/rakaat.json'),
      (AppSectionId.guide, 'الدليل', 'assets/data/guide.json'),
    ];

    test('مسارات JSON والبحث الشامل تشمل الأقسام الأربعة وملفاتها سليمة', () {
      for (final (id, _, asset) in expectedSections) {
        expect(ReaderService.assetPathFor(id), asset);
        expect(GlobalSearchService.textSections, contains(id));

        final raw = File(asset).readAsStringSync();
        final entries = ReaderService.parseJson(raw);
        expect(entries, isNotEmpty);
        for (final entry in entries) {
          expect(entry.id.trim(), isNotEmpty);
          expect(entry.title.trim(), isNotEmpty);
          expect(entry.text.trim(), isNotEmpty);
          expect(entry.source.trim(), isNotEmpty);
        }
      }
    });

    testWidgets('كل زر من الأزرار الأربعة يظهر في الرئيسية ويفتح شاشته',
        (WidgetTester tester) async {
      final settingsController = SettingsController();
      await settingsController.load();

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
          theme: AppTheme.light(),
          home: HomeScreen(settingsController: settingsController),
        ),
      );
      await tester.pumpAndSettle();

      for (final (id, label, _) in expectedSections) {
        final button = find.text(label);
        await tester.scrollUntilVisible(
          button,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        expect(button, findsOneWidget);

        await tester.tap(button);
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(ReaderListScreen), findsOneWidget);
        expect(find.text(label), findsOneWidget);
        expect(
          find.text('ابحث في العنوان أو النص أو المصدر...'),
          findsOneWidget,
        );

        final backButton = find.byType(BackButton);
        await tester.ensureVisible(backButton);
        await tester.tap(backButton);
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(
          SectionItem.librarySections.any((section) => section.id == id),
          isTrue,
        );
      }

      expect(tester.takeException(), isNull);
    });
  });
}
