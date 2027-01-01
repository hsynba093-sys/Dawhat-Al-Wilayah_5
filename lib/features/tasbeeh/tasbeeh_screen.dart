import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/feedback/app_confirmation.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import 'tasbeeh_controller.dart';
import 'tasbeeh_service.dart';

/// شاشة التسبيح: تسبيحة الزهراء عليها السلام، التسبيح المفتوح، والتسبيح المخصص.
class TasbeehScreen extends StatefulWidget {
  const TasbeehScreen({super.key, this.controller});

  final TasbeehController? controller;

  @override
  State<TasbeehScreen> createState() => _TasbeehScreenState();
}

class _TasbeehScreenState extends State<TasbeehScreen> {
  late final TasbeehController _controller;
  late final bool _ownsController;
  Timer? _bounceTimer;
  double _buttonScale = 1.0;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? TasbeehController();
    if (_ownsController) {
      _controller.load();
    }
  }

  @override
  void dispose() {
    _bounceTimer?.cancel();
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  String _currentPhrase(AppStrings l10n) {
    switch (_controller.mode) {
      case TasbeehMode.zahra:
        switch (_controller.zahraPhaseIndex) {
          case 0:
            return l10n.dhikrAllahuAkbar;
          case 1:
            return l10n.dhikrAlhamdulillah;
          case 2:
            return l10n.dhikrSubhanallah;
          default:
            return l10n.tasbeehCompleted;
        }
      case TasbeehMode.open:
        return l10n.tasbeehModeOpen;
      case TasbeehMode.custom:
        return _controller.customPhrase.isEmpty
            ? l10n.tasbeehCustomDefaultPhrase
            : _controller.customPhrase;
    }
  }

  Future<void> _onTapCount() async {
    setState(() => _buttonScale = 0.96);
    final transitioned = await _controller.increment();
    if (!mounted) {
      return;
    }
    if (_controller.vibrationEnabled) {
      if (transitioned) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.lightImpact();
      }
    }
    if (_controller.soundEnabled) {
      SystemSound.play(SystemSoundType.click);
    }
    _bounceTimer?.cancel();
    _bounceTimer = Timer(const Duration(milliseconds: 90), () {
      if (mounted) {
        setState(() => _buttonScale = 1.0);
      }
    });
  }

  Future<void> _onResetPressed() async {
    final l10n = context.l10n;
    final confirmed = await AppConfirmation.confirmDangerousAction(
      context,
      title: l10n.tasbeehResetTitle,
      message: l10n.tasbeehResetMessage,
      confirmLabel: l10n.confirmYes,
      cancelLabel: l10n.confirmNo,
    );
    if (!confirmed || !mounted) {
      return;
    }
    await _controller.resetCurrent();
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: AppDurations.snackBar,
          content: Text(l10n.tasbeehResetDone),
        ),
      );
  }

  Future<void> _onEditCustom() async {
    final l10n = context.l10n;
    String phraseDraft = _controller.customPhrase.isEmpty
        ? l10n.tasbeehCustomDefaultPhrase
        : _controller.customPhrase;
    String targetDraft = _controller.customTarget.toString();
    String? errorText;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final palette = dialogContext.palette;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: palette.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.md),
                side: BorderSide(color: palette.border),
              ),
              title: Text(
                l10n.tasbeehCustomTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    initialValue: phraseDraft,
                    onChanged: (value) => phraseDraft = value,
                    decoration: InputDecoration(
                      labelText: l10n.tasbeehCustomPhraseLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    initialValue: targetDraft,
                    onChanged: (value) => targetDraft = value,
                    keyboardType: TextInputType.number,
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    decoration: InputDecoration(
                      labelText: l10n.tasbeehCustomTargetLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      errorText!,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: palette.danger,
                          ),
                    ),
                  ],
                ],
              ),
              actions: [
                OutlinedButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(l10n.tasbeehCancel),
                ),
                ElevatedButton(
                  onPressed: () {
                    final phrase = phraseDraft.trim();
                    final parsed = int.tryParse(targetDraft.trim());
                    if (phrase.isEmpty || parsed == null || parsed < 1) {
                      setDialogState(() {
                        errorText = l10n.tasbeehCustomValidation;
                      });
                      return;
                    }
                    Navigator.of(dialogContext).pop(true);
                  },
                  child: Text(l10n.tasbeehSave),
                ),
              ],
            );
          },
        );
      },
    );

    if (saved == true && mounted) {
      final parsed = int.tryParse(targetDraft.trim()) ?? 33;
      await _controller.updateCustom(
        phrase: phraseDraft.trim(),
        target: parsed,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.sectionTasbeeh),
        actions: [
          IconButton(
            tooltip: l10n.tasbeehResetButton,
            onPressed: _onResetPressed,
            icon: const Icon(Icons.restore_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            final palette = context.palette;
            final target = _controller.currentTarget;
            final progress = _controller.currentProgress;
            final isCompleted = _controller.isCurrentCompleted;

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  children: [
                    _ModeSelector(
                      selectedMode: _controller.mode,
                      onSelected: _controller.setMode,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    if (_controller.mode == TasbeehMode.zahra) ...[
                      _ZahraStepsBar(
                        activePhase: _controller.zahraPhaseIndex,
                        totalCount: _controller.zahraCount,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    if (_controller.mode == TasbeehMode.custom) ...[
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton.icon(
                          onPressed: _onEditCustom,
                          icon: const Icon(Icons.edit_rounded, size: 18),
                          label: Text(l10n.tasbeehCustomEdit),
                        ),
                      ),
                    ],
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
                          Text(
                            _currentPhrase(l10n),
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(color: palette.primary),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          if (_controller.mode == TasbeehMode.zahra)
                            Text(
                              '${l10n.tasbeehTotalLabel}: ${_controller.zahraCount} / ${TasbeehController.zahraTotal}',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          const SizedBox(height: AppSpacing.xl),
                          AnimatedScale(
                            scale: _buttonScale,
                            duration: const Duration(milliseconds: 90),
                            child: Semantics(
                              button: true,
                              label: isCompleted
                                  ? l10n.tasbeehTapToRestart
                                  : l10n.tasbeehTapToCount,
                              child: SizedBox(
                                width: 210,
                                height: 210,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    if (progress != null)
                                      SizedBox(
                                        width: 210,
                                        height: 210,
                                        child: CircularProgressIndicator(
                                          value: progress,
                                          strokeWidth: 8,
                                          backgroundColor: palette.primarySoft,
                                          color: isCompleted
                                              ? palette.accent
                                              : palette.primary,
                                        ),
                                      ),
                                    Material(
                                      color: isCompleted
                                          ? palette.accentSoft
                                          : palette.primarySoft,
                                      shape: const CircleBorder(),
                                      child: InkWell(
                                        customBorder: const CircleBorder(),
                                        onTap: _onTapCount,
                                        child: SizedBox(
                                          width: 186,
                                          height: 186,
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Text(
                                                '${_controller.currentDisplayCount}',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .headlineLarge
                                                    ?.copyWith(
                                                      fontSize: 44,
                                                      color: isCompleted
                                                          ? palette.accent
                                                          : palette.primary,
                                                    ),
                                              ),
                                              if (target != null)
                                                Text(
                                                  '/ $target',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodyMedium,
                                                ),
                                              const SizedBox(
                                                  height: AppSpacing.sm),
                                              Text(
                                                isCompleted
                                                    ? l10n.tasbeehTapToRestart
                                                    : l10n.tasbeehTapToCount,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium,
                                                textAlign: TextAlign.center,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Material(
                      color: palette.surface,
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadii.md),
                        side: BorderSide(color: palette.border),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.sm,
                        ),
                        child: Column(
                          children: [
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              secondary: Icon(
                                Icons.vibration_rounded,
                                color: palette.primary,
                              ),
                              title: Text(l10n.tasbeehVibration),
                              value: _controller.vibrationEnabled,
                              onChanged: _controller.setVibrationEnabled,
                            ),
                            const Divider(),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              secondary: Icon(
                                Icons.volume_up_rounded,
                                color: palette.primary,
                              ),
                              title: Text(l10n.tasbeehSound),
                              value: _controller.soundEnabled,
                              onChanged: _controller.setSoundEnabled,
                            ),
                          ],
                        ),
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

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({
    required this.selectedMode,
    required this.onSelected,
  });

  final TasbeehMode selectedMode;
  final ValueChanged<TasbeehMode> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;

    final entries = <(TasbeehMode, String)>[
      (TasbeehMode.zahra, l10n.tasbeehModeZahra),
      (TasbeehMode.open, l10n.tasbeehModeOpen),
      (TasbeehMode.custom, l10n.tasbeehModeCustom),
    ];

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: palette.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: entries.map((entry) {
          final isSelected = entry.$1 == selectedMode;
          return Expanded(
            child: Material(
              color: isSelected ? palette.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadii.sm - 2),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadii.sm - 2),
                onTap: () => onSelected(entry.$1),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: AppSpacing.sm + 2,
                    horizontal: AppSpacing.xs,
                  ),
                  child: Text(
                    entry.$2,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color:
                              isSelected ? Colors.white : palette.textPrimary,
                        ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _ZahraStepsBar extends StatelessWidget {
  const _ZahraStepsBar({
    required this.activePhase,
    required this.totalCount,
  });

  final int activePhase;
  final int totalCount;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final steps = <(int, String, int)>[
      (0, l10n.dhikrAllahuAkbar, TasbeehController.zahraPhase1),
      (1, l10n.dhikrAlhamdulillah, TasbeehController.zahraPhase2),
      (2, l10n.dhikrSubhanallah, TasbeehController.zahraPhase3),
    ];

    return Row(
      children: steps.map((step) {
        final isActive = activePhase == step.$1;
        final isDone = activePhase > step.$1 ||
            totalCount >= TasbeehController.zahraTotal;

        return Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: isActive
                  ? palette.primarySoft
                  : (isDone ? palette.accentSoft : palette.surface),
              borderRadius: BorderRadius.circular(AppRadii.sm),
              border: Border.all(
                color: isActive
                    ? palette.primary
                    : (isDone ? palette.accent : palette.border),
              ),
            ),
            child: Column(
              children: [
                Text(
                  step.$2,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight:
                            isActive ? FontWeight.w700 : FontWeight.w500,
                        color: isActive
                            ? palette.primary
                            : (isDone ? palette.accent : palette.textSecondary),
                      ),
                ),
                Text(
                  '${step.$3}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
