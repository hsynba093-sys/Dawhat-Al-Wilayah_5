import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/feedback/app_confirmation.dart';
import '../../core/text/arabic_normalizer.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../models/reader_entry.dart';
import '../../models/section_item.dart';
import 'reader_service.dart';

/// قارئ النصوص الموحد والسلس للنصوص الطويلة جداً باستخدام `ListView.builder` على فقرات مجزّأة.
class ReaderDetailScreen extends StatefulWidget {
  const ReaderDetailScreen({
    super.key,
    required this.sectionId,
    required this.entry,
    required this.initialFavorite,
    this.initialScrollOffset = 0.0,
    this.service,
  });

  final AppSectionId sectionId;
  final ReaderEntry entry;
  final bool initialFavorite;
  final double initialScrollOffset;
  final ReaderService? service;

  @override
  State<ReaderDetailScreen> createState() => _ReaderDetailScreenState();
}

class _ReaderDetailScreenState extends State<ReaderDetailScreen> {
  static const double _fontStep = 0.15;

  late final ReaderService _service;
  late final List<String> _chunks;
  late final ScrollController _scrollController;
  Timer? _saveOffsetTimer;

  double _fontScale = ReaderService.defaultFontScale;
  bool _isFavorite = false;
  double _lastSavedOffset = 0.0;
  bool _hasSavedLastRead = false;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? const ReaderService();
    _isFavorite = widget.initialFavorite;
    _chunks = ArabicNormalizer.splitIntoChunks(widget.entry.text);
    _scrollController = ScrollController()..addListener(_onScroll);
    _loadFontAndRestorePosition();
  }

  Future<void> _loadFontAndRestorePosition() async {
    final savedScale = await _service.loadFontScale();
    if (!mounted) {
      return;
    }
    setState(() => _fontScale = savedScale);

    // حفظ هذا العنصر كآخر عنصر مفتوح فوراً حتى لو لم يمرّر المستخدم بعد.
    _lastSavedOffset = widget.initialScrollOffset;
    _hasSavedLastRead = true;
    await _service.saveLastRead(
      widget.sectionId,
      widget.entry.id,
      widget.initialScrollOffset,
    );

    if (widget.initialScrollOffset > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) {
          return;
        }
        final maxExtent = _scrollController.position.maxScrollExtent;
        final target = widget.initialScrollOffset.clamp(0.0, maxExtent);
        _scrollController.jumpTo(target);
      });
    }
  }

  void _saveOffsetIfNeeded(double offset, {double minDelta = 1.0}) {
    if (_hasSavedLastRead && (offset - _lastSavedOffset).abs() < minDelta) {
      return;
    }
    _lastSavedOffset = offset;
    _hasSavedLastRead = true;
    _service.saveLastRead(widget.sectionId, widget.entry.id, offset);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) {
      return;
    }
    _saveOffsetTimer?.cancel();
    _saveOffsetTimer = Timer(const Duration(milliseconds: 600), () {
      if (!_scrollController.hasClients) {
        return;
      }
      _saveOffsetIfNeeded(_scrollController.offset, minDelta: 12.0);
    });
  }

  Future<void> _changeFontScale(double delta) async {
    final next = (_fontScale + delta).clamp(
      ReaderService.minFontScale,
      ReaderService.maxFontScale,
    );
    if ((next - _fontScale).abs() < 0.001) {
      return;
    }
    setState(() => _fontScale = next);
    await _service.saveFontScale(next);
  }

  Future<void> _copyEntry() async {
    await Clipboard.setData(ClipboardData(text: widget.entry.toCopyText()));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: AppDurations.snackBar,
          content: Text(context.l10n.readerCopied),
        ),
      );
  }

  Future<void> _toggleFavorite() async {
    final l10n = context.l10n;
    final wasFavorite = _isFavorite;
    final nextValue = !wasFavorite;

    setState(() => _isFavorite = nextValue);
    final favs = await _service.loadFavorites(widget.sectionId);
    if (nextValue) {
      favs.add(widget.entry.id);
    } else {
      favs.remove(widget.entry.id);
    }
    await _service.saveFavorites(widget.sectionId, favs);

    if (!mounted) {
      return;
    }

    if (wasFavorite) {
      AppConfirmation.showUndoBanner(
        context,
        message: l10n.readerFavoriteRemoved,
        undoLabel: l10n.undoAction,
        onUndo: () async {
          if (mounted) {
            setState(() => _isFavorite = true);
          }
          final restored = await _service.loadFavorites(widget.sectionId);
          restored.add(widget.entry.id);
          await _service.saveFavorites(widget.sectionId, restored);
        },
      );
    } else {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: AppDurations.snackBar,
            content: Text(l10n.readerFavoriteAdded),
          ),
        );
    }
  }

  @override
  void dispose() {
    _saveOffsetTimer?.cancel();
    if (_scrollController.hasClients) {
      _saveOffsetIfNeeded(_scrollController.offset);
    }
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final baseBodySize =
        Theme.of(context).textTheme.bodyLarge?.fontSize ?? 16.0;
    final textStyle = Theme.of(context).textTheme.bodyLarge?.copyWith(
          fontSize: baseBodySize * _fontScale,
          height: 1.9,
          color: palette.textPrimary,
        );
    final hasSource = widget.entry.source.trim().isNotEmpty;
    final reviewLabel = _reviewStatusLabel(l10n, widget.entry.reviewStatus);
    final hasMeta = hasSource || reviewLabel.isNotEmpty;
    final totalItems = _chunks.length + (hasMeta ? 1 : 0);

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && _scrollController.hasClients) {
          _saveOffsetIfNeeded(_scrollController.offset);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.entry.title,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              tooltip: l10n.readerCopy,
              onPressed: _copyEntry,
              icon: const Icon(Icons.copy_rounded),
            ),
            IconButton(
              tooltip: l10n.readerFavorite,
              onPressed: _toggleFavorite,
              icon: Icon(
                _isFavorite
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                color: _isFavorite ? palette.accent : palette.textPrimary,
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              // شريط تحكم بسيط لتكبير وتصغير خط القارئ
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: palette.surface,
                  border: Border(
                    bottom: BorderSide(color: palette.border),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.text_fields_rounded,
                      size: 18,
                      color: palette.primary,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        '${l10n.readerFontSize}: ${(_fontScale * 100).round()}%',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.readerZoomOut,
                      onPressed: _fontScale > ReaderService.minFontScale + 0.01
                          ? () => _changeFontScale(-_fontStep)
                          : null,
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                    ),
                    IconButton(
                      tooltip: l10n.readerZoomIn,
                      onPressed: _fontScale < ReaderService.maxFontScale - 0.01
                          ? () => _changeFontScale(_fontStep)
                          : null,
                      icon: const Icon(Icons.add_circle_outline_rounded),
                    ),
                  ],
                ),
              ),
              // عرض النص الطويل بفقرات مجزأة وكسولة لضمان السلاسة بدون تقطيع
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.xl,
                      ),
                      itemCount: totalItems,
                      itemBuilder: (context, index) {
                        if (hasMeta && index == _chunks.length) {
                          return Container(
                            margin: const EdgeInsets.only(top: AppSpacing.lg),
                            padding: const EdgeInsets.all(AppSpacing.md),
                            decoration: BoxDecoration(
                              color: palette.surfaceMuted,
                              borderRadius: BorderRadius.circular(AppRadii.sm),
                              border: Border.all(color: palette.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (hasSource)
                                  Text(
                                    '${l10n.readerSourceLabel}: ${widget.entry.source}',
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                if (hasSource && reviewLabel.isNotEmpty)
                                  const SizedBox(height: AppSpacing.xs),
                                if (reviewLabel.isNotEmpty)
                                  Text(
                                    '${l10n.readerReviewStatusLabel}: $reviewLabel',
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                              ],
                            ),
                          );
                        }

                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.md),
                          child: SelectableText(
                            _chunks[index],
                            style: textStyle,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _reviewStatusLabel(AppStrings l10n, String status) {
    switch (status) {
      case 'draft':
        return l10n.reviewStatusDraft;
      case 'pending':
        return l10n.reviewStatusPending;
      case 'verified':
        return l10n.reviewStatusVerified;
      default:
        return '';
    }
  }
}
