import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../core/location/global_location_service.dart';
import '../../core/prayer/jafari_prayer_calculator.dart';
import '../../core/prayer/prayer_time_labels.dart';
import '../../core/prayer/timezone_helper.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/strings_ar.dart';
import '../../models/city_location.dart';
import '../prayer/prayer_controller.dart';
import 'prayer_notification_settings.dart';

/// عنصر إشعار مُخطَّط لوقت صلاة معين (دالة نقية قابلة للاختبار بدون منصة أندرويد).
class ScheduledPrayerAlert {
  const ScheduledPrayerAlert({
    required this.id,
    required this.prayerType,
    required this.scheduledUtc,
    required this.isReminder,
    required this.reminderMinutes,
    required this.title,
    required this.body,
  });

  final int id;
  final PrayerTimeType prayerType;
  final DateTime scheduledUtc;
  final bool isReminder;
  final int reminderMinutes;
  final String title;
  final String body;
}

/// خدمة جدولة تنبيهات الصلاة بدون إنترنت مع إعادة الجدولة عند تغير الموقع أو المنطقة الزمنية.
class PrayerNotificationService {
  PrayerNotificationService._();

  static const String _channelId = 'dawhat_prayer_alerts';
  static const String _channelName = 'تنبيهات أوقات الصلاة';
  static const String _channelDescription = 'تنبيهات محلية بدون إنترنت لأوقات الصلاة';
  static const int scheduleDaysAhead = 7;

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static bool _isRescheduling = false;
  static bool _reschedulePending = false;
  static Future<void>? _activeReschedule;

  /// خطاف اختياري لإعادة جدولة تذكيرات أخرى (مثل الورد اليومي) بعد إلغاء إشعارات الصلاة.
  static Future<void> Function()? onAfterCancelAll;

  static Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    try {
      TimezoneHelper.ensureInitialized();
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidInit);
      await _plugin.initialize(initSettings);
      _initialized = true;
    } catch (_) {
      // في بيئة الاختبار أو المنصات غير المدعومة يستمر التطبيق بدون انهيار.
    }
  }

  static Future<bool> requestPermissions() async {
    await initialize();
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android == null) {
        return true;
      }
      final notifGranted = await android.requestNotificationsPermission();
      await android.requestExactAlarmsPermission();
      return notifGranted ?? true;
    } catch (_) {
      return false;
    }
  }

  /// يطلب إذن الإشعارات فقط (Android 13+) دون فتح إعدادات المنبّه الدقيق.
  static Future<bool> requestNotificationPermissionOnly() async {
    await initialize();
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android == null) {
        return true;
      }
      final notifGranted = await android.requestNotificationsPermission();
      return notifGranted ?? true;
    } catch (_) {
      return false;
    }
  }

  /// دالة نقية لبناء خطة التنبيهات للأيام القادمة مع مراعاة التوقيت الصيفي والتذكير المسبق.
  static List<ScheduledPrayerAlert> buildSchedulePlan({
    required CityLocation location,
    required PrayerNotificationSettings settings,
    required Map<PrayerTimeType, int> minuteAdjustments,
    required DateTime referenceNowUtc,
    AppStrings strings = const StringsAr(),
    int daysAhead = scheduleDaysAhead,
  }) {
    if (!location.isValidCoordinates || !settings.hasAnyEnabled) {
      return const <ScheduledPrayerAlert>[];
    }

    TimezoneHelper.ensureInitialized();
    final cityNow = TimezoneHelper.localNowForLocation(
      location: location,
      referenceNow: referenceNowUtc,
    );
    final alerts = <ScheduledPrayerAlert>[];

    for (int dayOffset = 0; dayOffset < daysAhead; dayOffset++) {
      final day = DateTime(cityNow.year, cityNow.month, cityNow.day + dayOffset);
      final nextDay =
          DateTime(cityNow.year, cityNow.month, cityNow.day + dayOffset + 1);
      final offsetHours = TimezoneHelper.offsetHoursForLocationAndDate(
        location: location,
        date: day,
      );
      final tomorrowOffsetHours = TimezoneHelper.offsetHoursForLocationAndDate(
        location: location,
        date: nextDay,
      );
      final times = JafariPrayerCalculator.calculate(
        date: day,
        latitude: location.latitude,
        longitude: location.longitude,
        timezoneOffsetHours: offsetHours,
        tomorrowTimezoneOffsetHours: tomorrowOffsetHours,
        minuteAdjustments: minuteAdjustments,
      );

      for (final type in PrayerTimeType.values) {
        if (!settings.isEnabled(type)) {
          continue;
        }
        final wallTime = times[type];
        final exactUtc = _toUtcInstant(
          wallTime: wallTime,
          location: location,
          offsetHours: offsetHours,
        );
        final prayerLabel = prayerTimeLabel(strings, type);
        final hh = wallTime.hour.toString().padLeft(2, '0');
        final mm = wallTime.minute.toString().padLeft(2, '0');
        final baseId = 1000 + dayOffset * 20 + type.index * 2;

        if (exactUtc.isAfter(referenceNowUtc)) {
          alerts.add(
            ScheduledPrayerAlert(
              id: baseId,
              prayerType: type,
              scheduledUtc: exactUtc,
              isReminder: false,
              reminderMinutes: 0,
              title: prayerLabel,
              body: '${strings.notifExactBody} ($hh:$mm)',
            ),
          );
        }

        final remMin = settings.reminderMinutesBefore;
        if (remMin > 0) {
          final remUtc = exactUtc.subtract(Duration(minutes: remMin));
          if (remUtc.isAfter(referenceNowUtc)) {
            alerts.add(
              ScheduledPrayerAlert(
                id: baseId + 1,
                prayerType: type,
                scheduledUtc: remUtc,
                isReminder: true,
                reminderMinutes: remMin,
                title: '$prayerLabel ($remMin ${strings.prayerMinutesUnit})',
                body: '${strings.notifReminderBody} ($hh:$mm)',
              ),
            );
          }
        }
      }
    }

    return alerts;
  }

  static DateTime _toUtcInstant({
    required DateTime wallTime,
    required CityLocation location,
    required double offsetHours,
  }) {
    final tzId = location.timeZoneId;
    if (!location.isGps && tzId != null && tzId.isNotEmpty) {
      try {
        final tzLoc = tz.getLocation(tzId);
        return tz.TZDateTime(
          tzLoc,
          wallTime.year,
          wallTime.month,
          wallTime.day,
          wallTime.hour,
          wallTime.minute,
        ).toUtc();
      } catch (_) {
        // نستخدم فرق الساعات المحسوب كبديل آمن.
      }
    }
    final wallAsUtc = DateTime.utc(
      wallTime.year,
      wallTime.month,
      wallTime.day,
      wallTime.hour,
      wallTime.minute,
    );
    return wallAsUtc.subtract(Duration(minutes: (offsetHours * 60).round()));
  }

  /// يعيد جدولة كل التنبيهات من التخزين المحلي (مفيد عند الإقلاع، العودة من الخلفية، أو تغير الموقع).
  static Future<void> rescheduleFromStorage() async {
    if (_isRescheduling) {
      _reschedulePending = true;
      await _activeReschedule;
      return;
    }
    _isRescheduling = true;
    final run = _runRescheduleLoop();
    _activeReschedule = run;
    try {
      await run;
    } finally {
      _isRescheduling = false;
      _activeReschedule = null;
    }
  }

  static Future<void> _runRescheduleLoop() async {
    await initialize();
    do {
      _reschedulePending = false;
      try {
        final location =
            await const GlobalLocationService().loadSavedLocation();
        final settings = await PrayerNotificationSettings.load();
        if (location == null || !settings.hasAnyEnabled) {
          await _plugin.cancelAll();
          continue;
        }

        final prefs = await SharedPreferences.getInstance();
        final adjustments = <PrayerTimeType, int>{};
        for (final type in PrayerTimeType.values) {
          adjustments[type] =
              (prefs.getInt('${PrayerController.adjustPrefix}${type.name}') ??
                      0)
                  .clamp(-30, 30);
        }

        final alerts = buildSchedulePlan(
          location: location,
          settings: settings,
          minuteAdjustments: adjustments,
          referenceNowUtc: DateTime.now().toUtc(),
        );

        await _plugin.cancelAll();

        final scheduleMode = await _resolveScheduleMode();

        const details = NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDescription,
            importance: Importance.high,
            priority: Priority.high,
          ),
        );

        final scheduleNowUtc = DateTime.now().toUtc();
        for (final alert in alerts) {
          if (_reschedulePending) {
            break;
          }
          if (!alert.scheduledUtc.isAfter(scheduleNowUtc)) {
            continue;
          }
          await _plugin.zonedSchedule(
            alert.id,
            alert.title,
            alert.body,
            tz.TZDateTime.from(alert.scheduledUtc, tz.UTC),
            details,
            androidScheduleMode: scheduleMode,
          );
        }
      } catch (_) {
        // في حال عدم توفر صلاحيات أو في بيئة الاختبار يستمر التطبيق بدون توقف.
      }
      final hook = onAfterCancelAll;
      if (hook != null) {
        try {
          await hook();
        } catch (_) {
          // يستمر التطبيق بدون توقف.
        }
      }
    } while (_reschedulePending);
  }

  static Future<AndroidScheduleMode> _resolveScheduleMode() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final canExact = await android?.canScheduleExactNotifications() ?? false;
    return canExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
  }

  /// يجدول تذكيراً يومياً مكرراً على قناة مستقلة باستخدام نفس ملحق الإشعارات دون تكرار.
  static Future<void> scheduleDailyReminder({
    required int id,
    required String channelId,
    required String channelName,
    required String channelDescription,
    required int hour,
    required int minute,
    required String title,
    required String body,
  }) async {
    await initialize();
    try {
      await _plugin.cancel(id);
      final now = DateTime.now();
      var scheduledLocal = DateTime(now.year, now.month, now.day, hour, minute);
      if (!scheduledLocal.isAfter(now)) {
        scheduledLocal = scheduledLocal.add(const Duration(days: 1));
      }
      final scheduledTz = tz.TZDateTime.from(scheduledLocal.toUtc(), tz.UTC);

      final scheduleMode = await _resolveScheduleMode();

      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: channelDescription,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
      );
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        scheduledTz,
        details,
        androidScheduleMode: scheduleMode,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {
      // في بيئة الاختبار أو عند رفض الإذن يستمر التطبيق بدون انهيار.
    }
  }

  static Future<void> cancelById(int id) async {
    await initialize();
    try {
      await _plugin.cancel(id);
    } catch (_) {
      // تجاهل الأخطاء على المنصات غير المدعومة.
    }
  }

  static Future<void> cancelAll() async {
    await initialize();
    try {
      await _plugin.cancelAll();
      final hook = onAfterCancelAll;
      if (hook != null) {
        await hook();
      }
    } catch (_) {
      // تجاهل الأخطاء على المنصات غير المدعومة.
    }
  }
}
