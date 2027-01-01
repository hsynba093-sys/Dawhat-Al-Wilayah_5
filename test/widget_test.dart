import 'package:dawhat_alwilayah/app.dart';
import 'package:dawhat_alwilayah/core/theme/app_theme.dart';
import 'package:dawhat_alwilayah/features/home/home_screen.dart';
import 'package:dawhat_alwilayah/features/settings/settings_controller.dart';
import 'package:dawhat_alwilayah/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('شاشة البداية تنتقل إلى الرئيسية وتعرض الأقسام الستة والبنر',
      (WidgetTester tester) async {
    final controller = SettingsController();
    await controller.load();

    await tester.pumpWidget(
      DawhatAlWilayahApp(settingsController: controller),
    );
    await tester.pump();

    expect(find.text('دوحة الولاية'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();

    expect(find.text('بطاقة تجريبية'), findsOneWidget);
    expect(find.text('نص تجريبي'), findsOneWidget);
    expect(find.text('القرآن'), findsOneWidget);
    expect(find.text('الأدعية'), findsOneWidget);
    expect(find.text('الزيارات'), findsOneWidget);
    expect(find.text('الأذكار'), findsOneWidget);
    expect(find.text('التسبيح'), findsOneWidget);
    expect(find.text('أوقات الصلاة'), findsOneWidget);

    final BuildContext homeContext = tester.element(find.text('القرآن'));
    expect(Directionality.of(homeContext), TextDirection.rtl);
  });

  testWidgets('الضغط على زر القرآن يفتح قائمة السور بدون حوار تأكيد',
      (WidgetTester tester) async {
    final controller = SettingsController();
    await controller.load();

    await tester.pumpWidget(
      DawhatAlWilayahApp(settingsController: controller),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();

    final quranButton = find.text('القرآن');
    await tester.ensureVisible(quranButton);
    await tester.tap(quranButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.text('ابحث باسم السورة أو رقمها أو نص الآيات...'),
      findsOneWidget,
    );
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('الإعدادات تحفظ الوضع الداكن وتدعم التراجع وتؤكد إعادة الضبط',
      (WidgetTester tester) async {
    final controller = SettingsController();
    await controller.load();

    await tester.pumpWidget(
      DawhatAlWilayahApp(settingsController: controller),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();

    final settingsIcon = find.byIcon(Icons.settings_rounded);
    await tester.ensureVisible(settingsIcon);
    await tester.tap(settingsIcon);
    await tester.pumpAndSettle();

    // تفعيل الوضع الداكن وظهور رسالة "تراجع"
    final darkOption = find.text('داكن');
    await tester.ensureVisible(darkOption);
    await tester.tap(darkOption);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(controller.themeMode, ThemeMode.dark);
    expect(find.text('تراجع'), findsOneWidget);

    // تجربة زر "تراجع"
    final undoButton = find.text('تراجع');
    await tester.ensureVisible(undoButton);
    await tester.tap(undoButton);
    await tester.pumpAndSettle();
    expect(controller.themeMode, ThemeMode.light);

    // تفعيل الوضع الداكن والتأكد من حفظه في SharedPreferences
    await tester.ensureVisible(darkOption);
    await tester.tap(darkOption);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_mode'), 'dark');

    // إزالة رسالة "تراجع" والتمرير لأسفل حتى لا يغطي أي عنصر زر إعادة الضبط في الاختبار
    tester
        .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
        .removeCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();

    // تجربة حوار التأكيد "نعم / لا" قبل إعادة الضبط
    final resetButton = find.text('إعادة ضبط الإعدادات');
    await tester.ensureVisible(resetButton);
    await tester.tap(resetButton);
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('نعم'), findsOneWidget);
    expect(find.text('لا'), findsOneWidget);

    // عند اختيار "لا" تبقى الإعدادات كما هي
    final noButton = find.text('لا');
    await tester.ensureVisible(noButton);
    await tester.tap(noButton);
    await tester.pumpAndSettle();
    expect(controller.themeMode, ThemeMode.dark);
  });

  test('SettingsController يحفظ ويعيد ضبط حجم الخط', () async {
    final controller = SettingsController();
    await controller.load();

    expect(controller.fontScale, 1.0);

    await controller.setFontScale(1.15);
    expect(controller.fontScale, 1.15);

    final reloaded = SettingsController();
    await reloaded.load();
    expect(reloaded.fontScale, 1.15);

    await reloaded.reset();
    expect(reloaded.fontScale, 1.0);
    expect(reloaded.themeMode, ThemeMode.light);
  });

  testWidgets('عناصر ListTile في الرئيسية داخل Material مباشر بدون خلفية حاجبة',
      (WidgetTester tester) async {
    final controller = SettingsController();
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
        theme: AppTheme.light(),
        home: HomeScreen(settingsController: controller),
      ),
    );
    await tester.pumpAndSettle();

    final lastToolTile = find.text('المفضلة الموحدة');
    await tester.scrollUntilVisible(
      lastToolTile,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    final listTiles = find.byType(ListTile);
    expect(listTiles, findsNWidgets(4));

    for (final element in tester.elementList(listTiles)) {
      bool foundMaterial = false;
      element.visitAncestorElements((ancestor) {
        final widget = ancestor.widget;
        if (widget is Material) {
          foundMaterial = true;
          return false;
        }
        if (widget is ColoredBox) {
          expect(widget.color, Colors.transparent);
        }
        if (widget is DecoratedBox) {
          final decoration = widget.decoration;
          if (decoration is BoxDecoration) {
            expect(
              decoration.color == null ||
                  decoration.color == Colors.transparent,
              isTrue,
            );
            expect(decoration.gradient, isNull);
          }
        }
        return true;
      });
      expect(foundMaterial, isTrue);
    }

    expect(tester.takeException(), isNull);
  });
}
