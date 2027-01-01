import 'dart:async';
import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/app_localizations.dart';
import '../../models/city_location.dart';

enum GpsStatus {
  success,
  cancelled,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  weakSignal,
  error,
}

class GpsResult {
  const GpsResult({
    required this.status,
    this.location,
    this.isWeakSignal = false,
  });

  final GpsStatus status;
  final CityLocation? location;
  final bool isWeakSignal;
}

/// خدمة الموقع العالمية الموحدة (للصلاة، والقبلة، وضريح الإمام الحسين عليه السلام):
/// - لا تفترض النجف أو أي مدينة أخرى أبداً.
/// - تحفظ عدة مواقع وتسترجع بيانات المستخدم القديمة بدون فقدان.
/// - تعالج كل حالات GPS (مطفأ، رفض، رفض دائم، ضعف إشارة، مهلة زمنية).
class GlobalLocationService {
  const GlobalLocationService();

  // مفاتيح متوافقة تماماً مع الإصدارات السابقة لحفظ بيانات المستخدم بعد التحديث.
  static const String _idKey = 'loc_id';
  static const String _nameKey = 'loc_name';
  static const String _nameEnKey = 'loc_name_en';
  static const String _countryKey = 'loc_country';
  static const String _countryEnKey = 'loc_country_en';
  static const String _latKey = 'loc_lat';
  static const String _lonKey = 'loc_lon';
  static const String _tzKey = 'loc_tz';
  static const String _tzIdKey = 'loc_tz_id';
  static const String _isGpsKey = 'loc_is_gps';
  static const String _isManualKey = 'loc_manual';
  static const String _accuracyKey = 'loc_accuracy';
  static const String _savedListKey = 'loc_saved_list';
  static const String _gpsAttemptedKey = 'loc_gps_attempted_once';

  static const int maxSavedLocations = 25;
  static const Duration gpsTimeout = Duration(seconds: 15);
  static const double weakSignalThresholdMeters = 500.0;

  /// رسالة الخطأ العربية الموحدة لحالات GPS بدون تكرار.
  static String? errorMessage(AppStrings l10n, GpsStatus status) {
    switch (status) {
      case GpsStatus.success:
      case GpsStatus.cancelled:
        return null;
      case GpsStatus.serviceDisabled:
        return l10n.prayerGpsDisabled;
      case GpsStatus.permissionDenied:
        return l10n.prayerGpsDenied;
      case GpsStatus.permissionDeniedForever:
        return l10n.prayerGpsDeniedForever;
      case GpsStatus.weakSignal:
        return l10n.gpsWeakSignal;
      case GpsStatus.error:
        return l10n.prayerGpsError;
    }
  }

  Future<bool> hasAttemptedInitialGps() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_gpsAttemptedKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> markInitialGpsAttempted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_gpsAttemptedKey, true);
    } catch (_) {
      // يستمر التطبيق بالعمل.
    }
  }

  /// يعيد آخر موقع محفوظ أو `null` إذا لم يحدد المستخدم موقعاً بعد.
  Future<CityLocation?> loadSavedLocation() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lat = prefs.getDouble(_latKey);
      final lon = prefs.getDouble(_lonKey);
      if (lat == null ||
          lon == null ||
          !lat.isFinite ||
          !lon.isFinite ||
          lat < -90.0 ||
          lat > 90.0 ||
          lon < -180.0 ||
          lon > 180.0) {
        return null;
      }
      final name = prefs.getString(_nameKey)?.trim() ?? '';
      if (name.isEmpty) {
        return null;
      }
      final isGps = prefs.getBool(_isGpsKey) ?? false;
      final savedTzId = prefs.getString(_tzIdKey)?.trim();
      final savedTz = prefs.getDouble(_tzKey);
      final acc = prefs.getDouble(_accuracyKey);
      return CityLocation(
        id: prefs.getString(_idKey),
        name: name,
        nameEn: prefs.getString(_nameEnKey) ?? '',
        country: prefs.getString(_countryKey) ?? '',
        countryEn: prefs.getString(_countryEnKey) ?? '',
        latitude: lat,
        longitude: lon,
        timezoneOffsetHours: (savedTz != null && savedTz.isFinite)
            ? savedTz
            : DateTime.now().timeZoneOffset.inMinutes / 60.0,
        timeZoneId:
            (!isGps && savedTzId != null && savedTzId.isNotEmpty)
                ? savedTzId
                : null,
        isGps: isGps,
        isManualCoords: prefs.getBool(_isManualKey) ?? false,
        accuracyMeters:
            (acc != null && acc.isFinite && acc >= 0) ? acc : null,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLocation(CityLocation? location) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (location == null || !location.isValidCoordinates) {
        await prefs.remove(_idKey);
        await prefs.remove(_nameKey);
        await prefs.remove(_nameEnKey);
        await prefs.remove(_countryKey);
        await prefs.remove(_countryEnKey);
        await prefs.remove(_latKey);
        await prefs.remove(_lonKey);
        await prefs.remove(_tzKey);
        await prefs.remove(_tzIdKey);
        await prefs.remove(_isGpsKey);
        await prefs.remove(_isManualKey);
        await prefs.remove(_accuracyKey);
        return;
      }
      await prefs.setString(_idKey, location.stableId);
      await prefs.setString(_nameKey, location.name);
      await prefs.setString(_nameEnKey, location.nameEn);
      await prefs.setString(_countryKey, location.country);
      await prefs.setString(_countryEnKey, location.countryEn);
      await prefs.setDouble(_latKey, location.latitude);
      await prefs.setDouble(_lonKey, location.longitude);
      await prefs.setDouble(_tzKey, location.timezoneOffsetHours);
      if (!location.isGps &&
          location.timeZoneId != null &&
          location.timeZoneId!.isNotEmpty) {
        await prefs.setString(_tzIdKey, location.timeZoneId!);
      } else {
        await prefs.remove(_tzIdKey);
      }
      await prefs.setBool(_isGpsKey, location.isGps);
      await prefs.setBool(_isManualKey, location.isManualCoords);
      if (location.accuracyMeters != null &&
          location.accuracyMeters!.isFinite &&
          location.accuracyMeters! >= 0) {
        await prefs.setDouble(_accuracyKey, location.accuracyMeters!);
      } else {
        await prefs.remove(_accuracyKey);
      }
    } catch (_) {
      // في حال تعذر الحفظ يستمر التطبيق بالعمل.
    }
  }

  /// يحمّل قائمة المواقع المحفوظة (مع استرجاع الموقع النشط إن كانت القائمة فارغة).
  Future<List<CityLocation>> loadSavedLocations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_savedListKey);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List<dynamic>) {
          final parsed = <CityLocation>[];
          final seen = <String>{};
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              final loc = CityLocation.tryFromJson(item);
              if (loc != null && seen.add(loc.stableId)) {
                parsed.add(loc);
              }
            }
          }
          if (parsed.isNotEmpty) {
            return parsed;
          }
        }
      }
    } catch (_) {
      // في حال تلف JSON نسترجع الموقع الفردي إن وجد.
    }
    final active = await loadSavedLocation();
    if (active != null) {
      return <CityLocation>[active];
    }
    return const <CityLocation>[];
  }

  Future<void> saveLocations(List<CityLocation> locations) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final limited = locations.take(maxSavedLocations).toList();
      final encoded = jsonEncode(limited.map((l) => l.toJson()).toList());
      await prefs.setString(_savedListKey, encoded);
    } catch (_) {
      // يستمر التطبيق بالعمل.
    }
  }

  Future<void> openLocationSettings() async {
    try {
      await Geolocator.openLocationSettings();
    } catch (_) {
      // تجاهل الأخطاء على المنصات غير المدعومة.
    }
  }

  Future<void> openAppSettings() async {
    try {
      await Geolocator.openAppSettings();
    } catch (_) {
      // تجاهل الأخطاء على المنصات غير المدعومة.
    }
  }

  Future<GpsResult> fetchGpsLocation({
    required String gpsLabel,
    Future<bool> Function()? onBeforeRequestPermission,
    bool Function()? isCancelled,
  }) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (isCancelled?.call() == true) {
        return const GpsResult(status: GpsStatus.cancelled);
      }
      if (!serviceEnabled) {
        return const GpsResult(status: GpsStatus.serviceDisabled);
      }

      var permission = await Geolocator.checkPermission();
      if (isCancelled?.call() == true) {
        return const GpsResult(status: GpsStatus.cancelled);
      }

      if (permission == LocationPermission.denied) {
        if (onBeforeRequestPermission != null) {
          final allowed = await onBeforeRequestPermission();
          if (!allowed || isCancelled?.call() == true) {
            return const GpsResult(status: GpsStatus.cancelled);
          }
        }
        permission = await Geolocator.requestPermission();
        if (isCancelled?.call() == true) {
          return const GpsResult(status: GpsStatus.cancelled);
        }
        if (permission == LocationPermission.denied) {
          return const GpsResult(status: GpsStatus.permissionDenied);
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return const GpsResult(status: GpsStatus.permissionDeniedForever);
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: gpsTimeout,
        ),
      ).timeout(const Duration(seconds: 18));

      if (isCancelled?.call() == true) {
        return const GpsResult(status: GpsStatus.cancelled);
      }

      if (!position.latitude.isFinite ||
          !position.longitude.isFinite ||
          position.latitude < -90.0 ||
          position.latitude > 90.0 ||
          position.longitude < -180.0 ||
          position.longitude > 180.0) {
        return const GpsResult(status: GpsStatus.weakSignal);
      }

      final accuracy = (position.accuracy.isFinite && position.accuracy >= 0)
          ? position.accuracy
          : null;
      final isWeak = accuracy != null && accuracy > weakSignalThresholdMeters;

      final location = CityLocation(
        id: CityLocation.gpsId,
        name: gpsLabel,
        country: '',
        latitude: position.latitude,
        longitude: position.longitude,
        // مع GPS نستخدم المنطقة الزمنية للجهاز دائماً.
        timezoneOffsetHours: DateTime.now().timeZoneOffset.inMinutes / 60.0,
        timeZoneId: null,
        isGps: true,
        accuracyMeters: accuracy,
      );
      await saveLocation(location);
      return GpsResult(
        status: GpsStatus.success,
        location: location,
        isWeakSignal: isWeak,
      );
    } on TimeoutException {
      return const GpsResult(status: GpsStatus.weakSignal);
    } catch (_) {
      return const GpsResult(status: GpsStatus.error);
    }
  }
}
