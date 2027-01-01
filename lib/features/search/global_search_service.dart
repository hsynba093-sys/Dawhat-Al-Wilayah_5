import '../../core/text/arabic_normalizer.dart';
import '../../models/banner_item.dart';
import '../../models/reader_entry.dart';
import '../../models/section_item.dart';
import '../calendar/hijri_calendar_service.dart';
import '../home/banner_service.dart';
import '../quran/quran_models.dart';
import '../quran/quran_service.dart';
import '../reader/reader_service.dart';

/// نوع نتيجة البحث أو المفضلة الموحدة.
enum SearchResultKind {
  reader,
  banner,
  hijriEvent,
}

/// نتيجة موحدة من أي قسم في التطبيق.
class GlobalSearchResult {
  const GlobalSearchResult({
    required this.kind,
    required this.id,
    required this.title,
    required this.subtitle,
    required this.isFavorite,
    this.sectionId,
    this.entry,
    this.quranSurah,
    this.quranNoticeLines = const <String>[],
  });

  final SearchResultKind kind;
  final String id;
  final String title;
  final String subtitle;
  final bool isFavorite;
  final AppSectionId? sectionId;
  final ReaderEntry? entry;
  final QuranSurah? quranSurah;
  final List<String> quranNoticeLines;
}

/// خدمة البحث الشامل والمفضلة الموحدة عبر جميع أقسام التطبيق.
class GlobalSearchService {
  const GlobalSearchService({
    this.readerService = const ReaderService(),
    this.quranService = const QuranService(),
    this.bannerService = const BannerService(),
    this.calendarService = const HijriCalendarService(),
  });

  final ReaderService readerService;
  final QuranService quranService;
  final BannerService bannerService;
  final HijriCalendarService calendarService;

  static const List<AppSectionId> textSections = <AppSectionId>[
    AppSectionId.quran,
    AppSectionId.duas,
    AppSectionId.ziyarat,
    AppSectionId.adhkar,
    AppSectionId.taqeebat,
    AppSectionId.narrations,
    AppSectionId.deeds,
    AppSectionId.rakaat,
    AppSectionId.guide,
  ];

  Future<List<GlobalSearchResult>> _loadSectionResults(
    AppSectionId sectionId,
  ) async {
    if (sectionId == AppSectionId.quran) {
      final loaded = await Future.wait<Object>(<Future<Object>>[
        quranService.loadDocument(),
        readerService.loadFavorites(AppSectionId.quran),
      ]);
      final quranDoc = loaded[0] as QuranDocument;
      final favs = loaded[1] as Set<String>;
      return quranDoc.surahs
          .map(
            (surah) => GlobalSearchResult(
              kind: SearchResultKind.reader,
              id: '${AppSectionId.quran.name}:${surah.id}',
              title: surah.name,
              subtitle: '${surah.ayahCount}',
              isFavorite: favs.contains(surah.id),
              sectionId: AppSectionId.quran,
              quranSurah: surah,
              quranNoticeLines: quranDoc.noticeLines,
            ),
          )
          .toList();
    }

    final loaded = await Future.wait<Object>(<Future<Object>>[
      readerService.loadEntries(sectionId),
      readerService.loadFavorites(sectionId),
    ]);
    final entries = loaded[0] as List<ReaderEntry>;
    final favs = loaded[1] as Set<String>;
    return entries
        .map(
          (entry) => GlobalSearchResult(
            kind: SearchResultKind.reader,
            id: '${sectionId.name}:${entry.id}',
            title: entry.title,
            subtitle: entry.source,
            isFavorite: favs.contains(entry.id),
            sectionId: sectionId,
            entry: entry,
          ),
        )
        .toList();
  }

  Future<List<GlobalSearchResult>> _loadBannerResults() async {
    final loaded = await Future.wait<Object>(<Future<Object>>[
      bannerService.loadItems(),
      bannerService.loadSavedIds(),
    ]);
    final bannerItems = loaded[0] as List<BannerItem>;
    final savedBannerIds = loaded[1] as Set<String>;
    return bannerItems
        .map(
          (b) => GlobalSearchResult(
            kind: SearchResultKind.banner,
            id: 'banner:${b.id}',
            title: b.text,
            subtitle: [
              if (b.author.isNotEmpty) b.author,
              if (b.source.isNotEmpty) b.source,
            ].join(' • '),
            isFavorite: savedBannerIds.contains(b.id),
          ),
        )
        .toList();
  }

  Future<List<GlobalSearchResult>> _loadEventResults() async {
    final events = await calendarService.loadEvents();
    return events
        .map(
          (ev) => GlobalSearchResult(
            kind: SearchResultKind.hijriEvent,
            id: 'event:${ev.id}',
            title: ev.title,
            subtitle: ev.note,
            isFavorite: false,
          ),
        )
        .toList();
  }

  Future<List<GlobalSearchResult>> loadAllItems() async {
    final groups = await Future.wait<List<GlobalSearchResult>>(
      <Future<List<GlobalSearchResult>>>[
        for (final sectionId in textSections) _loadSectionResults(sectionId),
        _loadBannerResults(),
        _loadEventResults(),
      ],
    );
    return <GlobalSearchResult>[
      for (final group in groups) ...group,
    ];
  }

  /// دالة تصفية نقية تتجاهل التشكيل والهمزات وتسهّل اختبار البحث والمفضلة الموحدة.
  static List<GlobalSearchResult> filterResults(
    List<GlobalSearchResult> items, {
    String query = '',
    bool favoritesOnly = false,
  }) {
    final normalized = ArabicNormalizer.normalize(query);
    return items.where((item) {
      if (favoritesOnly && !item.isFavorite) {
        return false;
      }
      if (normalized.isEmpty) {
        return true;
      }
      final surah = item.quranSurah;
      if (surah != null) {
        return surah.search(query).matchCount > 0;
      }
      final entry = item.entry;
      if (entry != null) {
        return entry.matchesNormalizedQuery(normalized);
      }
      return ArabicNormalizer.normalize(item.title).contains(normalized) ||
          ArabicNormalizer.normalize(item.subtitle).contains(normalized);
    }).toList();
  }
}
