import 'package:flutter/material.dart';

import '../../core/feedback/app_confirmation.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import 'prayer_tracker_service.dart';

/// شاشة متابعة الصلوات اليومية وعداد القضاء والإحصائيات البسيطة.
class PrayerTrackerScreen extends StatefulWidget {
  const PrayerTrackerScreen({
    super.key,
    this.service,
  });

  final PrayerTrackerService? service;

  @override
  State<PrayerTrackerScreen> createState() => _PrayerTrackerScreenState();
}

class _PrayerTrackerScreenState extends State<PrayerTrackerScreen> {
  late final PrayerTrackerService _service;
  PrayerTrackerState _state = PrayerTrackerState.empty;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? const PrayerTrackerService();
    _load();
  }

  Future<void> _load() async {
    final loaded = await _service.load();
    if (!mounted) {
      return;
    }
    setState(() {
      _state = loaded;
      _isLoading = false;
    });
  }

  String _prayerName(AppStrings l10n, TrackedPrayer prayer) {
    switch (prayer) {
      case TrackedPrayer.fajr:
        return l10n.prayerFajr;
      case TrackedPrayer.dhuhr:
        return l10n.prayerDhuhr;
      case TrackedPrayer.asr:
        return l10n.prayerAsr;
      case TrackedPrayer.maghrib:
        return l10n.prayerMaghrib;
      case TrackedPrayer.isha:
        return l10n.prayerIsha;
    }
  }

  Future<void> _toggleToday(TrackedPrayer prayer, bool done) async {
    final key = PrayerTrackerState.dateKey(DateTime.now());
    final updatedLog = Map<String, Set<TrackedPrayer>>.from(_state.dailyLog);
    final set = Set<TrackedPrayer>.from(updatedLog[key] ?? const <TrackedPrayer>{});
    if (done) {
      set.add(prayer);
    } else {
      set.remove(prayer);
    }
    if (set.isEmpty) {
      updatedLog.remove(key);
    } else {
      updatedLog[key] = set;
    }
    final next = PrayerTrackerState(
      dailyLog: updatedLog,
      qadaCounts: _state.qadaCounts,
    );
    setState(() => _state = next);
    await _service.save(next);
  }

  Future<void> _adjustQada(TrackedPrayer prayer, int delta) async {
    final current = _state.qadaFor(prayer);
    final updated = (current + delta).clamp(0, 100000);
    if (updated == current) {
      return;
    }
    final map = Map<TrackedPrayer, int>.from(_state.qadaCounts)
      ..[prayer] = updated;
    final next = PrayerTrackerState(
      dailyLog: _state.dailyLog,
      qadaCounts: map,
    );
    setState(() => _state = next);
    await _service.save(next);
  }

  Future<void> _resetQada() async {
    final l10n = context.l10n;
    final confirmed = await AppConfirmation.confirmDangerousAction(
      context,
      title: l10n.trackerResetQadaTitle,
      message: l10n.trackerResetQadaMessage,
      confirmLabel: l10n.confirmYes,
      cancelLabel: l10n.confirmNo,
    );
    if (!confirmed || !mounted) {
      return;
    }
    final next = PrayerTrackerState(
      dailyLog: _state.dailyLog,
      qadaCounts: PrayerTrackerState.empty.qadaCounts,
    );
    setState(() => _state = next);
    await _service.save(next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final now = DateTime.now();
    final weekStats = _state.summaryForDays(now, 7);
    final monthStats = _state.summaryForDays(now, 30);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.trackerTitle),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    children: [
                      // إحصائية بسيطة
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(AppRadii.md),
                          border: Border.all(color: palette.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              l10n.trackerStatsTitle,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            _StatBarRow(
                              label: l10n.trackerLast7Days,
                              summary: weekStats,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            _StatBarRow(
                              label: l10n.trackerLast30Days,
                              summary: monthStats,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      // صلوات اليوم
                      Text(
                        l10n.trackerTodayTitle,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Material(
                        color: palette.surface,
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadii.md),
                          side: BorderSide(color: palette.border),
                        ),
                        child: Column(
                          children: List<Widget>.generate(
                            TrackedPrayer.values.length,
                            (i) {
                              final prayer = TrackedPrayer.values[i];
                              final checked = _state.isCompleted(now, prayer);
                              return Column(
                                children: [
                                  CheckboxListTile(
                                    title: Text(_prayerName(l10n, prayer)),
                                    value: checked,
                                    onChanged: (v) =>
                                        _toggleToday(prayer, v ?? false),
                                  ),
                                  if (i < TrackedPrayer.values.length - 1)
                                    const Divider(),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      // عداد القضاء
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${l10n.trackerQadaTitle} (${_state.totalQada})',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          if (_state.totalQada > 0)
                            TextButton(
                              onPressed: _resetQada,
                              child: Text(
                                l10n.trackerResetQadaButton,
                                style: TextStyle(color: palette.danger),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Material(
                        color: palette.surface,
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadii.md),
                          side: BorderSide(color: palette.border),
                        ),
                        child: Column(
                          children: List<Widget>.generate(
                            TrackedPrayer.values.length,
                            (i) {
                              final prayer = TrackedPrayer.values[i];
                              final count = _state.qadaFor(prayer);
                              return Column(
                                children: [
                                  ListTile(
                                    title: Text(_prayerName(l10n, prayer)),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          onPressed: count > 0
                                              ? () => _adjustQada(prayer, -1)
                                              : null,
                                          icon: const Icon(
                                            Icons.remove_circle_outline_rounded,
                                          ),
                                        ),
                                        SizedBox(
                                          width: 44,
                                          child: Text(
                                            '$count',
                                            textAlign: TextAlign.center,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium,
                                          ),
                                        ),
                                        IconButton(
                                          onPressed: () =>
                                              _adjustQada(prayer, 1),
                                          icon: const Icon(
                                            Icons.add_circle_outline_rounded,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (i < TrackedPrayer.values.length - 1)
                                    const Divider(),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _StatBarRow extends StatelessWidget {
  const _StatBarRow({
    required this.label,
    required this.summary,
  });

  final String label;
  final PrayerStatsSummary summary;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label, style: Theme.of(context).textTheme.bodyLarge),
            ),
            Text(
              '${summary.completed}/${summary.possible} (${summary.percent}%)',
              textDirection: TextDirection.ltr,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        LinearProgressIndicator(
          value: summary.ratio,
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
          backgroundColor: palette.surfaceMuted,
          color: palette.primary,
        ),
      ],
    );
  }
}
