import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/location/location_controller.dart';
import 'core/theme/app_theme.dart';
import 'features/notifications/prayer_notification_service.dart';
import 'features/settings/settings_controller.dart';
import 'features/splash/splash_screen.dart';
import 'l10n/app_localizations.dart';

/// الجذر الرئيسي لتطبيق دوحة الولاية.
class DawhatAlWilayahApp extends StatefulWidget {
  const DawhatAlWilayahApp({
    super.key,
    required this.settingsController,
    this.locationController,
    this.showWelcome = false,
  });

  final SettingsController settingsController;
  final LocationController? locationController;
  final bool showWelcome;

  @override
  State<DawhatAlWilayahApp> createState() => _DawhatAlWilayahAppState();
}

class _DawhatAlWilayahAppState extends State<DawhatAlWilayahApp>
    with WidgetsBindingObserver {
  late final LocationController _locationController;
  late final bool _ownsLocationController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownsLocationController = widget.locationController == null;
    _locationController = widget.locationController ?? LocationController();
    if (_ownsLocationController) {
      _locationController.load();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // إعادة الجدولة عند العودة للتطبيق لضمان مواكبة أي تغيير في المنطقة الزمنية أو التوقيت الصيفي.
      PrayerNotificationService.rescheduleFromStorage();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_ownsLocationController) {
      _locationController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.settingsController,
      builder: (context, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          onGenerateTitle: (context) => context.l10n.appName,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: widget.settingsController.themeMode,
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) {
            final mediaQuery = MediaQuery.of(context);
            return MediaQuery(
              data: mediaQuery.copyWith(
                textScaler:
                    TextScaler.linear(widget.settingsController.fontScale),
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: SplashScreen(
            settingsController: widget.settingsController,
            locationController: _locationController,
            showWelcome: widget.showWelcome,
          ),
        );
      },
    );
  }
}
