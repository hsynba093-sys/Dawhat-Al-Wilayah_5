/// نموذج موقع جغرافي موحد (مدينة من GeoNames، إحداثيات يدوية، أو موقع GPS)
/// بدون أي افتراض لموقع افتراضي، ومع دعم المنطقة الزمنية والتوقيت الصيفي.
class CityLocation {
  const CityLocation({
    required this.name,
    required this.country,
    required this.latitude,
    required this.longitude,
    required this.timezoneOffsetHours,
    this.id,
    this.nameEn = '',
    this.countryEn = '',
    this.timeZoneId,
    this.isGps = false,
    this.isManualCoords = false,
    this.accuracyMeters,
  });

  /// معرّف ثابت للموقع الملتقط عبر GPS لتحديثه في مكان واحد بدون تكرار.
  static const String gpsId = 'gps_current';

  final String? id;
  final String name;
  final String nameEn;
  final String country;
  final String countryEn;
  final double latitude;
  final double longitude;
  final double timezoneOffsetHours;
  final String? timeZoneId;
  final bool isGps;
  final bool isManualCoords;
  final double? accuracyMeters;

  String get stableId {
    if (isGps) {
      return gpsId;
    }
    final explicit = id?.trim();
    if (explicit != null && explicit.isNotEmpty) {
      return explicit;
    }
    final latKey = (latitude * 10000).round();
    final lonKey = (longitude * 10000).round();
    return '${isManualCoords ? 'manual' : 'city'}_${latKey}_$lonKey';
  }

  String get displayLabel => country.isEmpty ? name : '$name، $country';

  String get coordinatesLabel =>
      '${latitude.toStringAsFixed(4)}, ${longitude.toStringAsFixed(4)}';

  bool get isValidCoordinates =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90.0 &&
      latitude <= 90.0 &&
      longitude >= -180.0 &&
      longitude <= 180.0;

  bool get hasWeakGpsSignal =>
      isGps && accuracyMeters != null && accuracyMeters! > 500.0;

  CityLocation copyWith({
    String? id,
    String? name,
    String? nameEn,
    String? country,
    String? countryEn,
    double? latitude,
    double? longitude,
    double? timezoneOffsetHours,
    String? timeZoneId,
    bool clearTimeZoneId = false,
    bool? isGps,
    bool? isManualCoords,
    double? accuracyMeters,
    bool clearAccuracy = false,
  }) {
    return CityLocation(
      id: id ?? this.id,
      name: name ?? this.name,
      nameEn: nameEn ?? this.nameEn,
      country: country ?? this.country,
      countryEn: countryEn ?? this.countryEn,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      timezoneOffsetHours: timezoneOffsetHours ?? this.timezoneOffsetHours,
      timeZoneId: clearTimeZoneId ? null : (timeZoneId ?? this.timeZoneId),
      isGps: isGps ?? this.isGps,
      isManualCoords: isManualCoords ?? this.isManualCoords,
      accuracyMeters:
          clearAccuracy ? null : (accuracyMeters ?? this.accuracyMeters),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': stableId,
      'name': name,
      'nameEn': nameEn,
      'country': country,
      'countryEn': countryEn,
      'lat': latitude,
      'lon': longitude,
      'tz': timezoneOffsetHours,
      'tzId': timeZoneId,
      'isGps': isGps,
      'isManual': isManualCoords,
      'acc': accuracyMeters,
    };
  }

  static CityLocation? tryFromJson(Map<String, dynamic> json) {
    final rawLat = json['lat'];
    final rawLon = json['lon'];
    if (rawLat is! num || rawLon is! num) {
      return null;
    }
    final lat = rawLat.toDouble();
    final lon = rawLon.toDouble();
    if (!lat.isFinite ||
        !lon.isFinite ||
        lat < -90.0 ||
        lat > 90.0 ||
        lon < -180.0 ||
        lon > 180.0) {
      return null;
    }
    final name = (json['name'] as String?)?.trim() ?? '';
    if (name.isEmpty) {
      return null;
    }
    final rawTz = json['tz'];
    final tzOffset = rawTz is num && rawTz.toDouble().isFinite
        ? rawTz.toDouble()
        : DateTime.now().timeZoneOffset.inMinutes / 60.0;
    final rawAcc = json['acc'];
    final accuracy = rawAcc is num && rawAcc.toDouble().isFinite && rawAcc >= 0
        ? rawAcc.toDouble()
        : null;
    final isGps = json['isGps'] == true;
    final rawTzId = json['tzId'];
    final tzId = (!isGps && rawTzId is String && rawTzId.trim().isNotEmpty)
        ? rawTzId.trim()
        : null;

    return CityLocation(
      id: json['id'] is String ? (json['id'] as String).trim() : null,
      name: name,
      nameEn: (json['nameEn'] as String?)?.trim() ?? '',
      country: (json['country'] as String?)?.trim() ?? '',
      countryEn: (json['countryEn'] as String?)?.trim() ?? '',
      latitude: lat,
      longitude: lon,
      timezoneOffsetHours: tzOffset,
      timeZoneId: tzId,
      isGps: isGps,
      isManualCoords: json['isManual'] == true,
      accuracyMeters: accuracy,
    );
  }
}
