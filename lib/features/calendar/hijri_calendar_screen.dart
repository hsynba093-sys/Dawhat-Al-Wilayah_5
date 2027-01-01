import 'package:flutter/material.dart';

import '../../core/calendar/hijri_calendar.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import 'hijri_calendar_service.dart';

/// شاشة التقويم الهجري مع تعديل يدوي (-2 إلى +2) وقائمة مناسبات من ملف JSON محلي.
class HijriCalendarScreen extends StatefulWidget {
  const HijriCalendarScreen({
    super.key,
    this.service,
  });

  final HijriCalendarService? service;

  @override
  State<HijriCalendarScreen> createState() => _HijriCalendarScreenState();
}

class _HijriCalendarScreenState extends State<HijriCalendarScreen> {
  late final HijriCalendarService _service;
  int _adjustmentDays = 0;
  List<HijriEvent> _events = const <HijriEvent>[];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? const HijriCalendarService();
    _load();
  }

  Future<void> _load() async {
    final adj = await _service.loadAdjustmentDays();
    final events = await _service.loadEvents();
    if (!mounted) {
      return;
    }
    setState(() {
      _adjustmentDays = adj;
      _events = events;
      _isLoading = false;
    });
  }

  Future<void> _setAdjustment(int days) async {
    final clamped = days.clamp(
      HijriCalendar.minAdjustmentDays,
      HijriCalendar.maxAdjustmentDays,
    );
    if (clamped == _adjustmentDays) {
      return;
    }
    setState(() => _adjustmentDays = clamped);
    await _service.saveAdjustmentDays(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final now = DateTime.now();
    final hijriToday = HijriCalendar.fromGregorian(
      now,
      adjustmentDays: _adjustmentDays,
    );
    final gregorianLabel =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.hijriTitle),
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
                      // بطاقة التاريخ الهجري والميلادي
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: AlignmentDirectional.topStart,
                            end: AlignmentDirectional.bottomEnd,
                            colors: <Color>[
                              palette.bannerStart,
                              palette.bannerEnd,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(AppRadii.lg),
                        ),
                        child: Column(
                          children: [
                            Text(
                              l10n.hijriTodayLabel,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(color: palette.onBanner),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              hijriToday.formatAr(),
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(color: palette.onBanner),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              gregorianLabel,
                              textDirection: TextDirection.ltr,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(color: palette.onBanner),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      // تعديل يدوي -2..+2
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
                              l10n.hijriAdjustLabel,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              alignment: WrapAlignment.center,
                              children: <int>[-2, -1, 0, 1, 2].map((d) {
                                final label = d > 0 ? '+$d' : '$d';
                                return ChoiceChip(
                                  label: Text(
                                    label,
                                    textDirection: TextDirection.ltr,
                                  ),
                                  selected: _adjustmentDays == d,
                                  onSelected: (_) => _setAdjustment(d),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      // قائمة المناسبات التجريبية
                      Text(
                        l10n.hijriEventsTitle,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (_events.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(AppRadii.md),
                            border: Border.all(color: palette.border),
                          ),
                          child: Text(
                            l10n.hijriEventsEmpty,
                            style: Theme.of(context).textTheme.bodyMedium,
                            textAlign: TextAlign.center,
                          ),
                        )
                      else
                        Material(
                          color: palette.surface,
                          clipBehavior: Clip.antiAlias,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppRadii.md),
                            side: BorderSide(color: palette.border),
                          ),
                          child: Column(
                            children: List<Widget>.generate(_events.length, (i) {
                              final ev = _events[i];
                              final monthName = HijriDate(
                                year: hijriToday.year,
                                month: ev.month,
                                day: ev.day,
                              ).monthNameAr;
                              final isToday = ev.month == hijriToday.month &&
                                  ev.day == hijriToday.day;
                              return Column(
                                children: [
                                  ListTile(
                                    leading: CircleAvatar(
                                      backgroundColor: isToday
                                          ? palette.primary
                                          : palette.primarySoft,
                                      foregroundColor: isToday
                                          ? Colors.white
                                          : palette.primary,
                                      child: Text('${ev.day}'),
                                    ),
                                    title: Text(ev.title),
                                    subtitle: Text(
                                      ev.note.isEmpty
                                          ? monthName
                                          : '$monthName • ${ev.note}',
                                    ),
                                  ),
                                  if (i < _events.length - 1) const Divider(),
                                ],
                              );
                            }),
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
