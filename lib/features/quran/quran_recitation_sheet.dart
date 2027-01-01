import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import 'quran_recitation_contracts.dart';
import 'quran_recitation_controller.dart';
import 'quran_service.dart';

/// لوحة سفلية بسيطة ومتجاوبة لمشغّل التلاوة عبر الإنترنت (سورة كاملة).
class RecitationPlayerSheet extends StatefulWidget {
  const RecitationPlayerSheet({
    super.key,
    required this.controller,
    this.palette,
  });

  final QuranRecitationController controller;
  final AppPalette? palette;

  @override
  State<RecitationPlayerSheet> createState() => _RecitationPlayerSheetState();
}

class _RecitationPlayerSheetState extends State<RecitationPlayerSheet> {
  double? _dragValueMs;

  String _formatDuration(Duration d) {
    final totalSeconds = d.inSeconds < 0 ? 0 : d.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      final hh = hours.toString().padLeft(2, '0');
      return '$hh:$mm:$ss';
    }
    return '$mm:$ss';
  }

  String _errorMessage(AppStrings l10n, RecitationErrorKind kind) {
    switch (kind) {
      case RecitationErrorKind.networkUnavailable:
        return l10n.quranRecitationErrorNetwork;
      case RecitationErrorKind.sourceUnavailable:
        return l10n.quranRecitationErrorNoSource;
      case RecitationErrorKind.invalidAudioUrl:
        return l10n.quranRecitationErrorInvalidUrl;
      case RecitationErrorKind.unknown:
      case RecitationErrorKind.none:
        return l10n.quranRecitationErrorUnknown;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final surfaceColor = widget.palette?.surface ?? colorScheme.surface;
    final primaryColor = widget.palette?.primary ?? colorScheme.primary;
    final textPrimary = widget.palette?.textPrimary ?? colorScheme.onSurface;
    final textSecondary =
        widget.palette?.textSecondary ?? colorScheme.onSurfaceVariant;
    final borderColor = widget.palette?.border ?? colorScheme.outlineVariant;
    final mutedBg =
        widget.palette?.surfaceMuted ?? colorScheme.surfaceContainerHighest;

    return SafeArea(
      top: false,
      child: Material(
        color: surfaceColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final c = widget.controller;
            final state = c.playback;
            final isPlaying = state.status == RecitationPlaybackStatus.playing;
            final isLoading = state.status == RecitationPlaybackStatus.loading;
            final isError = state.status == RecitationPlaybackStatus.error;
            final durationMs = state.duration.inMilliseconds;
            final maxMs = durationMs > 0 ? durationMs.toDouble() : 1.0;
            final currentMs = (_dragValueMs ??
                    state.position.inMilliseconds.toDouble())
                .clamp(0.0, maxMs);
            final displayPosition = _dragValueMs != null
                ? Duration(milliseconds: _dragValueMs!.round())
                : state.position;
            final canSeek = durationMs > 0 && c.isSourceEnabled && !isError;

            final rawSurahName = c.surahName.trim();
            final normalizedSurahName = QuranService.normalizeDisplaySurahName(
              c.surahNumber,
              rawSurahName.isNotEmpty ? rawSurahName : '${c.surahNumber}',
            );
            final surahHeading = 'سورة $normalizedSurahName';

            final attributionText = c.isSourceEnabled
                ? c.sourceAttribution
                : l10n.quranRecitationDisabledMessage;

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: borderColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.quranRecitationTitle,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: MaterialLocalizations.of(context)
                            .closeButtonTooltip,
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: Icon(Icons.close_rounded, color: textSecondary),
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    surahHeading,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: primaryColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    attributionText,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _ReciterPickerButton(
                    label: l10n.quranRecitationReciterLabel,
                    selected: c.reciter,
                    enabled: c.isSourceEnabled,
                    primaryColor: primaryColor,
                    surfaceColor: surfaceColor,
                    mutedBg: mutedBg,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    onSelected: (reciter) => unawaited(c.selectReciter(reciter)),
                  ),
                  if (isLoading) ...[
                    const SizedBox(height: 10),
                    Text(
                      l10n.quranRecitationLoading,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: primaryColor,
                      ),
                    ),
                  ],
                  if (isError) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: colorScheme.error.withAlpha(89),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _errorMessage(l10n, state.errorKind),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onErrorContainer,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Center(
                            child: FilledButton.icon(
                              onPressed: c.isSourceEnabled
                                  ? () => unawaited(c.retry())
                                  : null,
                              icon: const Icon(Icons.refresh_rounded),
                              label: Text(l10n.quranRecitationRetry),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(140, 48),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: primaryColor,
                            inactiveTrackColor: mutedBg,
                            thumbColor: primaryColor,
                            overlayColor:
                                primaryColor.withAlpha(41),
                          ),
                          child: Slider(
                            value: currentMs,
                            min: 0.0,
                            max: maxMs,
                            onChanged: canSeek
                                ? (value) {
                                    setState(() {
                                      _dragValueMs = value;
                                    });
                                  }
                                : null,
                            onChangeEnd: canSeek
                                ? (value) {
                                    setState(() {
                                      _dragValueMs = null;
                                    });
                                    unawaited(
                                      c.seek(
                                        Duration(milliseconds: value.round()),
                                      ),
                                    );
                                  }
                                : null,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _formatDuration(displayPosition),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: textSecondary,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              Text(
                                _formatDuration(state.duration),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: textSecondary,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _SurahNavButton(
                        tooltip: l10n.quranRecitationPrevSurah,
                        label: l10n.quranRecitationPrevSurah,
                        icon: Icons.skip_next_rounded,
                        enabled: c.canGoPrevious,
                        textColor: textSecondary,
                        iconColor: primaryColor,
                        onPressed: c.canGoPrevious
                            ? () => unawaited(c.previousSurah())
                            : null,
                      ),
                      SizedBox(
                        width: 64,
                        height: 64,
                        child: FilledButton(
                          onPressed: c.isSourceEnabled
                              ? () => unawaited(c.togglePlayPause())
                              : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: primaryColor,
                            foregroundColor: colorScheme.onPrimary,
                            shape: const CircleBorder(),
                            padding: EdgeInsets.zero,
                          ),
                          child: Semantics(
                            label: isPlaying
                                ? l10n.quranRecitationPause
                                : l10n.quranRecitationPlay,
                            child: isLoading
                                ? SizedBox(
                                    width: 26,
                                    height: 26,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: colorScheme.onPrimary,
                                    ),
                                  )
                                : Icon(
                                    isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    size: 36,
                                  ),
                          ),
                        ),
                      ),
                      _SurahNavButton(
                        tooltip: l10n.quranRecitationNextSurah,
                        label: l10n.quranRecitationNextSurah,
                        icon: Icons.skip_previous_rounded,
                        enabled: c.canGoNext,
                        textColor: textSecondary,
                        iconColor: primaryColor,
                        onPressed: c.canGoNext
                            ? () => unawaited(c.nextSurah())
                            : null,
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SurahNavButton extends StatelessWidget {
  const _SurahNavButton({
    required this.tooltip,
    required this.label,
    required this.icon,
    required this.enabled,
    required this.textColor,
    required this.iconColor,
    required this.onPressed,
  });

  final String tooltip;
  final String label;
  final IconData icon;
  final bool enabled;
  final Color textColor;
  final Color iconColor;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = enabled ? iconColor : textColor.withAlpha(102);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56, minWidth: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Tooltip(
              message: tooltip,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 30, color: effectiveColor),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: enabled
                              ? textColor
                              : textColor.withAlpha(102),
                        ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReciterPickerButton extends StatelessWidget {
  const _ReciterPickerButton({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.primaryColor,
    required this.surfaceColor,
    required this.mutedBg,
    required this.borderColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.onSelected,
  });

  final String label;
  final RecitationReciter selected;
  final bool enabled;
  final Color primaryColor;
  final Color surfaceColor;
  final Color mutedBg;
  final Color borderColor;
  final Color textPrimary;
  final Color textSecondary;
  final ValueChanged<RecitationReciter> onSelected;

  Future<void> _openPicker(BuildContext context) async {
    final direction = Directionality.of(context);
    final chosen = await showModalBottomSheet<RecitationReciter>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: surfaceColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return Directionality(
          textDirection: direction,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: borderColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: MaterialLocalizations.of(sheetContext)
                          .closeButtonTooltip,
                      onPressed: () => Navigator.of(sheetContext).maybePop(),
                      icon: Icon(Icons.close_rounded, color: textSecondary),
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: RecitationReciter.values.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (itemContext, index) {
                      final reciter = RecitationReciter.values[index];
                      final isSelected = reciter == selected;
                      return Semantics(
                        label: '${reciter.shortName} - ${reciter.sourceName}',
                        button: true,
                        selected: isSelected,
                        child: Material(
                          key: ValueKey<String>('reciter_option_${reciter.id}'),
                          color: isSelected
                              ? primaryColor.withAlpha(24)
                              : mutedBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: isSelected ? primaryColor : borderColor,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => Navigator.of(sheetContext).pop(reciter),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 56),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: ExcludeSemantics(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              reciter.shortName,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                color: isSelected
                                                    ? primaryColor
                                                    : textPrimary,
                                                fontWeight: isSelected
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              reciter.sourceName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                color: textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Icon(
                                      isSelected
                                          ? Icons.check_circle_rounded
                                          : Icons.radio_button_unchecked_rounded,
                                      size: 22,
                                      color: isSelected
                                          ? primaryColor
                                          : textSecondary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (chosen != null) {
      onSelected(chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveTitleColor =
        enabled ? textPrimary : textPrimary.withAlpha(115);
    final effectiveSubColor =
        enabled ? textSecondary : textSecondary.withAlpha(115);
    final effectiveIconColor =
        enabled ? primaryColor : textSecondary.withAlpha(115);

    return Semantics(
      label: '$label: ${selected.shortName}',
      button: true,
      enabled: enabled,
      child: Material(
        key: const ValueKey<String>('reciter_picker_button'),
        color: mutedBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? () => unawaited(_openPicker(context)) : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.record_voice_over_rounded,
                    size: 20,
                    color: effectiveIconColor,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExcludeSemantics(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: effectiveSubColor,
                            ),
                          ),
                          Text(
                            selected.shortName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: effectiveTitleColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: effectiveSubColor,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

