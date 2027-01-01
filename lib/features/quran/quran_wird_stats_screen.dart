import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../notifications/prayer_notification_service.dart';
import 'quran_models.dart';
import 'quran_reading_service.dart';

enum _StatsPeriod {
  weekly,
  monthly,
  allTime,
}

/// شاشة الورد اليومي (مع تذكير اختياري) وإحصائيات قراءة القرآن المحلية.
class QuranWirdStatsScreen extends StatefulWidget {
  const QuranWirdStatsScreen({
    super.key,
    this.readingService = const QuranReadingService(),
    this.rescheduleNotification = true,
  });

  final QuranReadingService readingService;
  final bool rescheduleNotification;

  @override
  State<QuranWirdStatsScreen> createState() => _QuranWirdStatsScreenState();
}

class _QuranWirdStatsScreenState extends State<QuranWirdStatsScreen> {
  QuranWirdSettings _wird = QuranWirdSettings.defaults;
  QuranReadingStats _stats = QuranReadingStats.empty;
  int _notesCount = 0;
  _StatsPeriod _selectedPeriod = _StatsPeriod.weekly;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final results = await Future.wait<Object>(<Future<Object>>[
      widget.readingService.loadWirdSettings(),
      widget.readingService.loadStats(),
      widget.readingService.loadNotes(),
    ]);
    if (!mounted) {
      return;
    }
    setState(() {
      _wird = results[0] as QuranWirdSettings;
      _stats = results[1] as QuranReadingStats;
      _notesCount = (results[2] as Map<String, String>).length;
      _isLoading = false;
    });
  }

  Future<void> _updateWird(QuranWirdSettings next) async {
    final l10n = context.l10n;
    final reminderTitle = l10n.quranDailyWird;
    final reminderBody = l10n.quranWirdReminderBody;
    final enablingReminder = next.reminderEnabled && !_wird.reminderEnabled;
    setState(() => _wird = next);
    if (enablingReminder && widget.rescheduleNotification) {
      await PrayerNotificationService.requestPermissions();
    }
    await widget.readingService.saveWirdSettings(
      next,
      reminderTitle: reminderTitle,
      reminderBody: reminderBody,
      rescheduleNotification: widget.rescheduleNotification,
    );
  }

  Future<void> _pickReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _wird.reminderHour,
        minute: _wird.reminderMinute,
      ),
    );
    if (picked == null || !mounted) {
      return;
    }
    await _updateWird(
      _wird.copyWith(
        reminderHour: picked.hour,
        reminderMinute: picked.minute,
      ),
    );
  }

  String _formatTime(int hour, int minute) {
    final hh = hour.toString().padLeft(2, '0');
    final mm = minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  String _formatDuration(AppStrings l10n, int totalSeconds) {
    final minutes = totalSeconds ~/ 60;
    if (minutes < 60) {
      return '$minutes ${l10n.quranStatsMinutesShort}';
    }
    final hours = minutes ~/ 60;
    final rem = minutes % 60;
    return '$hours ${l10n.quranStatsHoursShort} $rem ${l10n.quranStatsMinutesShort}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final now = DateTime.now();
    final todayPages = _stats.pagesReadOn(now);
    final goalProgress = _stats.goalProgressFor(now, _wird.dailyGoalPages);
    final streak = _stats.streakDays(now);

    final last7Days = List<DateTime>.generate(
      7,
      (i) => DateTime(now.year, now.month, now.day - (6 - i)),
    );
    final periodSummary = switch (_selectedPeriod) {
      _StatsPeriod.weekly => _stats.windowSummary(now, 7),
      _StatsPeriod.monthly => _stats.windowSummary(now, 30),
      _StatsPeriod.allTime => (
          pages: _stats.totalPagesRead,
          seconds: _stats.totalSeconds,
          ayahs: _stats.totalAyahsRead,
          activeDays: _stats.activeDaysCount,
        ),
    };
    final completedList = _stats.completedSurahs.toList()..sort();

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.quranWirdAndStats),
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
                      // قسم الورد اليومي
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
                            Row(
                              children: [
                                Icon(
                                  Icons.bookmark_added_rounded,
                                  color: palette.primary,
                                  size: 22,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    l10n.quranDailyWird,
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                ),
                                Text(
                                  '$todayPages / ${_wird.dailyGoalPages}',
                                  textDirection: TextDirection.ltr,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(color: palette.primary),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            LinearProgressIndicator(
                              value: goalProgress,
                              minHeight: 9,
                              borderRadius: BorderRadius.circular(5),
                              backgroundColor: palette.surfaceMuted,
                              color: goalProgress >= 1.0
                                  ? palette.accent
                                  : palette.primary,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    l10n.quranDailyGoalPages,
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ),
                                IconButton(
                                  onPressed: _wird.dailyGoalPages >
                                          QuranWirdSettings.minDailyGoalPages
                                      ? () => _updateWird(
                                            _wird.copyWith(
                                              dailyGoalPages:
                                                  _wird.dailyGoalPages - 1,
                                            ),
                                          )
                                      : null,
                                  icon: const Icon(
                                    Icons.remove_circle_outline_rounded,
                                  ),
                                ),
                                Text(
                                  '${_wird.dailyGoalPages} ${l10n.quranPagesUnit}',
                                  style:
                                      Theme.of(context).textTheme.titleSmall,
                                ),
                                IconButton(
                                  onPressed: _wird.dailyGoalPages <
                                          QuranWirdSettings.maxDailyGoalPages
                                      ? () => _updateWird(
                                            _wird.copyWith(
                                              dailyGoalPages:
                                                  _wird.dailyGoalPages + 1,
                                            ),
                                          )
                                      : null,
                                  icon: const Icon(
                                    Icons.add_circle_outline_rounded,
                                  ),
                                ),
                              ],
                            ),
                            const Divider(),
                            Material(
                              type: MaterialType.transparency,
                              child: SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                secondary: Icon(
                                  Icons.notifications_active_outlined,
                                  color: palette.primary,
                                ),
                                title: Text(l10n.quranWirdReminder),
                                value: _wird.reminderEnabled,
                                onChanged: (value) => _updateWird(
                                  _wird.copyWith(reminderEnabled: value),
                                ),
                              ),
                            ),
                            if (_wird.reminderEnabled)
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: OutlinedButton.icon(
                                  onPressed: _pickReminderTime,
                                  icon: const Icon(
                                    Icons.access_time_rounded,
                                    size: 18,
                                  ),
                                  label: Text(
                                    '${l10n.quranWirdReminderTime}: '
                                    '${_formatTime(_wird.reminderHour, _wird.reminderMinute)}',
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      // قسم إحصائيات القراءة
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
                            Row(
                              children: [
                                Icon(
                                  Icons.insights_rounded,
                                  color: palette.primary,
                                  size: 22,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Text(
                                  l10n.quranStatsTitle,
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              children: [
                                _StatChip(
                                  label: l10n.quranStatsTodayPages,
                                  value: '$todayPages',
                                ),
                                _StatChip(
                                  label: l10n.quranStatsStreakDays,
                                  value: '$streak ${l10n.quranStatsDaysUnit}',
                                ),
                                _StatChip(
                                  label: l10n.quranStatsSavedNotes,
                                  value: '$_notesCount',
                                ),
                                _StatChip(
                                  label: l10n.quranStatsCompletedSurahs,
                                  value: '${completedList.length} / 114',
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Wrap(
                              spacing: AppSpacing.xs,
                              runSpacing: AppSpacing.xs,
                              children: [
                                ChoiceChip(
                                  label: Text(l10n.quranStatsPeriodWeekly),
                                  selected:
                                      _selectedPeriod == _StatsPeriod.weekly,
                                  onSelected: (_) => setState(
                                    () =>
                                        _selectedPeriod = _StatsPeriod.weekly,
                                  ),
                                ),
                                ChoiceChip(
                                  label: Text(l10n.quranStatsPeriodMonthly),
                                  selected:
                                      _selectedPeriod == _StatsPeriod.monthly,
                                  onSelected: (_) => setState(
                                    () =>
                                        _selectedPeriod = _StatsPeriod.monthly,
                                  ),
                                ),
                                ChoiceChip(
                                  label: Text(l10n.quranStatsPeriodAllTime),
                                  selected:
                                      _selectedPeriod == _StatsPeriod.allTime,
                                  onSelected: (_) => setState(
                                    () =>
                                        _selectedPeriod = _StatsPeriod.allTime,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              children: [
                                _StatChip(
                                  label: l10n.quranStatsTotalPages,
                                  value: '${periodSummary.pages}',
                                ),
                                _StatChip(
                                  label: l10n.quranStatsTotalTime,
                                  value: _formatDuration(
                                    l10n,
                                    periodSummary.seconds,
                                  ),
                                ),
                                _StatChip(
                                  label: l10n.quranStatsAyahsLabel,
                                  value: '${periodSummary.ayahs}',
                                ),
                                _StatChip(
                                  label: l10n.quranStatsActiveDays,
                                  value:
                                      '${periodSummary.activeDays} ${l10n.quranStatsDaysUnit}',
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              '${l10n.quranStatsCompletedSurahs} (${completedList.length} / 114)',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(color: palette.textSecondary),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            if (completedList.isEmpty)
                              Text(
                                l10n.quranStatsNoCompletedSurahs,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: palette.textSecondary),
                              )
                            else
                              Wrap(
                                spacing: AppSpacing.xs,
                                runSpacing: AppSpacing.xs,
                                children: [
                                  for (final num in completedList)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.sm,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: palette.primarySoft,
                                        borderRadius:
                                            BorderRadius.circular(AppRadii.sm),
                                      ),
                                      child: Text(
                                        QuranSurahNames.nameFor(num),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: palette.primary),
                                      ),
                                    ),
                                ],
                              ),
                            const SizedBox(height: AppSpacing.lg),
                            Text(
                              l10n.quranStatsLast7Days,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(color: palette.textSecondary),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            for (final day in last7Days) ...[
                              Padding(
                                padding: const EdgeInsets.only(
                                  bottom: AppSpacing.xs,
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 52,
                                      child: Text(
                                        '${day.month}/${day.day}',
                                        textDirection: TextDirection.ltr,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: palette.textSecondary,
                                            ),
                                      ),
                                    ),
                                    Expanded(
                                      child: LinearProgressIndicator(
                                        value: _stats.goalProgressFor(
                                          day,
                                          _wird.dailyGoalPages,
                                        ),
                                        minHeight: 7,
                                        borderRadius: BorderRadius.circular(4),
                                        backgroundColor: palette.surfaceMuted,
                                        color: palette.primary,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    SizedBox(
                                      width: 28,
                                      child: Text(
                                        '${_stats.pagesReadOn(day)}',
                                        textAlign: TextAlign.end,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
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

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      constraints: const BoxConstraints(minWidth: 120),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.textSecondary,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: palette.primary,
                ),
          ),
        ],
      ),
    );
  }
}
