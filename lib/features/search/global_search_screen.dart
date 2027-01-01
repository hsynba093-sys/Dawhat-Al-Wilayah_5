import 'package:flutter/material.dart';

import '../../core/text/arabic_normalizer.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../models/section_item.dart';
import '../quran/quran_surah_detail_screen.dart';
import '../reader/reader_detail_screen.dart';
import 'global_search_service.dart';

/// شاشة البحث الشامل والمفضلة الموحدة عبر جميع أقسام التطبيق.
class GlobalSearchScreen extends StatefulWidget {
  const GlobalSearchScreen({
    super.key,
    this.initialFavoritesOnly = false,
    this.service,
  });

  final bool initialFavoritesOnly;
  final GlobalSearchService? service;

  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  late final GlobalSearchService _service;
  final TextEditingController _searchController = TextEditingController();
  List<GlobalSearchResult> _allItems = const <GlobalSearchResult>[];
  List<GlobalSearchResult> _filtered = const <GlobalSearchResult>[];
  String _query = '';
  late bool _favoritesOnly;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? const GlobalSearchService();
    _favoritesOnly = widget.initialFavoritesOnly;
    _load();
  }

  void _recomputeFiltered() {
    _filtered = GlobalSearchService.filterResults(
      _allItems,
      query: _query,
      favoritesOnly: _favoritesOnly,
    );
  }

  void _onQueryChanged(String value) {
    setState(() {
      _query = value;
      _recomputeFiltered();
    });
  }

  void _setFavoritesOnly(bool value) {
    if (_favoritesOnly == value) {
      return;
    }
    setState(() {
      _favoritesOnly = value;
      _recomputeFiltered();
    });
  }

  Future<void> _load() async {
    final items = await _service.loadAllItems();
    if (!mounted) {
      return;
    }
    setState(() {
      _allItems = items;
      _isLoading = false;
      _recomputeFiltered();
    });
  }

  String _kindLabel(AppStrings l10n, GlobalSearchResult item) {
    if (item.kind == SearchResultKind.banner) {
      return l10n.bannerLabel;
    }
    if (item.kind == SearchResultKind.hijriEvent) {
      return l10n.hijriEventsTitle;
    }
    switch (item.sectionId) {
      case AppSectionId.quran:
        return l10n.sectionQuran;
      case AppSectionId.duas:
        return l10n.sectionDuas;
      case AppSectionId.ziyarat:
        return l10n.sectionZiyarat;
      case AppSectionId.adhkar:
        return l10n.sectionAdhkar;
      case AppSectionId.taqeebat:
        return l10n.sectionTaqeebat;
      case AppSectionId.narrations:
        return l10n.sectionNarrations;
      case AppSectionId.deeds:
        return l10n.sectionDeeds;
      case AppSectionId.rakaat:
        return l10n.sectionRakaat;
      case AppSectionId.guide:
        return l10n.sectionGuide;
      default:
        return '';
    }
  }

  Future<void> _openItem(GlobalSearchResult item) async {
    final surah = item.quranSurah;
    if (surah != null) {
      final normalized = ArabicNormalizer.normalize(_query);
      final nameOrNumMatch = surah.number.toString() == normalized ||
          surah.normalizedName.contains(normalized);
      final passQuery =
          normalized.isNotEmpty && !nameOrNumMatch ? _query.trim() : '';
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => QuranSurahDetailScreen(
            surah: surah,
            noticeLines: item.quranNoticeLines,
            initialFavorite: item.isFavorite,
            initialAyahQuery: passQuery,
            service: _service.quranService,
          ),
        ),
      );
      await _load();
      return;
    }

    final entry = item.entry;
    final sectionId = item.sectionId;
    if (entry == null || sectionId == null) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReaderDetailScreen(
          sectionId: sectionId,
          entry: entry,
          initialFavorite: item.isFavorite,
          service: _service.readerService,
        ),
      ),
    );
    await _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final filtered = _filtered;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.globalSearchTitle),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    AppSpacing.sm,
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: _onQueryChanged,
                    decoration: InputDecoration(
                      hintText: l10n.globalSearchHint,
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchController.clear();
                                _onQueryChanged('');
                              },
                              icon: const Icon(Icons.close_rounded),
                            )
                          : null,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                  ),
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: Text(l10n.readerFilterAll),
                        selected: !_favoritesOnly,
                        onSelected: (_) => _setFavoritesOnly(false),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      ChoiceChip(
                        label: Text(l10n.unifiedFavoritesTab),
                        selected: _favoritesOnly,
                        onSelected: (_) => _setFavoritesOnly(true),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : filtered.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.xl),
                                child: Text(
                                  _favoritesOnly
                                      ? l10n.readerEmptyFavorites
                                      : l10n.readerEmptySearch,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(AppSpacing.lg),
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: AppSpacing.sm),
                              itemBuilder: (context, i) {
                                final item = filtered[i];
                                final sectionLabel = _kindLabel(l10n, item);
                                final quranSurah = item.quranSurah;
                                final subText = quranSurah != null
                                    ? '${quranSurah.ayahCount} ${l10n.quranAyahCountLabel}'
                                    : item.subtitle.trim();
                                final sub = [
                                  if (sectionLabel.isNotEmpty) sectionLabel,
                                  if (subText.isNotEmpty) subText,
                                ].join(' • ');
                                final canOpen = quranSurah != null ||
                                    (item.entry != null &&
                                        item.sectionId != null);

                                return Material(
                                  color: palette.surface,
                                  borderRadius:
                                      BorderRadius.circular(AppRadii.md),
                                  child: InkWell(
                                    borderRadius:
                                        BorderRadius.circular(AppRadii.md),
                                    onTap:
                                        canOpen ? () => _openItem(item) : null,
                                    child: Container(
                                      padding:
                                          const EdgeInsets.all(AppSpacing.md),
                                      decoration: BoxDecoration(
                                        borderRadius:
                                            BorderRadius.circular(AppRadii.md),
                                        border:
                                            Border.all(color: palette.border),
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  item.title,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleMedium,
                                                ),
                                                if (sub.isNotEmpty) ...[
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    sub,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .bodyMedium,
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          if (item.isFavorite)
                                            Icon(
                                              Icons.bookmark_rounded,
                                              color: palette.accent,
                                              size: 20,
                                            ),
                                        ],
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
      ),
    );
  }
}
