import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/text/arabic_normalizer.dart';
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
                    selectedEntry: c.activeReciterEntry,
                    entries: <ReciterPickerEntry>[
                      for (final entry in c.reciterCatalog)
                        ReciterPickerEntry.fromCatalogEntry(entry),
                    ],
                    filter: c.reciterFilter,
                    enabled: c.isSourceEnabled,
                    primaryColor: primaryColor,
                    surfaceColor: surfaceColor,
                    mutedBg: mutedBg,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    onFilterChanged: (filter) =>
                        unawaited(c.selectReciterFilter(filter)),
                    onEntrySelected: (entry) =>
                        unawaited(c.selectReciterEntry(entry)),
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

/// عنصر عرض داخل قائمة اختيار القارئ (يُبنى من قائمة القرّاء المدمجين والبعيدين).
class ReciterPickerEntry {
  const ReciterPickerEntry({
    required this.id,
    required this.shortName,
    required this.sourceName,
    required this.hasTimings,
    this.reciter,
    this.catalogEntry,
  });

  factory ReciterPickerEntry.fromReciter(RecitationReciter reciter) {
    return ReciterPickerEntry(
      id: reciter.id,
      shortName: reciter.shortName,
      sourceName: reciter.sourceName,
      hasTimings: reciter.hasTimings,
      reciter: reciter,
      catalogEntry: ReciterCatalogEntry.fromBuiltIn(reciter),
    );
  }

  factory ReciterPickerEntry.fromCatalogEntry(ReciterCatalogEntry entry) {
    return ReciterPickerEntry(
      id: entry.id,
      shortName: entry.shortName,
      sourceName: entry.sourceName,
      hasTimings: entry.hasTimings,
      reciter: entry.builtIn,
      catalogEntry: entry,
    );
  }

  final String id;
  final String shortName;
  final String sourceName;
  final bool hasTimings;
  final RecitationReciter? reciter;
  final ReciterCatalogEntry? catalogEntry;
}

/// قائمة اختيار القارئ مع تصفية (الكل / مع تتبع / بدون تتبع) وبحث عربي مطبَّع
/// وفهرسة مسبقة لضمان السلاسة مع 40 قارئاً أو أكثر.
class ReciterPickerSheet extends StatefulWidget {
  const ReciterPickerSheet({
    super.key,
    required this.label,
    required this.entries,
    required this.selectedId,
    required this.initialFilter,
    required this.primaryColor,
    required this.surfaceColor,
    required this.mutedBg,
    required this.borderColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.onFilterChanged,
    required this.onEntrySelected,
  });

  final String label;
  final List<ReciterPickerEntry> entries;
  final String selectedId;
  final ReciterTimingFilter initialFilter;
  final Color primaryColor;
  final Color surfaceColor;
  final Color mutedBg;
  final Color borderColor;
  final Color textPrimary;
  final Color textSecondary;
  final ValueChanged<ReciterTimingFilter> onFilterChanged;
  final ValueChanged<ReciterPickerEntry> onEntrySelected;

  @override
  State<ReciterPickerSheet> createState() => _ReciterPickerSheetState();
}

class _ReciterPickerSheetState extends State<ReciterPickerSheet> {
  static const int _maxSearchLength = 80;

  late final TextEditingController _searchController;
  late ReciterTimingFilter _filter;
  late List<({ReciterPickerEntry entry, String normName, String normSource})>
      _indexedEntries;
  late List<ReciterPickerEntry> _filteredEntries;
  String _normalizedQuery = '';
  bool _hasRawQuery = false;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _filter = widget.initialFilter;
    _rebuildIndex();
    _applyFilters();
  }

  @override
  void didUpdateWidget(covariant ReciterPickerSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entries != widget.entries) {
      _rebuildIndex();
      _applyFilters();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _rebuildIndex() {
    _indexedEntries = <({
      ReciterPickerEntry entry,
      String normName,
      String normSource,
    })>[
      for (final entry in widget.entries)
        (
          entry: entry,
          normName: ArabicNormalizer.normalize(entry.shortName),
          normSource: ArabicNormalizer.normalize(entry.sourceName),
        ),
    ];
  }

  void _applyFilters() {
    final q = _normalizedQuery;
    _filteredEntries = <ReciterPickerEntry>[
      for (final item in _indexedEntries)
        if (_filter.matchesHasTimings(item.entry.hasTimings) &&
            (q.isEmpty ||
                item.normName.contains(q) ||
                item.normSource.contains(q)))
          item.entry,
    ];
  }

  void _onSearchChanged(String raw) {
    final nextHasRaw = raw.isNotEmpty;
    final nextQuery = ArabicNormalizer.normalize(raw);
    if (nextQuery == _normalizedQuery && nextHasRaw == _hasRawQuery) {
      return;
    }
    setState(() {
      _hasRawQuery = nextHasRaw;
      _normalizedQuery = nextQuery;
      _applyFilters();
    });
  }

  void _onFilterSelected(ReciterTimingFilter next) {
    if (next == _filter) {
      return;
    }
    setState(() {
      _filter = next;
      _applyFilters();
    });
    widget.onFilterChanged(next);
  }

  void _resetFilters() {
    final hadQuery = _hasRawQuery ||
        _searchController.text.isNotEmpty ||
        _normalizedQuery.isNotEmpty;
    final filterChanged = _filter != ReciterTimingFilter.all;
    if (hadQuery) {
      _searchController.clear();
    }
    setState(() {
      _hasRawQuery = false;
      _normalizedQuery = '';
      _filter = ReciterTimingFilter.all;
      _applyFilters();
    });
    if (filterChanged) {
      widget.onFilterChanged(ReciterTimingFilter.all);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final maxHeight = media.size.height * 0.85;

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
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
                    color: widget.borderColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.label,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: widget.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip:
                        MaterialLocalizations.of(context).closeButtonTooltip,
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(
                      Icons.close_rounded,
                      color: widget.textSecondary,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                key: const ValueKey<String>('reciter_search_field'),
                controller: _searchController,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                maxLength: _maxSearchLength,
                buildCounter: (
                  _, {
                  required currentLength,
                  required isFocused,
                  required maxLength,
                }) =>
                    null,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: widget.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: 'ابحث باسم القارئ...',
                  hintStyle: theme.textTheme.bodyMedium?.copyWith(
                    color: widget.textSecondary,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: widget.textSecondary,
                    size: 20,
                  ),
                  suffixIcon: !_hasRawQuery
                      ? null
                      : IconButton(
                          key: const ValueKey<String>('reciter_search_clear'),
                          tooltip: 'مسح البحث',
                          onPressed: () {
                            _searchController.clear();
                            _onSearchChanged('');
                          },
                          icon: Icon(
                            Icons.clear_rounded,
                            color: widget.textSecondary,
                            size: 20,
                          ),
                        ),
                  filled: true,
                  fillColor: widget.mutedBg,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: widget.borderColor),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: widget.borderColor),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: widget.primaryColor,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < ReciterTimingFilter.values.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      ChoiceChip(
                        key: ValueKey<String>(
                          'reciter_filter_${ReciterTimingFilter.values[i].id}',
                        ),
                        label: Text(ReciterTimingFilter.values[i].label),
                        selected: _filter == ReciterTimingFilter.values[i],
                        onSelected: (_) =>
                            _onFilterSelected(ReciterTimingFilter.values[i]),
                        selectedColor: widget.primaryColor.withAlpha(32),
                        backgroundColor: widget.mutedBg,
                        side: BorderSide(
                          color: _filter == ReciterTimingFilter.values[i]
                              ? widget.primaryColor
                              : widget.borderColor,
                        ),
                        labelStyle: theme.textTheme.labelMedium?.copyWith(
                          color: _filter == ReciterTimingFilter.values[i]
                              ? widget.primaryColor
                              : widget.textPrimary,
                          fontWeight: _filter == ReciterTimingFilter.values[i]
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (_filteredEntries.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.search_off_rounded,
                        size: 32,
                        color: widget.textSecondary,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'لا يوجد قرّاء مطابقون',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: widget.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        key: const ValueKey<String>('reciter_reset_filters'),
                        onPressed: _resetFilters,
                        child: Text(
                          'إعادة الضبط',
                          style: TextStyle(color: widget.primaryColor),
                        ),
                      ),
                    ],
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: _filteredEntries.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (itemContext, index) {
                      final entry = _filteredEntries[index];
                      final isSelected = entry.id == widget.selectedId;
                      final semanticsLabel = entry.hasTimings
                          ? '${entry.shortName} - ${entry.sourceName}'
                          : '${entry.shortName} - ${entry.sourceName} - بدون تتبع';
                      return Semantics(
                        label: semanticsLabel,
                        button: true,
                        selected: isSelected,
                        child: Material(
                          key: ValueKey<String>('reciter_option_${entry.id}'),
                          color: isSelected
                              ? widget.primaryColor.withAlpha(24)
                              : widget.mutedBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: isSelected
                                  ? widget.primaryColor
                                  : widget.borderColor,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => widget.onEntrySelected(entry),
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
                                              entry.shortName,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                color: isSelected
                                                    ? widget.primaryColor
                                                    : widget.textPrimary,
                                                fontWeight: isSelected
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Wrap(
                                              spacing: 8,
                                              runSpacing: 2,
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              children: [
                                                Text(
                                                  entry.sourceName,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme.bodySmall
                                                      ?.copyWith(
                                                    color: widget.textSecondary,
                                                  ),
                                                ),
                                                if (!entry.hasTimings)
                                                  Text(
                                                    'بدون تتبع',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: theme
                                                        .textTheme.labelSmall
                                                        ?.copyWith(
                                                      color:
                                                          widget.textSecondary,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Icon(
                                      isSelected
                                          ? Icons.check_circle_rounded
                                          : Icons
                                              .radio_button_unchecked_rounded,
                                      size: 22,
                                      color: isSelected
                                          ? widget.primaryColor
                                          : widget.textSecondary,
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
      ),
    );
  }
}

class _ReciterPickerButton extends StatelessWidget {
  const _ReciterPickerButton({
    required this.label,
    required this.selectedEntry,
    required this.entries,
    required this.filter,
    required this.enabled,
    required this.primaryColor,
    required this.surfaceColor,
    required this.mutedBg,
    required this.borderColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.onFilterChanged,
    required this.onEntrySelected,
  });

  final String label;
  final ReciterCatalogEntry selectedEntry;
  final List<ReciterPickerEntry> entries;
  final ReciterTimingFilter filter;
  final bool enabled;
  final Color primaryColor;
  final Color surfaceColor;
  final Color mutedBg;
  final Color borderColor;
  final Color textPrimary;
  final Color textSecondary;
  final ValueChanged<ReciterTimingFilter> onFilterChanged;
  final ValueChanged<ReciterCatalogEntry> onEntrySelected;

  Future<void> _openPicker(BuildContext context) async {
    final direction = Directionality.of(context);
    final chosen = await showModalBottomSheet<ReciterCatalogEntry>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: surfaceColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => Directionality(
        textDirection: direction,
        child: ReciterPickerSheet(
          label: label,
          entries: entries,
          selectedId: selectedEntry.id,
          initialFilter: filter,
          primaryColor: primaryColor,
          surfaceColor: surfaceColor,
          mutedBg: mutedBg,
          borderColor: borderColor,
          textPrimary: textPrimary,
          textSecondary: textSecondary,
          onFilterChanged: onFilterChanged,
          onEntrySelected: (entry) {
            final catalogEntry = entry.catalogEntry;
            if (catalogEntry != null) {
              Navigator.of(sheetContext).pop(catalogEntry);
            }
          },
        ),
      ),
    );
    if (chosen != null) {
      onEntrySelected(chosen);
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
    final headerText =
        selectedEntry.hasTimings ? label : '$label • بدون تتبع';

    return Semantics(
      label: '$headerText: ${selectedEntry.shortName}',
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
                            headerText,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: effectiveSubColor,
                            ),
                          ),
                          Text(
                            selectedEntry.shortName,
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

