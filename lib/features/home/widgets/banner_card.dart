import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/feedback/app_confirmation.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/banner_item.dart';
import '../banner_service.dart';

/// بنر البطاقة التجريبية:
/// - يقرأ من ملف JSON محلي (النص، القائل، المصدر).
/// - يتغير تلقائياً كل 10 ثوانٍ.
/// - يتوقف أو يتابع عند اللمس.
/// - يدعم النسخ والحفظ المحلي.
class BannerCard extends StatefulWidget {
  const BannerCard({
    super.key,
    this.service,
  });

  final BannerService? service;

  @override
  State<BannerCard> createState() => _BannerCardState();
}

class _BannerCardState extends State<BannerCard> with WidgetsBindingObserver {
  static const Duration _rotationInterval = Duration(seconds: 10);

  late final BannerService _service;
  List<BannerItem> _items = const <BannerItem>[BannerItem.fallback];
  Set<String> _savedIds = <String>{};
  int _currentIndex = 0;
  bool _isPaused = false;
  Timer? _rotationTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service = widget.service ?? const BannerService();
    _loadData();
    _startTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _stopTimer();
    } else if (state == AppLifecycleState.resumed && mounted && !_isPaused) {
      _startTimer();
    }
  }

  void _stopTimer() {
    _rotationTimer?.cancel();
    _rotationTimer = null;
  }

  Future<void> _loadData() async {
    final loadedItems = await _service.loadItems();
    final loadedSaved = await _service.loadSavedIds();
    if (!mounted) {
      return;
    }
    setState(() {
      _items = loadedItems;
      _savedIds = loadedSaved;
      if (_currentIndex >= _items.length) {
        _currentIndex = 0;
      }
    });
  }

  void _startTimer() {
    _rotationTimer?.cancel();
    _rotationTimer = Timer.periodic(_rotationInterval, (_) {
      if (!mounted || _isPaused || _items.length <= 1) {
        return;
      }
      setState(() {
        _currentIndex = (_currentIndex + 1) % _items.length;
      });
    });
  }

  void _togglePause() {
    setState(() {
      _isPaused = !_isPaused;
    });
  }

  Future<void> _copyItem(BannerItem item) async {
    await Clipboard.setData(ClipboardData(text: item.toCopyText()));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: AppDurations.snackBar,
          content: Text(context.l10n.bannerCopied),
        ),
      );
  }

  Future<void> _toggleSave(BannerItem item) async {
    final l10n = context.l10n;
    final wasSaved = _savedIds.contains(item.id);
    final updated = Set<String>.from(_savedIds);

    if (wasSaved) {
      updated.remove(item.id);
    } else {
      updated.add(item.id);
    }

    setState(() => _savedIds = updated);
    await _service.saveSavedIds(updated);

    if (!mounted) {
      return;
    }

    if (wasSaved) {
      AppConfirmation.showUndoBanner(
        context,
        message: l10n.bannerRemoved,
        undoLabel: l10n.undoAction,
        onUndo: () {
          final restored = Set<String>.from(_savedIds)..add(item.id);
          if (mounted) {
            setState(() => _savedIds = restored);
          }
          _service.saveSavedIds(restored);
        },
      );
    } else {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: AppDurations.snackBar,
            content: Text(l10n.bannerSaved),
          ),
        );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopTimer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final item = _items[_currentIndex];
    final isSaved = _savedIds.contains(item.id);

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadii.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        onTap: _togglePause,
        child: Ink(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: <Color>[palette.bannerStart, palette.bannerEnd],
            ),
            borderRadius: BorderRadius.circular(AppRadii.lg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.bannerLabel,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: palette.onBanner,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                  Icon(
                    _isPaused
                        ? Icons.pause_circle_outline_rounded
                        : Icons.play_circle_outline_rounded,
                    color: palette.onBanner,
                    size: 20,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    _isPaused ? l10n.bannerPaused : l10n.bannerPlaying,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: palette.onBanner,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                item.text,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: palette.onBanner,
                    ),
              ),
              if (item.author.isNotEmpty || item.source.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  [
                    if (item.author.isNotEmpty) item.author,
                    if (item.source.isNotEmpty) item.source,
                  ].join(' • '),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: palette.onBanner,
                      ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  if (_items.length > 7)
                    Expanded(
                      child: Text(
                        '${_currentIndex + 1} / ${_items.length}',
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.start,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: palette.onBanner,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    )
                  else if (_items.length > 1)
                    Expanded(
                      child: Row(
                        children: List<Widget>.generate(_items.length, (i) {
                          final active = i == _currentIndex;
                          return Container(
                            width: active ? 18 : 7,
                            height: 7,
                            margin: const EdgeInsetsDirectional.only(end: 5),
                            decoration: BoxDecoration(
                              color: active
                                  ? palette.accentSoft
                                  : const Color(0x66FFFFFF),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          );
                        }),
                      ),
                    )
                  else
                    const Spacer(),
                  IconButton(
                    tooltip: l10n.bannerCopy,
                    onPressed: () => _copyItem(item),
                    icon: Icon(
                      Icons.copy_rounded,
                      color: palette.onBanner,
                      size: 20,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.bannerSave,
                    onPressed: () => _toggleSave(item),
                    icon: Icon(
                      isSaved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      color: isSaved ? palette.accent : palette.onBanner,
                      size: 22,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
