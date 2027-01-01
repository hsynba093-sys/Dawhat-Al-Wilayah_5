import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../core/location/gps_ui_helper.dart';
import '../../core/location/location_controller.dart';
import '../../core/qibla/compass_painter.dart';
import '../../core/qibla/geo_bearing.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../models/city_location.dart';

/// شاشة القبلة واتجاه ضريح الإمام الحسين عليه السلام:
/// - تستخدم خدمة الموقع الموحدة بدون افتراض النجف.
/// - تصحيح الانحراف المغناطيسي (WMM) مع عرض دقة البوصلة وتنبيه المعايرة.
/// - إيقاف الحساسات وGPS عند مغادرة الصفحة أو دخول التطبيق إلى الخلفية.
class QiblaScreen extends StatefulWidget {
  const QiblaScreen({
    super.key,
    this.initialTarget = CompassTarget.kaaba,
    this.locationController,
  });

  final CompassTarget initialTarget;
  final LocationController? locationController;

  @override
  State<QiblaScreen> createState() => _QiblaScreenState();
}

class _QiblaScreenState extends State<QiblaScreen> with WidgetsBindingObserver {
  late final LocationController _locationController;
  late final bool _ownsLocationController;

  late CompassTarget _target;
  MagneticInfo _magneticInfo = MagneticInfo.fallback;

  StreamSubscription<AccelerometerEvent>? _accelSub;
  StreamSubscription<MagnetometerEvent>? _magSub;
  Timer? _sensorTimeoutTimer;

  double? _ax;
  double? _ay;
  double? _az;
  double? _headingDeg;
  bool _hasMagnetometerEvent = false;
  bool _sensorUnavailable = false;
  bool _isForeground = true;
  bool _sensorsActive = false;
  CompassAccuracy _accuracy = CompassAccuracy.unknown;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _target = widget.initialTarget;
    _ownsLocationController = widget.locationController == null;
    _locationController = widget.locationController ?? LocationController();
    _locationController.addListener(_onLocationChanged);
    _updateMagneticInfo();
    _syncSensors();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadAndRequestInitialGps();
      }
    });
  }

  void _onLocationChanged() {
    if (!mounted) {
      return;
    }
    setState(_updateMagneticInfo);
    _syncSensors();
  }

  void _syncSensors() {
    final hasValidLocation =
        _locationController.location?.isValidCoordinates == true;
    if (_isForeground && hasValidLocation) {
      if (!_sensorsActive) {
        _startSensors();
      }
    } else if (_sensorsActive) {
      _stopSensors();
    }
  }

  void _updateMagneticInfo() {
    final loc = _locationController.location;
    if (loc == null || !loc.isValidCoordinates) {
      _magneticInfo = MagneticInfo.fallback;
      return;
    }
    _magneticInfo = GeoBearing.magneticInfo(
      latitude: loc.latitude,
      longitude: loc.longitude,
      date: DateTime.now(),
    );
  }

  Future<void> _loadAndRequestInitialGps() async {
    if (!_locationController.isLoaded) {
      await _locationController.load();
    }
    if (!mounted) {
      return;
    }
    _updateMagneticInfo();
    _syncSensors();
    if (_locationController.location == null) {
      await GpsUiHelper.requestGpsWithFeedback(
        context,
        _locationController,
        isInitial: true,
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _isForeground = false;
      _stopSensors();
    } else if (state == AppLifecycleState.resumed && mounted) {
      _isForeground = true;
      _syncSensors();
    }
  }

  void _stopSensors() {
    _sensorsActive = false;
    _sensorTimeoutTimer?.cancel();
    _sensorTimeoutTimer = null;
    _accelSub?.cancel();
    _accelSub = null;
    _magSub?.cancel();
    _magSub = null;
  }

  void _startSensors() {
    _stopSensors();
    _sensorsActive = true;
    _sensorTimeoutTimer = Timer(const Duration(milliseconds: 2500), () {
      if (mounted && !_hasMagnetometerEvent) {
        setState(() => _sensorUnavailable = true);
      }
    });

    try {
      _accelSub = accelerometerEventStream(
        samplingPeriod: SensorInterval.uiInterval,
      ).listen(
        (event) {
          _ax = event.x;
          _ay = event.y;
          _az = event.z;
        },
        onError: (_) {
          _stopSensors();
          if (mounted) {
            setState(() => _sensorUnavailable = true);
          }
        },
        cancelOnError: true,
      );

      _magSub = magnetometerEventStream(
        samplingPeriod: SensorInterval.uiInterval,
      ).listen(
        (event) {
          _hasMagnetometerEvent = true;
          _sensorTimeoutTimer?.cancel();
          _sensorTimeoutTimer = null;

          final strength =
              GeoBearing.magneticFieldStrength(event.x, event.y, event.z);
          final measuredAccuracy = GeoBearing.evaluateCompassAccuracy(
            measuredStrengthUt: strength,
            expectedStrengthUt: _magneticInfo.expectedIntensityUt,
          );

          final ax = _ax;
          final ay = _ay;
          final az = _az;
          if (ax == null || ay == null || az == null) {
            if (mounted &&
                (_sensorUnavailable || _accuracy != measuredAccuracy)) {
              setState(() {
                _sensorUnavailable = false;
                _accuracy = measuredAccuracy;
              });
            }
            return;
          }

          final rawMagneticHeading = GeoBearing.tiltCompensatedHeading(
            ax: ax,
            ay: ay,
            az: az,
            mx: event.x,
            my: event.y,
            mz: event.z,
          );
          if (rawMagneticHeading == null) {
            return;
          }

          final rawHeading = GeoBearing.applyDeclination(
            magneticHeadingDeg: rawMagneticHeading,
            declinationDeg: _magneticInfo.declinationDeg,
          );

          final previous = _headingDeg;
          final smoothed = previous == null
              ? rawHeading
              : GeoBearing.normalize360(
                  previous +
                      GeoBearing.shortestDelta(
                            fromDeg: previous,
                            toDeg: rawHeading,
                          ) *
                          0.18,
                );

          final headingMoved = previous == null ||
              GeoBearing.shortestDelta(
                    fromDeg: previous,
                    toDeg: smoothed,
                  ).abs() >=
                  0.4;

          if (mounted &&
              (headingMoved ||
                  _sensorUnavailable ||
                  _accuracy != measuredAccuracy)) {
            setState(() {
              _sensorUnavailable = false;
              _accuracy = measuredAccuracy;
              _headingDeg = smoothed;
            });
          }
        },
        onError: (_) {
          _stopSensors();
          if (mounted) {
            setState(() => _sensorUnavailable = true);
          }
        },
        cancelOnError: true,
      );
    } catch (_) {
      _stopSensors();
      if (mounted) {
        setState(() => _sensorUnavailable = true);
      }
    }
  }

  Future<void> _onGpsPressed() async {
    await GpsUiHelper.requestGpsWithFeedback(context, _locationController);
  }

  Future<void> _onChangeLocation() async {
    await GpsUiHelper.openPicker(context, _locationController, initialTab: 1);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopSensors();
    _locationController.cancelPendingGps();
    _locationController.removeListener(_onLocationChanged);
    if (_ownsLocationController) {
      _locationController.dispose();
    }
    super.dispose();
  }

  String _accuracyText(AppStrings l10n) {
    switch (_accuracy) {
      case CompassAccuracy.high:
        return l10n.qiblaAccuracyHigh;
      case CompassAccuracy.medium:
        return l10n.qiblaAccuracyMedium;
      case CompassAccuracy.low:
        return l10n.qiblaAccuracyLow;
      case CompassAccuracy.unknown:
        return l10n.qiblaWaitingSensor;
    }
  }

  Color _accuracyColor(AppPalette palette) {
    switch (_accuracy) {
      case CompassAccuracy.high:
        return palette.primary;
      case CompassAccuracy.medium:
        return palette.accent;
      case CompassAccuracy.low:
        return palette.danger;
      case CompassAccuracy.unknown:
        return palette.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;

    return ListenableBuilder(
      listenable: _locationController,
      builder: (context, _) {
        final location = _locationController.location;
        final isLoadingGps = _locationController.isLoadingGps;

        return Scaffold(
          appBar: AppBar(
            title: Text(l10n.sectionQiblaAndShrine),
            actions: [
              IconButton(
                tooltip: l10n.qiblaChangeLocation,
                onPressed: _onChangeLocation,
                icon: const Icon(Icons.location_city_rounded),
              ),
              IconButton(
                tooltip: l10n.prayerUseGps,
                onPressed: isLoadingGps ? null : _onGpsPressed,
                icon: isLoadingGps
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location_rounded),
              ),
            ],
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  children: location == null
                      ? <Widget>[
                          LocationRequiredCard(
                            isLoadingGps: isLoadingGps,
                            onGpsPressed: _onGpsPressed,
                            onChooseCity: _onChangeLocation,
                          ),
                        ]
                      : _buildCompassContent(context, palette, location),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  List<Widget> _buildCompassContent(
    BuildContext context,
    AppPalette palette,
    CityLocation location,
  ) {
    final l10n = context.l10n;
    final targetCoords = GeoBearing.coordinatesFor(_target);
    final targetBearing = GeoBearing.bearingDegrees(
      fromLat: location.latitude,
      fromLon: location.longitude,
      toLat: targetCoords.$1,
      toLon: targetCoords.$2,
    );
    final distanceKm = GeoBearing.distanceKm(
      fromLat: location.latitude,
      fromLon: location.longitude,
      toLat: targetCoords.$1,
      toLon: targetCoords.$2,
    );

    final heading = _headingDeg;
    final delta = heading == null
        ? null
        : GeoBearing.shortestDelta(fromDeg: heading, toDeg: targetBearing);
    final isAligned = delta != null && delta.abs() <= 5.0;
    final needsCalibration = _accuracy == CompassAccuracy.low;

    final targetName = _target == CompassTarget.kaaba
        ? l10n.qiblaKaabaName
        : l10n.qiblaShrineName;
    final decSigned = _magneticInfo.declinationDeg >= 0
        ? '+${_magneticInfo.declinationDeg.toStringAsFixed(1)}°'
        : '${_magneticInfo.declinationDeg.toStringAsFixed(1)}°';

    return <Widget>[
      // التبديل بين القبلة وضريح الإمام الحسين عليه السلام
      Container(
        padding: const EdgeInsets.all(AppSpacing.xs),
        decoration: BoxDecoration(
          color: palette.surfaceMuted,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          border: Border.all(color: palette.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: _TargetTab(
                label: l10n.qiblaTabKaaba,
                selected: _target == CompassTarget.kaaba,
                onTap: () => setState(() => _target = CompassTarget.kaaba),
              ),
            ),
            Expanded(
              child: _TargetTab(
                label: l10n.qiblaTabShrine,
                selected: _target == CompassTarget.imamHussainShrine,
                onTap: () =>
                    setState(() => _target = CompassTarget.imamHussainShrine),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.md),

      if (needsCalibration && !_sensorUnavailable) ...[
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: palette.accentSoft,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            border: Border.all(color: palette.accent),
          ),
          child: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: palette.accent),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  l10n.qiblaCalibrationWarning,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: palette.textPrimary),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],

      // معلومات الهدف والمسافة والزاوية
      Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          children: [
            Text(
              targetName,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(color: palette.primary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              location.displayLabel,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            if (location.hasWeakGpsSignal) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                l10n.gpsWeakSignalWarning,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: palette.accent),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: _MetricBox(
                    label: l10n.qiblaTargetBearingLabel,
                    value:
                        '${targetBearing.toStringAsFixed(0)}${l10n.qiblaDegreeLabel}',
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _MetricBox(
                    label: l10n.qiblaDistanceLabel,
                    value:
                        '${distanceKm.toStringAsFixed(0)} ${l10n.qiblaKmUnit}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '${l10n.qiblaDeclinationLabel}: $decSigned',
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.lg),

      // البوصلة أو رسالة غياب الحساس
      if (_sensorUnavailable)
        Container(
          padding: const EdgeInsets.all(AppSpacing.xl),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            children: [
              Icon(Icons.sensors_off_rounded, size: 48, color: palette.danger),
              const SizedBox(height: AppSpacing.md),
              Text(
                l10n.qiblaNoSensorTitle,
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                l10n.qiblaNoSensorMessage,
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        )
      else
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.xl,
          ),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            children: [
              SizedBox(
                width: 248,
                height: 248,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: CompassPainter(
                      headingDeg: heading ?? 0,
                      targetBearingDeg: targetBearing,
                      isAligned: isAligned,
                      dialColor: palette.background,
                      borderColor: palette.border,
                      tickColor: palette.textSecondary,
                      primaryColor: palette.primary,
                      accentColor: palette.accent,
                      textColor: palette.textPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                heading == null
                    ? l10n.qiblaWaitingSensor
                    : isAligned
                        ? l10n.qiblaAligned
                        : (delta! > 0
                            ? l10n.qiblaTurnRight
                            : l10n.qiblaTurnLeft),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: isAligned ? palette.primary : palette.textPrimary,
                    ),
                textAlign: TextAlign.center,
              ),
              if (heading != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${l10n.qiblaHeadingLabel}: '
                  '${heading.toStringAsFixed(0)}${l10n.qiblaDegreeLabel}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${l10n.qiblaAccuracyLabel}: ${_accuracyText(l10n)}',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: _accuracyColor(palette)),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      const SizedBox(height: AppSpacing.md),

      // تنبيه المعايرة الدائم
      Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: palette.surfaceMuted,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          border: Border.all(color: palette.border),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline_rounded, color: palette.primary, size: 20),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                l10n.qiblaCalibrationTip,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    ];
  }
}

class _TargetTab extends StatelessWidget {
  const _TargetTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Material(
      color: selected ? palette.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadii.sm - 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.sm - 2),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.sm + 2,
            horizontal: AppSpacing.xs,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: selected ? Colors.white : palette.textPrimary,
                ),
          ),
        ),
      ),
    );
  }
}

class _MetricBox extends StatelessWidget {
  const _MetricBox({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: palette.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadii.sm),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
