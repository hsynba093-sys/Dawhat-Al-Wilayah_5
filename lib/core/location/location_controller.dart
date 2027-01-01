import 'package:flutter/foundation.dart';

import '../../models/city_location.dart';
import 'global_location_service.dart';

/// وحدة تحكم موقع عالمية واحدة يتشاركها قسم أوقات الصلاة والقبلة والضريح المقدس.
class LocationController extends ChangeNotifier {
  LocationController({GlobalLocationService? service})
      : _service = service ?? const GlobalLocationService();

  final GlobalLocationService _service;

  CityLocation? _location;
  List<CityLocation> _savedLocations = const <CityLocation>[];
  bool _isLoaded = false;
  bool _isLoadingGps = false;
  GpsStatus? _lastGpsStatus;
  bool _lastGpsWeakSignal = false;
  int _gpsRequestSeq = 0;
  bool _disposed = false;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  CityLocation? get location => _location;
  List<CityLocation> get savedLocations =>
      List<CityLocation>.unmodifiable(_savedLocations);
  bool get isLoaded => _isLoaded;
  bool get isLoadingGps => _isLoadingGps;
  GpsStatus? get lastGpsStatus => _lastGpsStatus;
  bool get lastGpsWeakSignal => _lastGpsWeakSignal;
  GlobalLocationService get service => _service;

  Future<void> load() async {
    final active = await _service.loadSavedLocation();
    final saved = await _service.loadSavedLocations();
    if (_disposed) {
      return;
    }
    _location = active;
    _savedLocations = saved;
    _isLoaded = true;
    _safeNotify();
  }

  /// يحفظ ويختار الموقع النشط (مدينة من GeoNames أو إحداثيات يدوية).
  Future<void> selectLocation(CityLocation chosen) async {
    final normalized = chosen.copyWith(isGps: false);
    if (!normalized.isValidCoordinates) {
      return;
    }
    _location = normalized;
    _lastGpsStatus = null;
    _lastGpsWeakSignal = false;
    _upsertSaved(normalized);
    _safeNotify();
    await _service.saveLocation(normalized);
    await _service.saveLocations(_savedLocations);
  }

  Future<void> removeSavedLocation(String stableId) async {
    final updated =
        _savedLocations.where((l) => l.stableId != stableId).toList();
    _savedLocations = updated;
    final removedActive = _location?.stableId == stableId;
    if (removedActive) {
      _location = null;
    }
    _safeNotify();
    await _service.saveLocations(updated);
    if (removedActive) {
      await _service.saveLocation(null);
    }
  }

  /// يطلب موقع GPS مرة واحدة عند أول فتح إذا لم يكن هناك موقع محفوظ.
  Future<GpsResult?> tryInitialGpsIfNeeded({
    required String gpsLabel,
    Future<bool> Function()? onBeforeRequestPermission,
  }) async {
    if (_location != null) {
      return null;
    }
    final attempted = await _service.hasAttemptedInitialGps();
    if (attempted || _disposed) {
      return null;
    }
    await _service.markInitialGpsAttempted();
    if (_disposed) {
      return null;
    }
    return updateFromGps(
      gpsLabel: gpsLabel,
      onBeforeRequestPermission: onBeforeRequestPermission,
    );
  }

  /// يوقف انتظار أي طلب GPS جارٍ عند مغادرة الشاشة.
  void cancelPendingGps() {
    if (!_isLoadingGps) {
      return;
    }
    _gpsRequestSeq += 1;
    _isLoadingGps = false;
    _safeNotify();
  }

  Future<GpsResult> updateFromGps({
    required String gpsLabel,
    Future<bool> Function()? onBeforeRequestPermission,
  }) async {
    final seq = ++_gpsRequestSeq;
    _isLoadingGps = true;
    _safeNotify();

    final result = await _service.fetchGpsLocation(
      gpsLabel: gpsLabel,
      onBeforeRequestPermission: onBeforeRequestPermission,
      isCancelled: () => _disposed || seq != _gpsRequestSeq,
    );

    if (_disposed || seq != _gpsRequestSeq) {
      return const GpsResult(status: GpsStatus.cancelled);
    }

    _isLoadingGps = false;
    _lastGpsStatus = result.status;
    _lastGpsWeakSignal = result.isWeakSignal;

    if (result.status == GpsStatus.success && result.location != null) {
      final gpsLoc = result.location!;
      _location = gpsLoc;
      _upsertSaved(gpsLoc);
      _safeNotify();
      await _service.saveLocations(_savedLocations);
      return result;
    }

    _safeNotify();
    return result;
  }

  void _upsertSaved(CityLocation item) {
    final list = List<CityLocation>.from(_savedLocations)
      ..removeWhere((existing) => existing.stableId == item.stableId);
    list.insert(0, item);
    if (list.length > GlobalLocationService.maxSavedLocations) {
      list.removeRange(GlobalLocationService.maxSavedLocations, list.length);
    }
    _savedLocations = list;
  }

  @override
  void dispose() {
    _disposed = true;
    _gpsRequestSeq += 1;
    super.dispose();
  }
}
