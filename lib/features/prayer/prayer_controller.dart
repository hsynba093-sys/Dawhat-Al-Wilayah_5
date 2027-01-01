import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/location/global_location_service.dart';
import '../../core/location/location_controller.dart';
import '../../core/prayer/jafari_prayer_calculator.dart';
import '../../core/prayer/timezone_helper.dart';
import '../../models/city_location.dart';

/// وحدة التحكم بأوقات الصلاة وتعديلات الدقائق والتوقيت الصيفي، مرتبطة بخدمة الموقع الموحدة.
class PrayerController extends ChangeNotifier {
  PrayerController({
    LocationController? locationController,
    GlobalLocationService? locationService,
    this.onScheduleInputsChanged,
  })  : _ownsLocationController = locationController == null,
        _locationController = locationController ??
            LocationController(service: locationService) {
    _locationController.addListener(_onLocationChanged);
  }

  static const int minAdjustMinutes = -30;
  static const int maxAdjustMinutes = 30;
  static const String adjustPrefix = 'prayer_adj_';

  final bool _ownsLocationController;
  final LocationController _locationController;
  final Future<void> Function()? onScheduleInputsChanged;

  Map<PrayerTimeType, int> _adjustments = <PrayerTimeType, int>{};
  String? _cacheKey;
  DailyPrayerTimes? _cachedTimes;
  String? _tomorrowCacheKey;
  DailyPrayerTimes? _cachedTomorrowTimes;
  bool _isInitializing = false;
  bool _disposed = false;
  String? _lastScheduledLocationSignature;

  LocationController get locationController => _locationController;
  CityLocation? get location => _locationController.location;
  Map<PrayerTimeType, int> get adjustments =>
      Map<PrayerTimeType, int>.unmodifiable(_adjustments);
  bool get isLoadingGps => _locationController.isLoadingGps;

  int adjustmentFor(PrayerTimeType type) => _adjustments[type] ?? 0;

  bool get hasAnyAdjustment => _adjustments.values.any((v) => v != 0);

  static String? _scheduleSignature(CityLocation? loc) {
    if (loc == null || !loc.isValidCoordinates) {
      return null;
    }
    return '${loc.stableId}|${loc.latitude}|${loc.longitude}|'
        '${loc.timezoneOffsetHours}|${loc.timeZoneId ?? ''}|'
        '${loc.isGps}|${loc.isManualCoords}';
  }

  void _invalidateCache() {
    _cacheKey = null;
    _cachedTimes = null;
    _tomorrowCacheKey = null;
    _cachedTomorrowTimes = null;
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _onLocationChanged() {
    if (_disposed) {
      return;
    }
    _invalidateCache();
    _safeNotify();
    final nextSignature = _scheduleSignature(location);
    if (nextSignature == _lastScheduledLocationSignature) {
      return;
    }
    _lastScheduledLocationSignature = nextSignature;
    if (!_isInitializing) {
      onScheduleInputsChanged?.call();
    }
  }

  double _offsetForLocationAndDate(CityLocation loc, DateTime date) {
    return TimezoneHelper.offsetHoursForLocationAndDate(
      location: loc,
      date: date,
    );
  }

  DailyPrayerTimes? timesForDate(DateTime date) {
    final loc = location;
    if (loc == null || !loc.isValidCoordinates) {
      return null;
    }
    final offset = _offsetForLocationAndDate(loc, date);
    final tomorrowDate = DateTime(date.year, date.month, date.day + 1);
    final tomorrowOffset = _offsetForLocationAndDate(loc, tomorrowDate);
    final key =
        '${loc.stableId}_${date.year}-${date.month}-${date.day}_${offset}_$tomorrowOffset';
    if (_cacheKey == key && _cachedTimes != null) {
      return _cachedTimes;
    }
    final calculated = JafariPrayerCalculator.calculate(
      date: date,
      latitude: loc.latitude,
      longitude: loc.longitude,
      timezoneOffsetHours: offset,
      tomorrowTimezoneOffsetHours: tomorrowOffset,
      minuteAdjustments: _adjustments,
    );
    _cacheKey = key;
    _cachedTimes = calculated;
    return calculated;
  }

  NextPrayerInfo? nextPrayerFrom(
    DateTime now, {
    DailyPrayerTimes? precomputedToday,
  }) {
    final loc = location;
    if (loc == null || !loc.isValidCoordinates) {
      return null;
    }
    final cityNow = TimezoneHelper.localNowForLocation(
      location: loc,
      referenceNow: now,
    );
    final today = precomputedToday ?? timesForDate(cityNow);
    final tomorrowDate = DateTime(cityNow.year, cityNow.month, cityNow.day + 1);
    final tomorrowOffset = _offsetForLocationAndDate(loc, tomorrowDate);
    final afterTomorrowDate =
        DateTime(cityNow.year, cityNow.month, cityNow.day + 2);
    final afterTomorrowOffset =
        _offsetForLocationAndDate(loc, afterTomorrowDate);
    final tomorrowKey =
        '${loc.stableId}_${tomorrowDate.year}-${tomorrowDate.month}-${tomorrowDate.day}_${tomorrowOffset}_$afterTomorrowOffset';
    final DailyPrayerTimes tomorrow;
    if (_tomorrowCacheKey == tomorrowKey && _cachedTomorrowTimes != null) {
      tomorrow = _cachedTomorrowTimes!;
    } else {
      tomorrow = JafariPrayerCalculator.calculate(
        date: tomorrowDate,
        latitude: loc.latitude,
        longitude: loc.longitude,
        timezoneOffsetHours: tomorrowOffset,
        tomorrowTimezoneOffsetHours: afterTomorrowOffset,
        minuteAdjustments: _adjustments,
      );
      _tomorrowCacheKey = tomorrowKey;
      _cachedTomorrowTimes = tomorrow;
    }
    if (today == null) {
      return null;
    }
    return JafariPrayerCalculator.nextPrayer(
      now: cityNow,
      today: today,
      tomorrow: tomorrow,
    );
  }

  Future<void> load() async {
    _isInitializing = true;
    try {
      if (!_locationController.isLoaded) {
        await _locationController.load();
      }
    } finally {
      _isInitializing = false;
    }
    if (_disposed) {
      return;
    }
    final loadedAdjustments = <PrayerTimeType, int>{};
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final type in PrayerTimeType.values) {
        final value = prefs.getInt('$adjustPrefix${type.name}') ?? 0;
        loadedAdjustments[type] =
            value.clamp(minAdjustMinutes, maxAdjustMinutes);
      }
    } catch (_) {
      // في حال تعذر قراءة التعديلات نبدأ بصفر.
    }
    if (_disposed) {
      return;
    }
    _adjustments = loadedAdjustments;
    _lastScheduledLocationSignature = _scheduleSignature(location);
    _invalidateCache();
    _safeNotify();
  }

  Future<void> selectLocation(CityLocation chosen) {
    return _locationController.selectLocation(chosen);
  }

  Future<void> setAdjustment(PrayerTimeType type, int minutes) async {
    final clamped = minutes.clamp(minAdjustMinutes, maxAdjustMinutes);
    _adjustments = Map<PrayerTimeType, int>.from(_adjustments)
      ..[type] = clamped;
    _invalidateCache();
    _safeNotify();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('$adjustPrefix${type.name}', clamped);
    } catch (_) {
      // يستمر التطبيق بالعمل.
    }
    if (_disposed) {
      return;
    }
    await onScheduleInputsChanged?.call();
  }

  Future<void> resetAdjustments() async {
    _adjustments = <PrayerTimeType, int>{};
    _invalidateCache();
    _safeNotify();
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final type in PrayerTimeType.values) {
        await prefs.remove('$adjustPrefix${type.name}');
      }
    } catch (_) {
      // يستمر التطبيق بالعمل.
    }
    if (_disposed) {
      return;
    }
    await onScheduleInputsChanged?.call();
  }

  @override
  void dispose() {
    _disposed = true;
    _locationController.removeListener(_onLocationChanged);
    if (_ownsLocationController) {
      _locationController.dispose();
    }
    super.dispose();
  }
}
