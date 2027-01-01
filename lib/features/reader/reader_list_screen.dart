import 'package:flutter/material.dart';

import '../../core/text/arabic_normalizer.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../models/reader_entry.dart';
import '../../models/section_item.dart';
import 'reader_detail_screen.dart';
import 'reader_service.dart';

/// شاشة قائمة موحدة لأقسام القرآن والأدعية والزيارات والأذكار مع بحث عربي ومفضلة ومتابعة القراءة.
class ReaderListScreen extends StatefulWidget {
  const ReaderListScreen({
    super.key,
    required this.section,
    this.service,
  });

  final SectionItem section;
  final ReaderService? service;

  @override
  State<ReaderListScreen> createState() => _ReaderListScreenState();
}

class _ReaderListScreenState extends State<ReaderListScreen> {
  late final ReaderService _service;
  final TextEditingController _searchController = TextEditingController();

  List<ReaderEntry> _entries = const <ReaderEntry>[];
  Set<String> _favorites = <String>{};
  LastReadPosition? _lastRead;
  String _normalizedQuery = '';
  bool _favoritesOnly = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? const ReaderService();
    _loadData();
  }

  Future<void> _loadData() async {
    final loadedEntries = await _service.loadEntries(widget.section.id);
    final loadedFavorites = await _service.loadFavorites(widget.section.id);
    final loadedLastRead = await _service.loadLastRead(widget.section.id);

    if (!mounted) {
      return;
    }
    setState(() {
      _entries = loadedEntries;
      _favorites = loadedFavorites;
      _lastRead = loadedLastRead;
      _isLoading = false;
    });
  }

  Future<void> _refreshState() async {
    final loadedFavorites = await _service.loadFavorites(widget.section.id);
    final loadedLastRead = await _service.loadLastRead(widget.section.id);
    if (!mounted) {
      return;
    }
    setState(() {
      _favorites = loadedFavorites;
      _lastRead = loadedLastRead;
    });
  }

  Future<void> _openEntry(
    ReaderEntry entry, {
    double initialScrollOffset = 0.0,
  }) async {
    // التنقل والقراءة بدون حوار تأكيد.
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReaderDetailScreen(
          sectionId: widget.section.id,
          entry: entry,
          initialFavorite: _favorites.contains(entry.id),
          initialScrollOffset: initialScrollOffset,
          service: _service,
        ),
      ),
    );
    await _refreshState();
  }

  void _onSearchChanged(String raw) {
    setState(() {
      _normalizedQuery = ArabicNormalizer.normalize(raw);
    });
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

    final filtered = _entries.where((entry) {
      if (_favoritesOnly && !_favorites.contains(entry.id)) {
        return false;
      }
      return entry.matchesNormalizedQuery(_normalizedQuery);
    }).toList();

    ReaderEntry? lastReadEntry;
    final savedLast = _lastRead;
    if (savedLast != null) {
      for (final entry in _entries) {
        if (entry.id == savedLast.entryId) {
          lastReadEntry = entry;
          break;
        }
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.section.title(l10n)),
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
                    onChanged: _onSearchChanged,
                    decoration: InputDecoration(
                      hintText: l10n.readerSearchHint,
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _normalizedQuery.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchController.clear();
                                _onSearchChanged('');
                              },
                              icon: const Icon(Icons.close_rounded),
                            )
                          : null,
                      filled: true,
                      fillColor: palette.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        borderSide: BorderSide(color: palette.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        borderSide: BorderSide(color: palette.border),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                  ),
                  child: Row(
                    children: [
                      _FilterPill(
                        label: l10n.readerFilterAll,
                        selected: !_favoritesOnly,
                        onTap: () => setState(() => _favoritesOnly = false),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _FilterPill(
                        label: l10n.readerFilterFavorites,
                        selected: _favoritesOnly,
                        onTap: () => setState(() => _favoritesOnly = true),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                if (lastReadEntry != null &&
                    !_favoritesOnly &&
                    _normalizedQuery.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.xs,
                      AppSpacing.lg,
                      AppSpacing.sm,
                    ),
                    child: Material(
                      color: palette.primarySoft,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppRadii.md),
                        onTap: () => _openEntry(
                          lastReadEntry!,
                          initialScrollOffset: savedLast!.scrollOffset,
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(AppRadii.md),
                            border: Border.all(color: palette.primary),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.history_rounded,
                                  color: palette.primary),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.readerContinueReading,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(color: palette.primary),
                                    ),
                                    Text(
                                      lastReadEntry.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.arrow_forward_ios_rounded,
                                size: 15,
                                color: palette.primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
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
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.lg,
                                AppSpacing.xs,
                                AppSpacing.lg,
                                AppSpacing.xl,
                              ),
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: AppSpacing.sm),
                              itemBuilder: (context, index) {
                                final entry = filtered[index];
                                final isFav = _favorites.contains(entry.id);
                                return Material(
                                  color: palette.surface,
                                  borderRadius:
                                      BorderRadius.circular(AppRadii.md),
                                  child: InkWell(
                                    borderRadius:
                                        BorderRadius.circular(AppRadii.md),
                                    onTap: () => _openEntry(
                                      entry,
                                      initialScrollOffset:
                                          savedLast?.entryId == entry.id
                                              ? savedLast!.scrollOffset
                                              : 0.0,
                                    ),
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
                                                  entry.title,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleMedium,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                if (entry.source
                                                    .trim()
                                                    .isNotEmpty) ...[
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    entry.source,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .bodyMedium,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          if (isFav) ...[
                                            const SizedBox(
                                                width: AppSpacing.sm),
                                            Icon(
                                              Icons.bookmark_rounded,
                                              color: palette.accent,
                                              size: 20,
                                            ),
                                          ],
                                          const SizedBox(width: AppSpacing.xs),
                                          Icon(
                                            Icons.arrow_forward_ios_rounded,
                                            size: 14,
                                            color: palette.textSecondary,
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

class _FilterPill extends StatelessWidget {
  const _FilterPill({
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
      color: selected ? palette.primary : palette.surface,
      borderRadius: BorderRadius.circular(AppRadii.sm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.sm),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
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
