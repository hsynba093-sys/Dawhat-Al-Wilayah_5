import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/text/arabic_normalizer.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../khatmah/khatmah_screen.dart';
import '../khatmah/khatmah_service.dart';
import '../reader/reader_service.dart';
import '../settings/settings_controller.dart';
import 'highlighted_quran_text.dart';
import 'quran_folder_dialog.dart';
import 'quran_metadata.dart';
import 'quran_models.dart';
import 'quran_reading_service.dart';
import 'quran_service.dart';
import 'quran_surah_detail_screen.dart';
import 'quran_wird_stats_screen.dart';

enum _QuickJumpMode {
  page,
  surahAyah,
  juz,
  hizb,
}

/// شاشة قسم القرآن الكريم:
/// - تبويبات: السور (114)، الأجزاء (30)، الأحزاب (60 من quran-data.xml)، المفضلة.
/// - انتقال مباشر لرقم الصفحة (1–604)، وربط التقدم بخدمة الختمة الموجودة.
/// - بحث بدون تشكيل يعمل رغم الرسم العثماني ويفتح الآية نفسها.
/// - تحميل الملف مرة واحدة وعرض كسول (`ListView.separated` / `ListView.builder`).
class QuranSurahListScreen extends StatefulWidget {
  const QuranSurahListScreen({
    super.key,
    this.service,
    this.settingsController,
    this.khatmahService,
    this.readingService,
  });

  final QuranService? service;
  final SettingsController? settingsController;
  final KhatmahService? khatmahService;
  final QuranReadingService? readingService;

  @override
  State<QuranSurahListScreen> createState() => _QuranSurahListScreenState();
}

class _QuranSurahListScreenState extends State<QuranSurahListScreen> {
  late final QuranService _service;
  late final KhatmahService _khatmahService;
  late final QuranReadingService _readingService;
  final TextEditingController _searchController = TextEditingController();

  QuranDocument _document = QuranDocument.empty;
  Set<String> _favoriteSurahs = <String>{};
  Set<String> _bookmarkedAyahs = <String>{};
  LastReadPosition? _lastRead;
  ({int surahNumber, int ayahNumber})? _lastReadAyah;
  Map<int, QuranSurahPosition> _surahPositions =
      const <int, QuranSurahPosition>{};
  Map<String, Set<String>> _favoriteFolders = <String, Set<String>>{};
  String? _selectedFolderFilter;
  KhatmahState _khatmahState = KhatmahState.defaults;

  String _rawQuery = '';
  String _normalizedQuery = '';
  List<QuranSurah> _matchedSurahsByName = const <QuranSurah>[];
  List<QuranAyahMatch> _matchedAyahs = const <QuranAyahMatch>[];
  List<QuranAyahMatch> _bookmarkedAyahItems = const <QuranAyahMatch>[];
  List<QuranSurah> _favoriteSurahItems = const <QuranSurah>[];
  Timer? _searchDebounceTimer;
  DateTime? _lastSearchRun;
  final Map<String, ({List<QuranSurah> surahs, List<QuranAyahMatch> ayahs})>
      _searchCache =
      <String, ({List<QuranSurah> surahs, List<QuranAyahMatch> ayahs})>{};
  static const Duration _searchDebounceDelay = Duration(milliseconds: 180);
  static const int _maxSearchCacheEntries = 8;
  bool _isLoading = true;
  QuranAyahMatch? _cachedDailyAyah;
  int? _cachedDailyAyahDayKey;
  QuranDocument? _cachedDailyAyahDoc;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? const QuranService();
    _khatmahService = widget.khatmahService ?? const KhatmahService();
    _readingService = widget.readingService ?? const QuranReadingService();
    _loadData();
  }

  Future<void> _loadData() async {
    final loaded = await Future.wait<Object?>(<Future<Object?>>[
      _service.loadDocument(),
      _service.loadFavorites(),
      _service.loadAyahBookmarks(),
      _service.loadLastRead(),
      _service.loadLastReadAyah(),
      _khatmahService.load(),
      _service.loadSurahPositions(),
      _service.loadFavoriteFolders(),
    ]);
    if (!mounted) {
      return;
    }
    setState(() {
      _document = loaded[0] as QuranDocument;
      _favoriteSurahs = loaded[1] as Set<String>;
      _bookmarkedAyahs = loaded[2] as Set<String>;
      _lastRead = loaded[3] as LastReadPosition?;
      _lastReadAyah = loaded[4] as ({int surahNumber, int ayahNumber})?;
      _khatmahState = loaded[5] as KhatmahState;
      _surahPositions = loaded[6] as Map<int, QuranSurahPosition>;
      _favoriteFolders = loaded[7] as Map<String, Set<String>>;
      _isLoading = false;
      _recomputeDerivedLists();
    });
  }

  Future<void> _refreshState() async {
    final loaded = await Future.wait<Object?>(<Future<Object?>>[
      _service.loadFavorites(),
      _service.loadAyahBookmarks(),
      _service.loadLastRead(),
      _service.loadLastReadAyah(),
      _khatmahService.load(),
      _service.loadSurahPositions(),
      _service.loadFavoriteFolders(),
    ]);
    if (!mounted) {
      return;
    }
    setState(() {
      _favoriteSurahs = loaded[0] as Set<String>;
      _bookmarkedAyahs = loaded[1] as Set<String>;
      _lastRead = loaded[2] as LastReadPosition?;
      _lastReadAyah = loaded[3] as ({int surahNumber, int ayahNumber})?;
      _khatmahState = loaded[4] as KhatmahState;
      _surahPositions = loaded[5] as Map<int, QuranSurahPosition>;
      _favoriteFolders = loaded[6] as Map<String, Set<String>>;
      if (_selectedFolderFilter != null &&
          _selectedFolderFilter!.isNotEmpty &&
          !_favoriteFolders.containsKey(_selectedFolderFilter)) {
        _selectedFolderFilter = null;
      }
      _recomputeDerivedLists();
    });
  }

  void _recomputeDerivedLists() {
    // السور المفضلة
    _favoriteSurahItems = _document.surahs
        .where((s) => _favoriteSurahs.contains(s.id))
        .toList(growable: false);

    // علامات الآيات المفضلة مرتبة بترتيب المصحف
    final parsedRefs = <({int surahNumber, int ayahNumber})>[];
    for (final raw in _bookmarkedAyahs) {
      final parsed = QuranAyahRef.parse(raw);
      if (parsed != null) {
        parsedRefs.add(parsed);
      }
    }
    parsedRefs.sort((a, b) {
      final sCmp = a.surahNumber.compareTo(b.surahNumber);
      return sCmp != 0 ? sCmp : a.ayahNumber.compareTo(b.ayahNumber);
    });
    final bookmarkItems = <QuranAyahMatch>[];
    for (final ref in parsedRefs) {
      final surah = _document.findByNumber(ref.surahNumber);
      final ayah = _document.findAyah(ref.surahNumber, ref.ayahNumber);
      if (surah != null && ayah != null) {
        bookmarkItems.add(QuranAyahMatch(surah: surah, ayah: ayah));
      }
    }
    _bookmarkedAyahItems = bookmarkItems;

    // نتائج البحث (بالاسم/الرقم أو بنص الآية رغم الرسم العثماني)
    if (_normalizedQuery.isEmpty) {
      _matchedSurahsByName = const <QuranSurah>[];
      _matchedAyahs = const <QuranAyahMatch>[];
      return;
    }
    final cached = _searchCache[_normalizedQuery];
    if (cached != null) {
      _matchedSurahsByName = cached.surahs;
      _matchedAyahs = cached.ayahs;
      return;
    }
    _matchedSurahsByName = _document.surahs
        .where(
          (s) =>
              s.number.toString() == _normalizedQuery ||
              s.normalizedName.contains(_normalizedQuery),
        )
        .toList(growable: false);
    _matchedAyahs = _document.searchAyahs(_rawQuery);
    if (_searchCache.length >= _maxSearchCacheEntries) {
      _searchCache.remove(_searchCache.keys.first);
    }
    _searchCache[_normalizedQuery] = (
      surahs: _matchedSurahsByName,
      ayahs: _matchedAyahs,
    );
  }

  void _applySearchQuery(String trimmedRaw, String normalized) {
    _lastSearchRun = DateTime.now();
    if (!mounted) {
      return;
    }
    setState(() {
      _rawQuery = trimmedRaw;
      _normalizedQuery = normalized;
      _recomputeDerivedLists();
    });
  }

  void _onSearchChanged(String raw) {
    _searchDebounceTimer?.cancel();
    final trimmed = raw.trim();
    final normalized = ArabicNormalizer.normalizeQuranSkeleton(trimmed);
    if (normalized.isEmpty) {
      _applySearchQuery('', '');
      return;
    }
    final lastRun = _lastSearchRun;
    final now = DateTime.now();
    final shouldRunImmediately = lastRun == null ||
        _normalizedQuery.isEmpty ||
        now.difference(lastRun) >= _searchDebounceDelay ||
        _searchCache.containsKey(normalized);
    if (shouldRunImmediately) {
      _applySearchQuery(trimmed, normalized);
      return;
    }
    _searchDebounceTimer = Timer(_searchDebounceDelay, () {
      _applySearchQuery(trimmed, normalized);
    });
  }

  Future<void> _openSurah(
    QuranSurah surah, {
    double initialScrollOffset = 0.0,
    int? initialAyahNumber,
    int? initialPageNumber,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuranSurahDetailScreen(
          surah: surah,
          noticeLines: _document.noticeLines,
          initialFavorite: _favoriteSurahs.contains(surah.id),
          initialScrollOffset: initialScrollOffset,
          initialAyahNumber: initialAyahNumber,
          initialPageNumber: initialPageNumber,
          allSurahs: _document.surahs,
          metadata: _document.metadata,
          service: _service,
          readingService: _readingService,
          settingsController: widget.settingsController,
        ),
      ),
    );
    await _refreshState();
  }

  Future<void> _openWirdStatsScreen() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuranWirdStatsScreen(
          readingService: _readingService,
        ),
      ),
    );
  }

  Future<void> _toggleKhatmahPart(int partNumber) async {
    final updated = Set<int>.from(_khatmahState.completedParts);
    if (!updated.remove(partNumber)) {
      updated.add(partNumber);
    }
    final next = KhatmahState(
      completedParts: updated,
      targetDays: _khatmahState.targetDays,
    );
    setState(() => _khatmahState = next);
    await _khatmahService.save(next);
  }

  Future<void> _openKhatmahScreen() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => KhatmahScreen(service: _khatmahService),
      ),
    );
    await _refreshState();
  }

  Future<void> _showQuickJumpDialog() async {
    final l10n = context.l10n;
    if (!_document.isAvailable) {
      return;
    }
    final hasPages = _document.metadata.hasPages;
    final hasJuz = _document.metadata.hasJuz;
    final hasHizbs = _document.metadata.hasHizbs;
    _QuickJumpMode mode =
        hasPages ? _QuickJumpMode.page : _QuickJumpMode.surahAyah;
    String primaryInput = '';
    String ayahInput = '';
    String? primaryError;
    String? ayahError;

    final target = await showDialog<
        ({QuranSurah surah, int ayahNumber, int? pageNumber})>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            void selectMode(_QuickJumpMode nextMode) {
              setDialogState(() {
                mode = nextMode;
                primaryInput = '';
                ayahInput = '';
                primaryError = null;
                ayahError = null;
              });
            }

            void submitDivision({
              required QuranDivisionStart? Function(int number) lookup,
              required String invalidMessage,
              required bool passPageNumber,
            }) {
              final number = QuranService.parseArabicOrAsciiInt(primaryInput);
              final found = number != null ? lookup(number) : null;
              final surah = found != null
                  ? _document.findByNumber(found.surahNumber)
                  : null;
              if (found == null || surah == null) {
                setDialogState(() => primaryError = invalidMessage);
                return;
              }
              Navigator.of(dialogContext).pop((
                surah: surah,
                ayahNumber: found.ayahNumber,
                pageNumber: passPageNumber ? found.number : null,
              ));
            }

            void submit() {
              if (mode == _QuickJumpMode.page) {
                submitDivision(
                  lookup: _document.metadata.pageStartFor,
                  invalidMessage: l10n.quranInvalidPage,
                  passPageNumber: true,
                );
                return;
              }
              if (mode == _QuickJumpMode.juz) {
                submitDivision(
                  lookup: _document.metadata.juzStartFor,
                  invalidMessage: l10n.quranInvalidJuz,
                  passPageNumber: false,
                );
                return;
              }
              if (mode == _QuickJumpMode.hizb) {
                submitDivision(
                  lookup: _document.metadata.hizbStartFor,
                  invalidMessage: l10n.quranInvalidHizb,
                  passPageNumber: false,
                );
                return;
              }

              // سورة وآية
              final surahNumber = QuranService.parseArabicOrAsciiInt(primaryInput);
              final surah = surahNumber != null
                  ? _document.findByNumber(surahNumber)
                  : null;
              if (surah == null) {
                setDialogState(() {
                  primaryError = l10n.quranInvalidSurah;
                  ayahError = null;
                });
                return;
              }
              int ayahNum = 1;
              if (ayahInput.trim().isNotEmpty) {
                final parsedAyah = QuranService.parseArabicOrAsciiInt(ayahInput);
                if (parsedAyah == null ||
                    parsedAyah < 1 ||
                    parsedAyah > surah.ayahCount) {
                  setDialogState(() {
                    primaryError = null;
                    ayahError = l10n.quranInvalidAyah;
                  });
                  return;
                }
                ayahNum = parsedAyah;
              }
              Navigator.of(dialogContext).pop((
                surah: surah,
                ayahNumber: ayahNum,
                pageNumber: null,
              ));
            }

            final primaryHint = switch (mode) {
              _QuickJumpMode.page => l10n.quranPageNumberHint,
              _QuickJumpMode.surahAyah => l10n.quranSurahNumberHint,
              _QuickJumpMode.juz => l10n.quranJuzNumberHint,
              _QuickJumpMode.hizb => l10n.quranHizbNumberHint,
            };

            return AlertDialog(
              title: Text(l10n.quranQuickJumpTitle),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        if (hasPages)
                          ChoiceChip(
                            label: Text(l10n.quranJumpModePage),
                            selected: mode == _QuickJumpMode.page,
                            onSelected: (_) => selectMode(_QuickJumpMode.page),
                          ),
                        ChoiceChip(
                          label: Text(l10n.quranJumpModeSurahAyah),
                          selected: mode == _QuickJumpMode.surahAyah,
                          onSelected: (_) =>
                              selectMode(_QuickJumpMode.surahAyah),
                        ),
                        if (hasJuz)
                          ChoiceChip(
                            label: Text(l10n.quranJumpModeJuz),
                            selected: mode == _QuickJumpMode.juz,
                            onSelected: (_) => selectMode(_QuickJumpMode.juz),
                          ),
                        if (hasHizbs)
                          ChoiceChip(
                            label: Text(l10n.quranJumpModeHizb),
                            selected: mode == _QuickJumpMode.hizb,
                            onSelected: (_) => selectMode(_QuickJumpMode.hizb),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      key: ValueKey<String>('quick_jump_primary_${mode.name}'),
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      onChanged: (value) {
                        primaryInput = value;
                        if (primaryError != null) {
                          setDialogState(() => primaryError = null);
                        }
                      },
                      onSubmitted: (_) => submit(),
                      decoration: InputDecoration(
                        hintText: primaryHint,
                        errorText: primaryError,
                      ),
                    ),
                    if (mode == _QuickJumpMode.surahAyah) ...[
                      const SizedBox(height: AppSpacing.sm),
                      TextField(
                        key: const ValueKey<String>('quick_jump_ayah'),
                        keyboardType: TextInputType.number,
                        onChanged: (value) {
                          ayahInput = value;
                          if (ayahError != null) {
                            setDialogState(() => ayahError = null);
                          }
                        },
                        onSubmitted: (_) => submit(),
                        decoration: InputDecoration(
                          hintText: l10n.quranAyahNumberOptionalHint,
                          errorText: ayahError,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(l10n.tasbeehCancel),
                ),
                ElevatedButton(
                  onPressed: submit,
                  child: Text(l10n.quranJumpButton),
                ),
              ],
            );
          },
        );
      },
    );

    if (target == null || !mounted) {
      return;
    }
    await _openSurah(
      target.surah,
      initialAyahNumber: target.ayahNumber,
      initialPageNumber: target.pageNumber,
    );
  }

  Future<String?> _showCreateFolderDialog() async {
    final created = await showQuranCreateFolderDialog(
      context: context,
      service: _service,
    );
    if (created == null || !mounted) {
      return null;
    }
    setState(() {
      _favoriteFolders = created.folders;
      _selectedFolderFilter = created.createdName;
    });
    return created.createdName;
  }

  Future<void> _confirmDeleteFolder(String folderName) async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${l10n.quranFolderDelete}: $folderName'),
        content: Text(l10n.quranFolderDeleteHint),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.tasbeehCancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.quranDeleteNote),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await _service.deleteFavoriteFolder(folderName);
    final folders = await _service.loadFavoriteFolders();
    if (!mounted) {
      return;
    }
    setState(() {
      _favoriteFolders = folders;
      if (_selectedFolderFilter == folderName) {
        _selectedFolderFilter = null;
      }
    });
  }

  Future<void> _showAssignFolderDialog(String itemKey) {
    return showQuranAssignFolderDialog(
      context: context,
      service: _service,
      initialFolders: _favoriteFolders,
      itemKey: itemKey,
      onFoldersChanged: (refreshed) {
        if (mounted) {
          setState(() => _favoriteFolders = refreshed);
        }
      },
      onFolderCreated: (name) {
        if (mounted) {
          setState(() => _selectedFolderFilter = name);
        }
      },
    );
  }

  Future<void> _removeAyahBookmark(QuranAyah ayah) async {
    setState(() {
      _bookmarkedAyahs.remove(ayah.refKey);
      _recomputeDerivedLists();
    });
    await _service.saveAyahBookmarks(_bookmarkedAyahs);
  }

  String? _formatSurahJuzLine(AppStrings l10n, QuranSurah surah, bool isArabic) {
    final range = _document.metadata.juzRangeForSurah(
      surah.number,
      surah.ayahCount,
    );
    if (range == null) {
      return null;
    }
    final prefix = isArabic ? 'جزء' : l10n.quranJuzLabel;
    return range.start == range.end
        ? '$prefix ${range.start}'
        : '$prefix ${range.start}–${range.end}';
  }

  String _formatSurahAyahCountLine(
    AppStrings l10n,
    int ayahCount,
    bool isArabic,
  ) {
    if (isArabic) {
      final unit = (ayahCount >= 3 && ayahCount <= 10) ? 'آيات' : 'آية';
      return '$ayahCount $unit';
    }
    return ayahCount == 1
        ? '1 ${l10n.quranAyahLabel.toLowerCase()}'
        : '$ayahCount ${l10n.quranAyahCountLabel}';
  }

  String? _formatSurahRevelationLine(AppStrings l10n, QuranSurah surah) {
    final rev = _document.metadata.revelationTypeFor(surah.number);
    if (rev == RevelationType.meccan) {
      return l10n.quranMakki;
    }
    if (rev == RevelationType.medinan) {
      return l10n.quranMadani;
    }
    return null;
  }

  QuranAyahMatch? _resolveDailyAyah() {
    final now = DateTime.now();
    final dayKey = now.year * 10000 + now.month * 100 + now.day;
    if (_cachedDailyAyahDayKey == dayKey &&
        identical(_cachedDailyAyahDoc, _document)) {
      return _cachedDailyAyah;
    }
    final picked = QuranService.pickDailyAyah(_document, now);
    _cachedDailyAyahDayKey = dayKey;
    _cachedDailyAyahDoc = _document;
    _cachedDailyAyah = picked;
    return picked;
  }

  @override
  void dispose() {
    _searchDebounceTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Widget _buildMissingDocumentView(AppStrings l10n, AppPalette palette) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.xl),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(color: palette.border),
          ),
          child: Text(
            l10n.quranFileMissingMessage,
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  Widget _buildDailyAyahCard(
    AppStrings l10n,
    AppPalette palette,
    QuranAyahMatch daily,
  ) {
    return Semantics(
      button: true,
      label:
          '${l10n.quranDailyAyah}، ${daily.surah.name}، ${l10n.quranAyahLabel} ${daily.ayah.ayahNumber}',
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.md),
          onTap: () => _openSurah(
            daily.surah,
            initialAyahNumber: daily.ayah.ayahNumber,
          ),
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.auto_stories_outlined,
                      size: 18,
                      color: palette.accent,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        '${l10n.quranDailyAyah} • ${daily.surah.name} (${daily.ayah.ayahNumber})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: palette.accent,
                            ),
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 13,
                      color: palette.textSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  daily.ayah.text,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.rtl,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontFamily: QuranService.quranFontFamily,
                        height: 1.9,
                        color: palette.textPrimary,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSurahTile(
    AppStrings l10n,
    AppPalette palette,
    QuranSurah surah, {
    bool showFolderAction = false,
  }) {
    final isFav = _favoriteSurahs.contains(surah.id);
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final savedPos = _surahPositions[surah.number];
    final savedLast = _lastRead;
    final savedOffset = savedPos?.scrollOffset ??
        (savedLast != null && savedLast.entryId == surah.id
            ? savedLast.scrollOffset
            : 0.0);
    final savedAyah = savedPos?.ayahNumber ??
        (_lastReadAyah != null && _lastReadAyah!.surahNumber == surah.number
            ? _lastReadAyah!.ayahNumber
            : null);

    final tname = _document.metadata.surahTranslitNameFor(surah.number);
    final juzLine = _formatSurahJuzLine(l10n, surah, isArabic);
    final ayahLine = _formatSurahAyahCountLine(l10n, surah.ayahCount, isArabic);
    final revLine = _formatSurahRevelationLine(l10n, surah);
    final subtitleLabel = <String>[
      if (juzLine != null) juzLine,
      ayahLine,
      if (revLine != null) revLine,
    ].join(' • ');
    final infoStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: palette.textSecondary,
          height: 1.25,
        );

    return RepaintBoundary(
      child: Semantics(
      button: true,
      label: '${surah.name}، $subtitleLabel',
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.md),
          onTap: () => _openSurah(
            surah,
            initialScrollOffset: savedOffset,
            initialAyahNumber: savedAyah,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(color: palette.border),
            ),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: palette.primarySoft,
                          borderRadius: BorderRadius.circular(AppRadii.sm),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${surah.number}',
                            maxLines: 1,
                            softWrap: false,
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(
                                  color: palette.primary,
                                ),
                          ),
                        ),
                      ),
                      if (isFav)
                        PositionedDirectional(
                          top: -5,
                          end: -5,
                          child: Icon(
                            Icons.bookmark_rounded,
                            color: palette.accent,
                            size: 16,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.center,
                          child: Text(
                            QuranService.formatSurahHeadingForFont(
                              surah.number,
                              surah.name,
                            ),
                            textDirection: TextDirection.rtl,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            softWrap: false,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  fontFamily: QuranService.surahNamesFontFamily,
                                  fontSize: 30,
                                  letterSpacing: 0,
                                  fontWeight: FontWeight.w400,
                                  height: 1.35,
                                  color: palette.textPrimary,
                                ),
                          ),
                        ),
                        if (tname != null && tname.isNotEmpty)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.center,
                            child: Text(
                              tname,
                              textDirection: TextDirection.ltr,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              softWrap: false,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    fontSize: 11.5,
                                    height: 1.15,
                                    color: palette.textSecondary,
                                  ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 84),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerEnd,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (juzLine != null)
                            Text(
                              juzLine,
                              maxLines: 1,
                              softWrap: false,
                              style: infoStyle,
                            ),
                          Text(
                            ayahLine,
                            maxLines: 1,
                            softWrap: false,
                            style: infoStyle,
                          ),
                          if (revLine != null)
                            Text(
                              revLine,
                              maxLines: 1,
                              softWrap: false,
                              style: infoStyle,
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (showFolderAction)
                    IconButton(
                      tooltip: l10n.quranFolderAssign,
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      onPressed: () => _showAssignFolderDialog(surah.id),
                      icon: Icon(
                        Icons.drive_file_move_outlined,
                        color: palette.textSecondary,
                        size: 20,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
    );
  }

  Widget _buildSurahsTab(AppStrings l10n, AppPalette palette) {
    final savedLast = _lastRead;
    final lastReadSurah =
        savedLast != null ? _document.findById(savedLast.entryId) : null;
    final lastAyah = _lastReadAyah != null &&
            lastReadSurah != null &&
            _lastReadAyah!.surahNumber == lastReadSurah.number
        ? _lastReadAyah!.ayahNumber
        : null;

    final dailyAyah = _resolveDailyAyah();
    final headerItems = <Widget>[
      if (lastReadSurah != null && savedLast != null)
        Material(
          color: palette.primarySoft,
          borderRadius: BorderRadius.circular(AppRadii.md),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadii.md),
            onTap: () => _openSurah(
              lastReadSurah,
              initialScrollOffset: savedLast.scrollOffset,
              initialAyahNumber: lastAyah,
            ),
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: palette.primary),
              ),
              child: Row(
                children: [
                  Icon(Icons.history_rounded, color: palette.primary),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.quranContinueReading,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: palette.primary),
                        ),
                        Text(
                          lastAyah != null
                              ? '${lastReadSurah.name} • ${l10n.quranAyahLabel} $lastAyah'
                              : lastReadSurah.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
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
      if (!_document.metadata.isAvailable)
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: palette.surfaceMuted,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            border: Border.all(color: palette.border),
          ),
          child: Text(
            l10n.quranMetadataMissing,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.textSecondary,
                ),
          ),
        ),
      Text(
        l10n.quranPrayerPairNote,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: palette.textSecondary,
            ),
      ),
      if (dailyAyah != null) _buildDailyAyahCard(l10n, palette, dailyAyah),
    ];

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.xl,
      ),
      itemCount: headerItems.length + _document.surahs.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        if (index < headerItems.length) {
          return headerItems[index];
        }
        return _buildSurahTile(
          l10n,
          palette,
          _document.surahs[index - headerItems.length],
        );
      },
    );
  }

  Widget _buildJuzTab(AppStrings l10n, AppPalette palette) {
    final juzStarts = _document.metadata.juzStarts;
    if (juzStarts.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.xl),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(color: palette.border),
            ),
            child: Text(
              l10n.quranMetadataMissing,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.xs,
            AppSpacing.lg,
            AppSpacing.xs,
          ),
          child: Material(
            color: palette.surface,
            borderRadius: BorderRadius.circular(AppRadii.md),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadii.md),
              onTap: _openKhatmahScreen,
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: Border.all(color: palette.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.auto_stories_rounded,
                          size: 18,
                          color: palette.primary,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            l10n.quranKhatmahLabel,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        Text(
                          '${_khatmahState.completedCount} / ${KhatmahState.totalParts} (${_khatmahState.percent}%)',
                          textDirection: TextDirection.ltr,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: palette.primary),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    LinearProgressIndicator(
                      value: _khatmahState.progress,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(4),
                      backgroundColor: palette.surfaceMuted,
                      color: palette.primary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.xs,
              AppSpacing.lg,
              AppSpacing.xl,
            ),
            itemCount: juzStarts.length,
            separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, index) {
              final juz = juzStarts[index];
              final isCompleted =
                  _khatmahState.completedParts.contains(juz.number);
              final surah = _document.findByNumber(juz.surahNumber);
              final surahLabel = QuranService.normalizeDisplaySurahName(
                juz.surahNumber,
                surah?.name ??
                    _document.metadata.surahNameFor(juz.surahNumber) ??
                    QuranSurahNames.nameFor(juz.surahNumber),
              );
              final startPage = _document.metadata.pageForAyah(
                juz.surahNumber,
                juz.ayahNumber,
              );
              final startHizb = _document.metadata.hizbForAyah(
                juz.surahNumber,
                juz.ayahNumber,
              );
              final juzSubtitleParts = <String>[
                '$surahLabel • ${l10n.quranAyahLabel} ${juz.ayahNumber}',
                if (startHizb != null)
                  '${l10n.quranHizbLabel} ${startHizb.hizb}',
                if (startPage != null) '${l10n.quranPageLabel} $startPage',
              ];

              return Material(
                color: palette.surface,
                borderRadius: BorderRadius.circular(AppRadii.md),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  onTap: surah != null
                      ? () => _openSurah(
                            surah,
                            initialAyahNumber: juz.ayahNumber,
                          )
                      : null,
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      border: Border.all(
                        color: isCompleted ? palette.primary : palette.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isCompleted
                                ? palette.primary
                                : palette.primarySoft,
                            borderRadius: BorderRadius.circular(AppRadii.sm),
                          ),
                          child: Text(
                            '${juz.number}',
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(
                                  color: isCompleted
                                      ? Colors.white
                                      : palette.primary,
                                ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${l10n.quranJuzLabel} ${juz.number}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                juzSubtitleParts.join(' • '),
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      color: palette.textSecondary,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        Semantics(
                          checked: isCompleted,
                          label: '${l10n.quranMarkJuzRead} ${juz.number}',
                          child: Checkbox(
                            value: isCompleted,
                            onChanged: (_) => _toggleKhatmahPart(juz.number),
                          ),
                        ),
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
    );
  }

  Widget _buildHizbsTab(AppStrings l10n, AppPalette palette) {
    final hizbStarts = _document.metadata.hizbStarts;
    if (hizbStarts.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.xl),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(color: palette.border),
            ),
            child: Text(
              l10n.quranMetadataMissing,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.xl,
      ),
      itemCount: hizbStarts.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final hizb = hizbStarts[index];
        final surah = _document.findByNumber(hizb.surahNumber);
        final surahLabel = QuranService.normalizeDisplaySurahName(
          hizb.surahNumber,
          surah?.name ??
              _document.metadata.surahNameFor(hizb.surahNumber) ??
              QuranSurahNames.nameFor(hizb.surahNumber),
        );
        final juzNum = _document.metadata.juzForAyah(
          hizb.surahNumber,
          hizb.ayahNumber,
        );
        final startPage = _document.metadata.pageForAyah(
          hizb.surahNumber,
          hizb.ayahNumber,
        );
        final subtitleParts = <String>[
          '$surahLabel • ${l10n.quranAyahLabel} ${hizb.ayahNumber}',
          if (juzNum != null) '${l10n.quranJuzLabel} $juzNum',
          if (startPage != null) '${l10n.quranPageLabel} $startPage',
        ];

        return Material(
          color: palette.surface,
          borderRadius: BorderRadius.circular(AppRadii.md),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadii.md),
            onTap: surah != null
                ? () => _openSurah(
                      surah,
                      initialAyahNumber: hizb.ayahNumber,
                    )
                : null,
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: palette.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: palette.primarySoft,
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                    ),
                    child: Text(
                      '${hizb.number}',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: palette.primary,
                          ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${l10n.quranHizbLabel} ${hizb.number}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitleParts.join(' • '),
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: palette.textSecondary,
                                  ),
                        ),
                      ],
                    ),
                  ),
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
    );
  }

  Widget _buildFavoritesTab(AppStrings l10n, AppPalette palette) {
    final totalAll = _bookmarkedAyahItems.length + _favoriteSurahItems.length;
    if (totalAll == 0 && _favoriteFolders.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Text(
            l10n.quranAyahEmptyFavorites,
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final folderNames = _favoriteFolders.keys.toList()..sort();
    final activeFilter = (_selectedFolderFilter != null &&
            _selectedFolderFilter!.isNotEmpty &&
            !_favoriteFolders.containsKey(_selectedFolderFilter))
        ? null
        : _selectedFolderFilter;
    final allAssignedKeys = <String>{
      for (final s in _favoriteFolders.values) ...s,
    };

    bool matchesFilter(String itemKey) {
      if (activeFilter == null) {
        return true;
      }
      if (activeFilter.isEmpty) {
        return !allAssignedKeys.contains(itemKey);
      }
      return _favoriteFolders[activeFilter]?.contains(itemKey) ?? false;
    }

    final filteredAyahs = _bookmarkedAyahItems
        .where((item) => matchesFilter(item.ayah.refKey))
        .toList(growable: false);
    final filteredSurahs = _favoriteSurahItems
        .where((surah) => matchesFilter(surah.id))
        .toList(growable: false);
    final total = filteredAyahs.length + filteredSurahs.length;

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.xs,
          ),
          child: Row(
            children: [
              ChoiceChip(
                label: Text(l10n.quranFoldersAll),
                selected: activeFilter == null,
                onSelected: (_) => setState(() => _selectedFolderFilter = null),
              ),
              if (folderNames.isNotEmpty) ...[
                const SizedBox(width: AppSpacing.xs),
                ChoiceChip(
                  label: Text(l10n.quranFoldersUnfiled),
                  selected: activeFilter == '',
                  onSelected: (_) => setState(() => _selectedFolderFilter = ''),
                ),
              ],
              for (final name in folderNames) ...[
                const SizedBox(width: AppSpacing.xs),
                ChoiceChip(
                  label: Text(name),
                  selected: activeFilter == name,
                  onSelected: (_) =>
                      setState(() => _selectedFolderFilter = name),
                ),
              ],
              const SizedBox(width: AppSpacing.xs),
              ActionChip(
                avatar: const Icon(Icons.create_new_folder_outlined, size: 18),
                label: Text(l10n.quranFolderNew),
                onPressed: _showCreateFolderDialog,
              ),
              if (activeFilter != null && activeFilter.isNotEmpty) ...[
                const SizedBox(width: AppSpacing.xs),
                IconButton(
                  tooltip: l10n.quranFolderDelete,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: () => _confirmDeleteFolder(activeFilter),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: palette.danger,
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: total == 0
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Text(
                      activeFilter == null
                          ? l10n.quranAyahEmptyFavorites
                          : l10n.quranFolderEmpty,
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
                  itemCount: total,
                  separatorBuilder: (_, __) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    if (index < filteredAyahs.length) {
                      final item = filteredAyahs[index];
                      return Semantics(
                        button: true,
                        label:
                            '${item.surah.name}، ${l10n.quranAyahLabel} ${item.ayah.ayahNumber}',
                        child: Material(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(AppRadii.md),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(AppRadii.md),
                            onTap: () => _openSurah(
                              item.surah,
                              initialAyahNumber: item.ayah.ayahNumber,
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              decoration: BoxDecoration(
                                borderRadius:
                                    BorderRadius.circular(AppRadii.md),
                                border: Border.all(color: palette.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          item.surah.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      Text(
                                        '${l10n.quranAyahLabel} ${item.ayah.ayahNumber}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: palette.primary),
                                      ),
                                      const Spacer(),
                                      IconButton(
                                        tooltip: l10n.quranFolderAssign,
                                        constraints: const BoxConstraints(
                                          minWidth: 48,
                                          minHeight: 48,
                                        ),
                                        onPressed: () =>
                                            _showAssignFolderDialog(
                                          item.ayah.refKey,
                                        ),
                                        icon: Icon(
                                          Icons.drive_file_move_outlined,
                                          size: 20,
                                          color: palette.textSecondary,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: l10n.quranBookmarkAyah,
                                        constraints: const BoxConstraints(
                                          minWidth: 48,
                                          minHeight: 48,
                                        ),
                                        onPressed: () =>
                                            _removeAyahBookmark(item.ayah),
                                        icon: Icon(
                                          Icons.bookmark_remove_outlined,
                                          size: 20,
                                          color: palette.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    item.ayah.text,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyLarge
                                        ?.copyWith(
                                          fontFamily:
                                              QuranService.quranFontFamily,
                                          height: 1.8,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }

                    final surah = filteredSurahs[index - filteredAyahs.length];
                    return _buildSurahTile(
                      l10n,
                      palette,
                      surah,
                      showFolderAction: true,
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildSearchResultsView(AppStrings l10n, AppPalette palette) {
    final surahCount = _matchedSurahsByName.length;
    final ayahCount = _matchedAyahs.length;
    final total = surahCount + ayahCount;
    if (total == 0) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Text(
            l10n.readerEmptySearch,
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ayahCount > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.xs,
              AppSpacing.lg,
              AppSpacing.xs,
            ),
            child: Text(
              '${l10n.quranSearchResultsLabel}: $ayahCount',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: palette.textSecondary,
                  ),
            ),
          ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.xs,
              AppSpacing.lg,
              AppSpacing.xl,
            ),
            itemCount: total,
            separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, index) {
              if (index < surahCount) {
                return _buildSurahTile(
                  l10n,
                  palette,
                  _matchedSurahsByName[index],
                );
              }
              final match = _matchedAyahs[index - surahCount];
              return RepaintBoundary(
                child: Material(
                color: palette.surface,
                borderRadius: BorderRadius.circular(AppRadii.md),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  onTap: () => _openSurah(
                    match.surah,
                    initialAyahNumber: match.ayah.ayahNumber,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      border: Border.all(color: palette.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Text(
                              match.surah.name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Text(
                              '${l10n.quranAyahLabel} ${match.ayah.ayahNumber}',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: palette.primary),
                            ),
                            const Spacer(),
                            Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 14,
                              color: palette.textSecondary,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        HighlightedQuranText(
                          text: match.ayah.text,
                          query: _rawQuery,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.bodyLarge?.copyWith(
                                    fontFamily: QuranService.quranFontFamily,
                                    height: 1.85,
                                  ),
                        ),
                      ],
                    ),
                  ),
                ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.sectionQuran),
          actions: [
            IconButton(
              tooltip: l10n.quranWirdAndStats,
              onPressed: _openWirdStatsScreen,
              icon: const Icon(Icons.insights_rounded),
            ),
            IconButton(
              tooltip: l10n.quranQuickJumpTitle,
              onPressed: _document.isAvailable ? _showQuickJumpDialog : null,
              icon: const Icon(Icons.menu_book_rounded),
            ),
          ],
          bottom: _normalizedQuery.isEmpty
              ? TabBar(
                  labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                  tabs: [
                    Tab(text: l10n.quranTabSurahs),
                    Tab(text: l10n.quranTabJuz),
                    Tab(text: l10n.quranTabHizbs),
                    Tab(text: l10n.quranTabFavorites),
                  ],
                )
              : null,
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
                        hintText: l10n.quranSearchHint,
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
                  Expanded(
                    child: _isLoading
                        ? const Center(child: CircularProgressIndicator())
                        : !_document.isAvailable
                            ? _buildMissingDocumentView(l10n, palette)
                            : _normalizedQuery.isNotEmpty
                                ? _buildSearchResultsView(l10n, palette)
                                : TabBarView(
                                    children: [
                                      _buildSurahsTab(l10n, palette),
                                      _buildJuzTab(l10n, palette),
                                      _buildHizbsTab(l10n, palette),
                                      _buildFavoritesTab(l10n, palette),
                                    ],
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
