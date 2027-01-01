import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'core/location/location_controller.dart';
import 'core/prayer/timezone_helper.dart';
import 'features/notifications/prayer_notification_service.dart';
import 'features/onboarding/onboarding_service.dart';
import 'features/quran/quran_reading_service.dart';
import 'features/settings/settings_controller.dart';

/// يسجل إشعار حقوق ورخصة خط Amiri Quran (المأخوذة حرفياً من بيانات ملف الخط) في شاشة التراخيص.
/// عند رفع ملف assets/data/OFL.txt لاحقاً يمكن ربط النص الكامل للرخصة به مباشرة.
void registerAmiriQuranLicense() {
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(
      <String>['Amiri Quran'],
      'Copyright 2010-2022 The Amiri Project Authors '
      '(https://github.com/aliftype/amiri).\n\n'
      'This Font Software is licensed under the SIL Open Font License, '
      'Version 1.1. This license is available with a FAQ at: '
      'https://openfontlicense.org',
    );
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerAmiriQuranLicense();
  TimezoneHelper.ensureInitialized();
  PrayerNotificationService.onAfterCancelAll =
      QuranReadingService.rescheduleWirdReminderFromStorage;
  final settingsController = SettingsController();
  final locationController = LocationController();
  final onboardingSeen = await const OnboardingService().hasSeenWelcome();
  await Future.wait<void>(<Future<void>>[
    settingsController.load(),
    locationController.load(),
    PrayerNotificationService.initialize(),
  ]);
  await PrayerNotificationService.rescheduleFromStorage();
  runApp(
    DawhatAlWilayahApp(
      settingsController: settingsController,
      locationController: locationController,
      showWelcome: !onboardingSeen,
    ),
  );
}
