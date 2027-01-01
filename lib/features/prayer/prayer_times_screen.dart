import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/feedback/app_confirmation.dart';
import '../../core/location/gps_ui_helper.dart';
import '../../core/location/location_controller.dart';
import '../../core/prayer/jafari_prayer_calculator.dart';
import '../../core/prayer/prayer_time_labels.dart';
import '../../core/prayer/timezone_helper.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../models/city_location.dart';
import '../notifications/prayer_notification_service.dart';
import '../notifications/prayer_notifications_screen.dart';
import '../qibla/qibla_screen.dart';
import 'prayer_controller.dart';

/// شاشة أوقات الصلاة بدون إنترنت بالطريقة الجعفرية (ليفا، قم)
/// مع دعم الموقع العالمي وعدم افتراض أي مدينة افتراضية، ومعالجة خطوط العرض المرتفعة.
class PrayerTimesScreen extends StatefulWidget {
  const PrayerTimesScreen({
    super.key,
    this.controller,
    this.locationController,
  });

  final PrayerController? controller;
  final LocationController? locationController;

  @override
  State<PrayerTimesScreen> createState() => _PrayerTimesScreenState();
}

class _PrayerTimesScreenState extends State<PrayerTimesScreen>
    with WidgetsBindingObserver {
  late final PrayerController _controller;
  late final bool _ownsController;
  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownsController = widget.controller == null;
    _controller = widget.controller ??
        PrayerController(
          locationController: widget.locationController,
          onScheduleInputsChanged:
              PrayerNotificationService.rescheduleFromStorage,
        );
    if (_ownsController) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _loadAndRefreshLocation();
        }
      });
    }
    _startClockTimer();
  }

  void _startClockTimer() {
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  void _stopClockTimer() {
    _clockTimer?.cancel();
    _clockTimer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _stopClockTimer();
    } else if (state == AppLifecycleState.resumed && mounted) {
      setState(() => _now = DateTime.now());
      _startClockTimer();
    }
  }

  Future<void> _loadAndRefreshLocation() async {
    await _controller.load();
    if (!mounted) {
      return;
    }
    // طلب GPS مرة واحدة تلقائياً عند أول فتح فقط إذا لم يكن هناك موقع محفوظ.
    if (_controller.location == null) {
      await GpsUiHelper.requestGpsWithFeedback(
        context,
        _controller.locationController,
        isInitial: true,
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopClockTimer();
    _controller.locationController.cancelPendingGps();
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  IconData _prayerIcon(PrayerTimeType type) {
    switch (type) {
      case PrayerTimeType.fajr:
        return Icons.wb_twilight_rounded;
      case PrayerTimeType.sunrise:
        return Icons.wb_sunny_outlined;
      case PrayerTimeType.dhuhr:
        return Icons.wb_sunny_rounded;
      case PrayerTimeType.asr:
        return Icons.light_mode_rounded;
      case PrayerTimeType.maghrib:
        return Icons.nights_stay_outlined;
      case PrayerTimeType.isha:
        return Icons.nights_stay_rounded;
      case PrayerTimeType.midnight:
        return Icons.dark_mode_rounded;
    }
  }

  String _formatTime(DateTime time) {
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  String _formatCountdown(Duration duration) {
    final safe = duration.isNegative ? Duration.zero : duration;
    final hh = safe.inHours.toString().padLeft(2, '0');
    final mm = (safe.inMinutes % 60).toString().padLeft(2, '0');
    final ss = (safe.inSeconds % 60).toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  Future<void> _onGpsPressed() async {
    await GpsUiHelper.requestGpsWithFeedback(
      context,
      _controller.locationController,
    );
  }

  Future<void> _onChooseCity() async {
    await GpsUiHelper.openPicker(
      context,
      _controller.locationController,
      initialTab: 1,
    );
  }

  Future<void> _onAdjustPrayer(PrayerTimeType type) async {
    final l10n = context.l10n;
    final previous = _controller.adjustmentFor(type);
    int draft = previous;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final palette = dialogContext.palette;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final signed = draft > 0 ? '+$draft' : '$draft';
            return AlertDialog(
              backgroundColor: palette.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.md),
                side: BorderSide(color: palette.border),
              ),
              title: Text(
                '${prayerTimeLabel(l10n, type)} — ${l10n.prayerAdjustTitle}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.prayerAdjustHint,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      OutlinedButton(
                        onPressed: draft > PrayerController.minAdjustMinutes
                            ? () => setDialogState(() => draft -= 1)
                            : null,
                        child: const Text('−1'),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                        ),
                        child: Text(
                          '$signed ${l10n.prayerMinutesUnit}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      OutlinedButton(
                        onPressed: draft < PrayerController.maxAdjustMinutes
                            ? () => setDialogState(() => draft += 1)
                            : null,
                        child: const Text('+1'),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                OutlinedButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(l10n.tasbeehCancel),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: Text(l10n.tasbeehSave),
                ),
              ],
            );
          },
        );
      },
    );

    if (saved == true && draft != previous && mounted) {
      await _controller.setAdjustment(type, draft);
      if (!mounted) {
        return;
      }
      AppConfirmation.showUndoBanner(
        context,
        message: l10n.prayerAdjustmentChanged,
        undoLabel: l10n.undoAction,
        onUndo: () => _controller.setAdjustment(type, previous),
      );
    }
  }

  Future<void> _onResetAdjustments() async {
    final l10n = context.l10n;
    final confirmed = await AppConfirmation.confirmDangerousAction(
      context,
      title: l10n.prayerResetAdjustmentsTitle,
      message: l10n.prayerResetAdjustmentsMessage,
      confirmLabel: l10n.confirmYes,
      cancelLabel: l10n.confirmNo,
    );
    if (!confirmed || !mounted) {
      return;
    }
    await _controller.resetAdjustments();
    if (!mounted) {
      return;
    }
    GpsUiHelper.showSimpleMessage(context, l10n.prayerAdjustmentsResetDone);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.sectionPrayerTimes),
        actions: [
          IconButton(
            tooltip: l10n.notifTitle,
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PrayerNotificationsScreen(
                    locationController: _controller.locationController,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.notifications_outlined),
          ),
          IconButton(
            tooltip: l10n.sectionQiblaAndShrine,
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => QiblaScreen(
                    locationController: _controller.locationController,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.explore_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            final palette = context.palette;
            final location = _controller.location;

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  children: [
                    if (location == null) ...[
                      LocationRequiredCard(
                        isLoadingGps: _controller.isLoadingGps,
                        onGpsPressed: _onGpsPressed,
                        onChooseCity: _onChooseCity,
                      ),
                    ] else ...[
                      _buildTimesContent(context, palette, location),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildTimesContent(
    BuildContext context,
    AppPalette palette,
    CityLocation location,
  ) {
    final l10n = context.l10n;
    final cityNow = TimezoneHelper.localNowForLocation(
      location: location,
      referenceNow: _now,
    );
    final today = _controller.timesForDate(cityNow);
    final next = _controller.nextPrayerFrom(_now, precomputedToday: today);
    if (today == null || next == null) {
      return LocationRequiredCard(
        isLoadingGps: _controller.isLoadingGps,
        onGpsPressed: _onGpsPressed,
        onChooseCity: _onChooseCity,
      );
    }

    final highLatNote =
        today.highLatitudeAdjustment == HighLatitudeAdjustment.polarFallback
            ? l10n.prayerHighLatPolarRule
            : (today.highLatitudeAdjustment ==
                    HighLatitudeAdjustment.seventhOfNight
                ? l10n.prayerHighLatSeventhRule
                : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // بطاقة الصلاة القادمة والعد التنازلي
        Container(
          padding: const EdgeInsets.all(AppSpacing.xl),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: <Color>[palette.bannerStart, palette.bannerEnd],
            ),
            borderRadius: BorderRadius.circular(AppRadii.lg),
          ),
          child: Column(
            children: [
              Text(
                l10n.prayerNextLabel,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: palette.onBanner),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${prayerTimeLabel(l10n, next.type)}'
                '${next.isTomorrow ? ' ${l10n.prayerTomorrowSuffix}' : ''}',
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(color: palette.onBanner),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                _formatCountdown(next.remaining),
                textDirection: TextDirection.ltr,
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  color: palette.onBanner,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // بطاقة الموقع (GPS أو اختيار مدينة أو إحداثيات يدوية)
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.location_on_rounded, color: palette.primary),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      location.displayLabel,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              if (location.hasWeakGpsSignal) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  l10n.gpsWeakSignalWarning,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: palette.accent),
                ),
              ],
              const SizedBox(height: AppSpacing.xs),
              Text(
                l10n.prayerMethodNote,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _controller.isLoadingGps ? null : _onGpsPressed,
                      icon: _controller.isLoadingGps
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location_rounded, size: 18),
                      label: Text(
                        _controller.isLoadingGps
                            ? l10n.prayerGpsLoading
                            : l10n.prayerUseGps,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _onChooseCity,
                      icon: const Icon(Icons.location_city_rounded, size: 18),
                      label: Text(
                        l10n.prayerChooseCity,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        if (highLatNote != null) ...[
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: palette.accentSoft,
              borderRadius: BorderRadius.circular(AppRadii.sm),
              border: Border.all(color: palette.accent),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded, color: palette.accent),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    highLatNote,
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(color: palette.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),

        // قائمة الأوقات
        Material(
          color: palette.surface,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.md),
            side: BorderSide(color: palette.border),
          ),
          child: Column(
            children: PrayerTimeType.values.map((type) {
              final isLast = type == PrayerTimeType.values.last;
              final isNext = !next.isTomorrow && next.type == type;
              final adj = _controller.adjustmentFor(type);

              return Column(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                    onTap: () => _onAdjustPrayer(type),
                    child: Ink(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.md,
                      ),
                      color: isNext ? palette.primarySoft : null,
                      child: Row(
                        children: [
                          Icon(
                            _prayerIcon(type),
                            color: isNext
                                ? palette.primary
                                : palette.textSecondary,
                            size: 22,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Text(
                              prayerTimeLabel(l10n, type),
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    color: isNext
                                        ? palette.primary
                                        : palette.textPrimary,
                                  ),
                            ),
                          ),
                          if (adj != 0) ...[
                            Text(
                              adj > 0 ? '+$adj' : '$adj',
                              textDirection: TextDirection.ltr,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(color: palette.accent),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                          ],
                          Text(
                            _formatTime(today[type]),
                            textDirection: TextDirection.ltr,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Icon(
                            Icons.tune_rounded,
                            size: 16,
                            color: palette.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (!isLast) const Divider(),
                ],
              );
            }).toList(),
          ),
        ),
        if (_controller.hasAnyAdjustment) ...[
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.danger,
              side: BorderSide(color: palette.danger),
            ),
            onPressed: _onResetAdjustments,
            icon: const Icon(Icons.restore_rounded),
            label: Text(l10n.prayerResetAdjustments),
          ),
        ],
      ],
    );
  }
}
