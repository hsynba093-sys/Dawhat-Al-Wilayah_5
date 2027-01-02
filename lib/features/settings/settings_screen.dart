import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/feedback/app_confirmation.dart';
import '../../core/location/location_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../backup/backup_service.dart';
import '../notifications/prayer_notification_service.dart';
import '../notifications/prayer_notifications_screen.dart';
import '../onboarding/welcome_screen.dart';
import '../quran/quran_recitation_contracts.dart';
import '../quran/quran_service.dart';
import 'settings_controller.dart';

/// شاشة الإعدادات: المظهر (فاتح / داكن)، حجم الخط، اللغة، إعادة الضبط، التنبيهات والنسخ الاحتياطي.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
    this.locationController,
    this.backupService = const BackupService(),
  });

  static const String appVersion = '0.2.0+53';

  final SettingsController controller;
  final LocationController? locationController;
  final BackupService backupService;

  String _fontLabel(AppStrings l10n, double scale) {
    if (scale <= 0.92) {
      return l10n.fontSmall;
    }
    if (scale <= 1.05) {
      return l10n.fontNormal;
    }
    if (scale <= 1.2) {
      return l10n.fontLarge;
    }
    return l10n.fontExtraLarge;
  }

  Future<void> _onThemeSelected(
    BuildContext context,
    ThemeMode newMode,
  ) async {
    final previousMode = controller.themeMode;
    if (previousMode == newMode) {
      return;
    }
    await controller.setThemeMode(newMode);
    if (!context.mounted) {
      return;
    }
    final l10n = context.l10n;
    AppConfirmation.showUndoBanner(
      context,
      message: l10n.themeChangedMessage,
      undoLabel: l10n.undoAction,
      onUndo: () {
        controller.setThemeMode(previousMode);
      },
    );
  }

  Future<void> _onFontScaleSelected(
    BuildContext context,
    double newScale,
  ) async {
    final previousScale = controller.fontScale;
    if ((previousScale - newScale).abs() < 0.001) {
      return;
    }
    await controller.setFontScale(newScale);
    if (!context.mounted) {
      return;
    }
    final l10n = context.l10n;
    AppConfirmation.showUndoBanner(
      context,
      message: l10n.fontSizeChangedMessage,
      undoLabel: l10n.undoAction,
      onUndo: () {
        controller.setFontScale(previousScale);
      },
    );
  }

  Future<void> _onResetPressed(BuildContext context) async {
    final l10n = context.l10n;
    final confirmed = await AppConfirmation.confirmDangerousAction(
      context,
      title: l10n.resetDialogTitle,
      message: l10n.resetDialogMessage,
      confirmLabel: l10n.confirmYes,
      cancelLabel: l10n.confirmNo,
    );
    if (!confirmed || !context.mounted) {
      return;
    }
    await controller.reset();
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: AppDurations.snackBar,
          content: Text(l10n.settingsResetMessage),
        ),
      );
  }

  Future<void> _onExportBackup(BuildContext context) async {
    final l10n = context.l10n;
    final exported = await backupService.exportToFile(
      dialogTitle: l10n.backupExportButton,
    );
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: AppDurations.snackBar,
          content: Text(
            exported ? l10n.backupExportDone : l10n.backupExportCancelled,
          ),
        ),
      );
  }

  Future<void> _onImportBackup(BuildContext context) async {
    final l10n = context.l10n;
    final validation = await backupService.pickAndValidateFile();
    if (validation == null || !context.mounted) {
      return;
    }
    if (!validation.isValid) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: AppDurations.snackBar,
            content: Text(l10n.backupInvalidFile),
          ),
        );
      return;
    }

    final confirmed = await AppConfirmation.confirmDangerousAction(
      context,
      title: l10n.backupImportConfirmTitle,
      message: l10n.backupImportConfirmMessage,
      confirmLabel: l10n.confirmYes,
      cancelLabel: l10n.confirmNo,
    );
    if (!confirmed || !context.mounted) {
      return;
    }

    final applied = await backupService.applyValidatedData(validation.data);
    if (applied) {
      await controller.load();
      await locationController?.load();
      await PrayerNotificationService.rescheduleFromStorage();
    }
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: AppDurations.snackBar,
          content: Text(
            applied ? l10n.backupImportDone : l10n.backupInvalidFile,
          ),
        ),
      );
  }

  void _openNotifications(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _NotificationsRouteHost(
          locationController: locationController,
        ),
      ),
    );
  }

  void _replayWelcome(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WelcomeScreen(
          settingsController: controller,
          locationController: locationController,
          popOnFinish: true,
        ),
      ),
    );
  }

  Future<void> _copyTanzilLink(BuildContext context) async {
    await Clipboard.setData(
      const ClipboardData(text: QuranService.tanzilUrl),
    );
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: AppDurations.snackBar,
          content: Text(context.l10n.quranTanzilLinkCopied),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settingsTitle),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final palette = context.palette;
            final isDark = controller.themeMode == ThemeMode.dark;

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  children: [
                    _SectionCard(
                      title: l10n.appearanceSection,
                      icon: isDark
                          ? Icons.dark_mode_rounded
                          : Icons.light_mode_rounded,
                      child: Row(
                        children: [
                          Expanded(
                            child: _ChoiceTile(
                              label: l10n.lightMode,
                              icon: Icons.light_mode_rounded,
                              selected: !isDark,
                              onTap: () =>
                                  _onThemeSelected(context, ThemeMode.light),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: _ChoiceTile(
                              label: l10n.darkMode,
                              icon: Icons.dark_mode_rounded,
                              selected: isDark,
                              onTap: () =>
                                  _onThemeSelected(context, ThemeMode.dark),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _SectionCard(
                      title: l10n.fontSizeSection,
                      icon: Icons.text_fields_rounded,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: SettingsController.fontScaleSteps
                                .map((double scale) {
                              final selected =
                                  (controller.fontScale - scale).abs() < 0.01;
                              return _ChipChoice(
                                label: _fontLabel(l10n, scale),
                                selected: selected,
                                onTap: () =>
                                    _onFontScaleSelected(context, scale),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Container(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            decoration: BoxDecoration(
                              color: palette.surfaceMuted,
                              borderRadius:
                                  BorderRadius.circular(AppRadii.sm),
                              border: Border.all(color: palette.border),
                            ),
                            child: Text(
                              l10n.fontPreviewLabel,
                              style: Theme.of(context).textTheme.bodyLarge,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _SectionCard(
                      title: l10n.languageSection,
                      icon: Icons.language_rounded,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  l10n.languageCurrentValue,
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                              Icon(
                                Icons.check_circle_outline_rounded,
                                color: palette.primary,
                                size: 22,
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            l10n.languageFutureNote,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _SectionCard(
                      title: l10n.resetSection,
                      icon: Icons.restore_rounded,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: palette.danger,
                          side: BorderSide(color: palette.danger),
                        ),
                        onPressed: () => _onResetPressed(context),
                        icon: const Icon(Icons.restore_rounded),
                        label: Text(l10n.resetSettingsButton),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _SectionCard(
                      title: l10n.notifTitle,
                      icon: Icons.notifications_outlined,
                      child: OutlinedButton.icon(
                        onPressed: () => _openNotifications(context),
                        icon: const Icon(Icons.notifications_active_outlined),
                        label: Text(l10n.notifTitle),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _SectionCard(
                      title: l10n.backupSection,
                      icon: Icons.backup_outlined,
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _onExportBackup(context),
                              icon: const Icon(Icons.upload_file_rounded),
                              label: Text(l10n.backupExportButton),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _onImportBackup(context),
                              icon: const Icon(Icons.download_rounded),
                              label: Text(l10n.backupImportButton),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _SectionCard(
                      title: l10n.aboutSection,
                      icon: Icons.info_outline_rounded,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            l10n.aboutDescription,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Divider(color: palette.border, height: 1),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            l10n.aboutSourcesTitle,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(color: palette.textPrimary),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            l10n.aboutGeoNamesAttribution,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(color: palette.textPrimary),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Wrap(
                            spacing: AppSpacing.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                l10n.aboutQuranSourceShort,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: palette.textSecondary),
                              ),
                              InkWell(
                                borderRadius: BorderRadius.circular(4),
                                onTap: () => _copyTanzilLink(context),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                    vertical: 1,
                                  ),
                                  child: Text(
                                    QuranService.tanzilUrl,
                                    textDirection: TextDirection.ltr,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: palette.primary,
                                          decoration: TextDecoration.underline,
                                          decorationColor: palette.primary,
                                        ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            l10n.aboutSurahNamesFontAttribution,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: palette.textSecondary),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            QuranFoundationRecitationSource
                                .allRecitersAttribution,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: palette.textSecondary),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            '${l10n.aboutVersionLabel}: $appVersion',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: palette.textSecondary),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          OutlinedButton.icon(
                            onPressed: () => _replayWelcome(context),
                            icon: const Icon(Icons.slideshow_rounded),
                            label: Text(l10n.welcomeReplayButton),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          OutlinedButton.icon(
                            onPressed: () => showLicensePage(
                              context: context,
                              applicationName: l10n.appName,
                            ),
                            icon: const Icon(Icons.description_outlined),
                            label: Text(l10n.aboutLicensesButton),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// مضيف آمن ينشئ ويدير [LocationController] مؤقتاً إذا فُتحت الإعدادات بدونه.
class _NotificationsRouteHost extends StatefulWidget {
  const _NotificationsRouteHost({this.locationController});

  final LocationController? locationController;

  @override
  State<_NotificationsRouteHost> createState() =>
      _NotificationsRouteHostState();
}

class _NotificationsRouteHostState extends State<_NotificationsRouteHost> {
  late final LocationController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.locationController == null;
    _controller = widget.locationController ?? LocationController();
    if (_ownsController) {
      _controller.load();
    }
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PrayerNotificationsScreen(locationController: _controller);
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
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
              Icon(icon, color: palette.primary, size: 22),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          child,
        ],
      ),
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Material(
      color: selected ? palette.primarySoft : palette.background,
      borderRadius: BorderRadius.circular(AppRadii.sm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.sm),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.sm),
            border: Border.all(
              color: selected ? palette.primary : palette.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 20,
                color: selected ? palette.primary : palette.textSecondary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color:
                            selected ? palette.primary : palette.textPrimary,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChipChoice extends StatelessWidget {
  const _ChipChoice({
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
      color: selected ? palette.primary : palette.background,
      borderRadius: BorderRadius.circular(AppRadii.sm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.sm),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm + 2,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.sm),
            border: Border.all(
              color: selected ? palette.primary : palette.border,
            ),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: selected ? Colors.white : palette.textPrimary,
                ),
          ),
        ),
      ),
    );
  }
}
