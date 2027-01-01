import 'package:flutter/material.dart';

import '../../core/location/location_controller.dart';
import '../../core/prayer/jafari_prayer_calculator.dart';
import '../../core/prayer/prayer_time_labels.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import 'prayer_notification_service.dart';
import 'prayer_notification_settings.dart';

/// شاشة إعدادات تنبيهات الصلاة بدون إنترنت (تشغيل/إيقاف لكل وقت + تذكير قبله بدقائق).
class PrayerNotificationsScreen extends StatefulWidget {
  const PrayerNotificationsScreen({
    super.key,
    required this.locationController,
  });

  final LocationController locationController;

  @override
  State<PrayerNotificationsScreen> createState() =>
      _PrayerNotificationsScreenState();
}

class _PrayerNotificationsScreenState extends State<PrayerNotificationsScreen> {
  PrayerNotificationSettings _settings = PrayerNotificationSettings.defaults;
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final loaded = await PrayerNotificationSettings.load();
    if (!mounted) {
      return;
    }
    setState(() {
      _settings = loaded;
      _isLoading = false;
    });
  }

  Future<bool> _showPermissionRationale() async {
    final l10n = context.l10n;
    final palette = context.palette;
    final allowed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.md),
            side: BorderSide(color: palette.border),
          ),
          title: Row(
            children: [
              Icon(Icons.notifications_active_rounded, color: palette.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  l10n.notifRationaleTitle,
                  style: Theme.of(dialogContext).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          content: Text(
            l10n.notifRationaleMessage,
            style: Theme.of(dialogContext).textTheme.bodyMedium,
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.gpsRationaleLater),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.gpsRationaleContinue),
            ),
          ],
        );
      },
    );
    return allowed ?? false;
  }

  Future<void> _applySettings(PrayerNotificationSettings next) async {
    setState(() {
      _settings = next;
      _isSaving = true;
    });
    await next.save();
    await PrayerNotificationService.rescheduleFromStorage();
    if (!mounted) {
      return;
    }
    setState(() => _isSaving = false);
  }

  Future<void> _onTogglePrayer(PrayerTimeType type, bool value) async {
    final wasNoneEnabled = !_settings.hasAnyEnabled;
    if (value && wasNoneEnabled) {
      final proceed = await _showPermissionRationale();
      if (!proceed || !mounted) {
        return;
      }
      final granted = await PrayerNotificationService.requestPermissions();
      if (!granted) {
        if (mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                duration: AppDurations.snackBar,
                content: Text(context.l10n.notifPermissionDenied),
              ),
            );
        }
        return;
      }
    }

    final updatedMap = Map<PrayerTimeType, bool>.from(_settings.enabledMap)
      ..[type] = value;
    await _applySettings(_settings.copyWith(enabledMap: updatedMap));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: AppDurations.snackBar,
          content: Text(context.l10n.notifSavedMessage),
        ),
      );
  }

  Future<void> _onReminderSelected(int minutes) async {
    if (_settings.reminderMinutesBefore == minutes) {
      return;
    }
    await _applySettings(_settings.copyWith(reminderMinutesBefore: minutes));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final hasLocation = widget.locationController.location != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.notifTitle),
        actions: [
          if (_isSaving)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
        ],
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
                      if (!hasLocation) ...[
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: palette.accentSoft,
                            borderRadius: BorderRadius.circular(AppRadii.sm),
                            border: Border.all(color: palette.accent),
                          ),
                          child: Text(
                            l10n.notifNoLocationWarning,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(color: palette.textPrimary),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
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
                            return Column(
                              children: [
                                SwitchListTile(
                                  title: Text(prayerTimeLabel(l10n, type)),
                                  value: _settings.isEnabled(type),
                                  onChanged: (v) => _onTogglePrayer(type, v),
                                ),
                                if (!isLast) const Divider(),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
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
                              l10n.notifReminderLabel,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              children: PrayerNotificationSettings
                                  .allowedReminderMinutes
                                  .map((minutes) {
                                final selected =
                                    _settings.reminderMinutesBefore == minutes;
                                final label = minutes == 0
                                    ? l10n.notifReminderOff
                                    : '$minutes ${l10n.prayerMinutesUnit}';
                                return ChoiceChip(
                                  label: Text(label),
                                  selected: selected,
                                  onSelected: (_) =>
                                      _onReminderSelected(minutes),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              l10n.notifNote,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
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
