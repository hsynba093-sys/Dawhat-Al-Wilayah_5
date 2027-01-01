import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/feedback/app_confirmation.dart';
import '../../core/text/arabic_normalizer.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../reader/reader_service.dart';
import '../settings/settings_controller.dart';
import 'highlighted_quran_text.dart';
import 'quran_ayah_image_service.dart';
import 'quran_folder_dialog.dart';
import 'quran_metadata.dart';
import 'quran_models.dart';
import 'quran_reading_service.dart';
import 'quran_recitation_background.dart';
import 'quran_recitation_contracts.dart';
import 'quran_recitation_controller.dart';
import 'quran_recitation_sheet.dart';
import 'quran_service.dart';

/// لوحة الألوان الورقية الدافئة لوضع القراءة الورقي (Sepia).
const AppPalette _kSepiaPalette = AppPalette(
  background: Color(0xFFF4ECD8),
  surface: Color(0xFFFAF3E3),
  surfaceMuted: Color(0xFFEAE0C7),
  border: Color(0xFFD5C5A3),
  primary: Color(0xFF1D5B47),
  primarySoft: Color(0xFFE2DFCA),
  accent: Color(0xFF9A6B22),
  accentSoft: Color(0xFFECE0C3),
  textPrimary: Color(0xFF332719),
  textSecondary: Color(0xFF6B5842),
  bannerStart: Color(0xFF1D5B47),
  bannerEnd: Color(0xFF287059),
  onBanner: Color(0xFFFAF3E3),
  danger: Color(0xFFA63434),
);

/// شاشة قراءة القرآن:
/// - وضعا قراءة: آية آية، وصفحات متصلة حسب أرقام الصفحات في quran-data.xml.
/// - خلفيات قراءة: فاتح، داكن، ورقي، مع تحكم بتباعد الأسطر وحجم الخط.
/// - ملاحظة شخصية على الآية، نسخ ومشاركة الآية مع المرجع، علامات المفضلة، السجدات.
/// - تمرير تلقائي بسرعة قابلة للتعديل يتوقف تلقائياً عند الخروج أو السحب أو الخلفية.
/// - إبقاء الشاشة مضاءة أثناء القراءة فقط، وتسجيل وقت القراءة والصفحات لإحصائيات القراءة.
class QuranSurahDetailScreen extends StatefulWidget {
  const QuranSurahDetailScreen({
    super.key,
    required this.surah,
    this.noticeLines = const <String>[],
    required this.initialFavorite,
    this.initialScrollOffset = 0.0,
    this.initialAyahQuery = '',
    this.initialAyahNumber,
    this.initialPageNumber,
    this.allSurahs,
    this.metadata,
    this.service,
    this.readingService,
    this.settingsController,
    this.onShareAyah,
    this.onShareAyahImage,
    this.onWakelockChanged,
    this.recitationSource,
    this.audioEngine,
  });

  final QuranSurah surah;
  final List<String> noticeLines;
  final bool initialFavorite;
  final double initialScrollOffset;
  final String initialAyahQuery;
  final int? initialAyahNumber;
  final int? initialPageNumber;
  final List<QuranSurah>? allSurahs;
  final QuranMetadata? metadata;
  final QuranService? service;
  final QuranReadingService? readingService;
  final SettingsController? settingsController;
  final Future<void> Function(String text)? onShareAyah;
  final Future<void> Function(Uint8List pngBytes, String fileName)?
      onShareAyahImage;
  final Future<void> Function(bool enabled)? onWakelockChanged;
  final QuranRecitationSource? recitationSource;
  final QuranAudioEngine? audioEngine;

  @override
  State<QuranSurahDetailScreen> createState() => _QuranSurahDetailScreenState();
}

class _QuranSurahDetailScreenState extends State<QuranSurahDetailScreen>
    with WidgetsBindingObserver {
  static const double _fontStep = 0.15;
  static const double _estimatedAyahExtent = 148.0;
  static const Duration _autoScrollTick = Duration(milliseconds: 32);
  static const Duration _minVisibleDwell = Duration(seconds: 5);

  late final QuranService _service;
  late final QuranReadingService _readingService;
  late final ScrollController _scrollController;
  late ScrollController _pageScrollController;
  late final TextEditingController _searchController;

  Timer? _saveOffsetTimer;
  Timer? _autoScrollTimer;
  bool _autoScrollActive = false;
  bool _autoScrollBarVisible = false;

  late QuranSurah _currentSurah;
  List<QuranSurah> _allSurahs = const <QuranSurah>[];
  QuranMetadata _metadata = QuranMetadata.empty;
  QuranDocument _cachedFullDocument = QuranDocument.empty;

  double _fontScale = ReaderService.defaultFontScale;
  bool _isFavorite = false;
  Set<String> _favoriteSurahs = <String>{};
  Set<String> _bookmarkedAyahs = <String>{};
  Map<String, String> _ayahNotes = <String, String>{};
  QuranReadingPreferences _prefs = QuranReadingPreferences.defaults;
  Set<QuranAyahMenuAction> _visibleAyahMenuActions =
      Set<QuranAyahMenuAction>.from(QuranAyahMenuAction.values);
  final ValueNotifier<Set<String>> _selectedAyahRefs =
      ValueNotifier<Set<String>>(const <String>{});

  String _normalizedQuery = '';
  String _imlaeiQuery = '';
  List<QuranAyah> _visibleAyahs = const <QuranAyah>[];

  int? _highlightedAyahNumber;
  GlobalKey? _targetAyahKey;
  int _jumpAttempts = 0;

  double _lastSavedOffset = 0.0;
  bool _hasSavedLastRead = false;
  bool _wakelockActive = false;

  // تتبع إحصائيات القراءة للجلسة الحالية (لا تُحسب الصفحة أو الآية إلا بعد ظهور فعلي 5 ثوانٍ)
  DateTime? _sessionStart;
  final Set<int> _sessionPagesViewed = <int>{};
  final Set<String> _sessionAyahsViewed = <String>{};
  final Map<int, ({BuildContext context, List<String> ayahRefs})>
      _mountedPageItems =
      <int, ({BuildContext context, List<String> ayahRefs})>{};
  final Map<String, ({BuildContext context, int? pageNumber})>
      _mountedAyahItems =
      <String, ({BuildContext context, int? pageNumber})>{};
  final Map<int, Timer> _pageDwellTimers = <int, Timer>{};
  final Map<String, Timer> _ayahDwellTimers = <String, Timer>{};
  bool _isAppResumed = true;
  bool _visibilityCheckScheduled = false;
  int? _activeTargetPage;
  int _anchorPageIndex = 0;
  int? _targetSurahNumber;
  int _continuousViewEpoch = 0;
  GlobalKey _centerSliverKey = GlobalKey();
  GlobalKey _targetSurahHeadingKey = GlobalKey();
  bool _isJumpingToTargetPage = false;
  int _pageJumpAttempts = 0;
  double _lastPageTrackerOffset = 0.0;
  final Map<
      int,
      ({
        List<QuranAyah> ayahs,
        List<String> ayahRefs,
        int? juzNum,
        int? hizbNum,
        bool hasObligatorySajda,
        List<({
          int? headingSurahNumber,
          String? headingName,
          String? headingBasmala,
          String? firstAyahDisplayText,
          List<QuranAyah> ayahs,
        })> segments,
      })> _pageDataCache = <int,
      ({
        List<QuranAyah> ayahs,
        List<String> ayahRefs,
        int? juzNum,
        int? hizbNum,
        bool hasObligatorySajda,
        List<({
          int? headingSurahNumber,
          String? headingName,
          String? headingBasmala,
          String? firstAyahDisplayText,
          List<QuranAyah> ayahs,
        })> segments,
      })>{};
  bool _statsFlushing = false;

  // وضع الحفظ: إخفاء الآيات وكشفها بالضغط مع عداد تكرار المراجعة
  bool _memorizationMode = false;
  int _reviewTargetRepeats = 3;
  int _reviewCompletedRepeats = 0;
  final Set<String> _revealedAyahs = <String>{};

  // متحكم هيكل مشغل التلاوة (يُنشأ عند الطلب لتوفير الذاكرة)
  QuranRecitationController? _recitationController;
  QuranRecitationController? _trackedRecitationController;
  bool _ownsRecitationController = false;
  final _RecitationAyahHighlightRegistry _recitationHighlightRegistry =
      _RecitationAyahHighlightRegistry();
  final ValueNotifier<String?> _recitationActiveAyahNotifier =
      ValueNotifier<String?>(null);
  bool _recitationAutoScrollPaused = false;
  bool _isUserDraggingScroll = false;
  Timer? _recitationAutoScrollResumeTimer;
  int _recitationScrollAttempts = 0;
  String? _pendingRecitationScrollRef;
  static const Duration _recitationAutoScrollResumeDelay = Duration(seconds: 6);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setWakelock(true);
    _sessionStart = DateTime.now();

    _service = widget.service ?? const QuranService();
    _readingService = widget.readingService ?? const QuranReadingService();
    if (widget.settingsController?.themeMode == ThemeMode.dark) {
      _prefs = _prefs.copyWith(background: QuranReadingBackground.dark);
    }
    _currentSurah = widget.surah;
    _allSurahs = widget.allSurahs ?? const <QuranSurah>[];
    _metadata = widget.metadata ?? QuranMetadata.empty;
    _activeTargetPage = widget.initialPageNumber;
    _isFavorite = widget.initialFavorite;
    if (widget.initialFavorite) {
      _favoriteSurahs = <String>{widget.surah.id};
    }

    if (_allSurahs.isNotEmpty && _metadata.isAvailable) {
      _cachedFullDocument = QuranDocument(
        surahs: _allSurahs,
        totalAyahs: _allSurahs.fold<int>(0, (acc, s) => acc + s.ayahCount),
        noticeLines: widget.noticeLines,
        metadata: _metadata,
      );
    }

    _searchController = TextEditingController(text: widget.initialAyahQuery);
    _normalizedQuery =
        ArabicNormalizer.normalizeQuranSkeleton(widget.initialAyahQuery);
    _imlaeiQuery =
        ArabicNormalizer.normalizeQuranImlaei(widget.initialAyahQuery);
    _highlightedAyahNumber = widget.initialAyahNumber;
    if (_highlightedAyahNumber != null) {
      _targetAyahKey = GlobalKey();
    }
    _recomputeVisibleAyahs();
    _prepareContinuousTarget(
      targetPage: widget.initialPageNumber,
      targetAyah: widget.initialAyahNumber,
    );
    _scrollController = ScrollController()..addListener(_onScroll);
    _pageScrollController = ScrollController()..addListener(_onPageScroll);
    _loadInitialState();
  }

  void _cancelAllDwellTimers() {
    for (final timer in _pageDwellTimers.values) {
      timer.cancel();
    }
    _pageDwellTimers.clear();
    for (final timer in _ayahDwellTimers.values) {
      timer.cancel();
    }
    _ayahDwellTimers.clear();
  }

  void _mountPageItem(
    int pageNumber,
    BuildContext itemContext,
    List<String> ayahRefs,
  ) {
    _mountedPageItems[pageNumber] = (
      context: itemContext,
      ayahRefs: ayahRefs,
    );
    _scheduleVisibilityCheck();
  }

  void _unmountPageItem(int pageNumber, BuildContext itemContext) {
    final existing = _mountedPageItems[pageNumber];
    if (existing != null && identical(existing.context, itemContext)) {
      _mountedPageItems.remove(pageNumber);
      _pageDwellTimers.remove(pageNumber)?.cancel();
    }
  }

  void _mountAyahItem(
    String refKey,
    BuildContext itemContext,
    int? pageNumber,
  ) {
    _mountedAyahItems[refKey] = (
      context: itemContext,
      pageNumber: pageNumber,
    );
    _scheduleVisibilityCheck();
  }

  void _unmountAyahItem(String refKey, BuildContext itemContext) {
    final existing = _mountedAyahItems[refKey];
    if (existing != null && identical(existing.context, itemContext)) {
      _mountedAyahItems.remove(refKey);
      _ayahDwellTimers.remove(refKey)?.cancel();
    }
  }

  void _scheduleVisibilityCheck() {
    if (_visibilityCheckScheduled || !mounted || !_isAppResumed) {
      return;
    }
    _visibilityCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _visibilityCheckScheduled = false;
      _updateVisibleDwellTimers();
    });
  }

  bool _isBoxActuallyVisible(
    BuildContext itemContext,
    RenderBox viewportBox, {
    required double minVisiblePx,
    required double minFraction,
  }) {
    if (!itemContext.mounted || !viewportBox.attached || !viewportBox.hasSize) {
      return false;
    }
    final renderObj = itemContext.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.attached || !renderObj.hasSize) {
      return false;
    }
    final itemHeight = renderObj.size.height;
    final itemWidth = renderObj.size.width;
    if (itemHeight <= 0 || itemWidth <= 0) {
      return false;
    }
    final topLeft =
        renderObj.localToGlobal(Offset.zero, ancestor: viewportBox);
    final itemRect = topLeft & renderObj.size;
    final viewportRect = Offset.zero & viewportBox.size;
    final intersection = itemRect.intersect(viewportRect);
    if (intersection.width <= 0 || intersection.height <= 0) {
      return false;
    }
    final requiredHeight = math.min(itemHeight * minFraction, minVisiblePx);
    return intersection.height >= requiredHeight;
  }

  RenderBox? _viewportBoxFor(ScrollController controller) {
    if (!controller.hasClients) {
      return null;
    }
    final renderObj =
        controller.position.context.storageContext.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.attached || !renderObj.hasSize) {
      return null;
    }
    return renderObj;
  }

  void _updateVisibleDwellTimers() {
    if (!mounted || !_isAppResumed) {
      _cancelAllDwellTimers();
      return;
    }
    if (_isContinuousMode) {
      for (final timer in _ayahDwellTimers.values) {
        timer.cancel();
      }
      _ayahDwellTimers.clear();
      final viewportBox = _viewportBoxFor(_pageScrollController);
      if (viewportBox == null) {
        return;
      }
      for (final entry in _mountedPageItems.entries.toList(growable: false)) {
        final pageNumber = entry.key;
        final item = entry.value;
        if (_sessionPagesViewed.contains(pageNumber)) {
          _pageDwellTimers.remove(pageNumber)?.cancel();
          continue;
        }
        final visible = _isBoxActuallyVisible(
          item.context,
          viewportBox,
          minVisiblePx: 80.0,
          minFraction: 0.25,
        );
        if (!visible) {
          _pageDwellTimers.remove(pageNumber)?.cancel();
          continue;
        }
        if (_pageDwellTimers.containsKey(pageNumber)) {
          continue;
        }
        final ayahRefs = item.ayahRefs;
        _pageDwellTimers[pageNumber] = Timer(_minVisibleDwell, () {
          _pageDwellTimers.remove(pageNumber);
          if (!mounted || !_isAppResumed || !_isContinuousMode) {
            return;
          }
          final currentItem = _mountedPageItems[pageNumber];
          final currentViewport = _viewportBoxFor(_pageScrollController);
          if (currentItem == null ||
              currentViewport == null ||
              !_isBoxActuallyVisible(
                currentItem.context,
                currentViewport,
                minVisiblePx: 80.0,
                minFraction: 0.25,
              )) {
            return;
          }
          if (pageNumber >= 1 && pageNumber <= 604) {
            _sessionPagesViewed.add(pageNumber);
          }
          _sessionAyahsViewed.addAll(ayahRefs);
        });
      }
      return;
    }

    for (final timer in _pageDwellTimers.values) {
      timer.cancel();
    }
    _pageDwellTimers.clear();
    final viewportBox = _viewportBoxFor(_scrollController);
    if (viewportBox == null) {
      return;
    }
    for (final entry in _mountedAyahItems.entries.toList(growable: false)) {
      final refKey = entry.key;
      final item = entry.value;
      if (_sessionAyahsViewed.contains(refKey)) {
        _ayahDwellTimers.remove(refKey)?.cancel();
        continue;
      }
      final visible = _isBoxActuallyVisible(
        item.context,
        viewportBox,
        minVisiblePx: 48.0,
        minFraction: 0.25,
      );
      if (!visible) {
        _ayahDwellTimers.remove(refKey)?.cancel();
        continue;
      }
      if (_ayahDwellTimers.containsKey(refKey)) {
        continue;
      }
      final pageNumber = item.pageNumber;
      _ayahDwellTimers[refKey] = Timer(_minVisibleDwell, () {
        _ayahDwellTimers.remove(refKey);
        if (!mounted || !_isAppResumed || _isContinuousMode) {
          return;
        }
        final currentItem = _mountedAyahItems[refKey];
        final currentViewport = _viewportBoxFor(_scrollController);
        if (currentItem == null ||
            currentViewport == null ||
            !_isBoxActuallyVisible(
              currentItem.context,
              currentViewport,
              minVisiblePx: 48.0,
              minFraction: 0.25,
            )) {
          return;
        }
        _sessionAyahsViewed.add(refKey);
        if (pageNumber != null && pageNumber >= 1 && pageNumber <= 604) {
          _sessionPagesViewed.add(pageNumber);
        }
      });
    }
  }

  Future<void> _setWakelock(bool enabled) async {
    if (_wakelockActive == enabled) {
      return;
    }
    _wakelockActive = enabled;
    try {
      final callback = widget.onWakelockChanged;
      if (callback != null) {
        await callback(enabled);
      } else if (enabled) {
        await WakelockPlus.enable();
      } else {
        await WakelockPlus.disable();
      }
    } catch (_) {
      // يتجاهل خطأ المنصة غير المدعومة أو غياب القناة في الاختبارات دون انهيار.
    }
  }

  Future<void> _flushReadingStats({bool restartSession = false}) async {
    if (_statsFlushing) {
      return;
    }
    final start = _sessionStart;
    final now = DateTime.now();
    final elapsed =
        start != null ? now.difference(start).inSeconds.clamp(0, 86400) : 0;
    final pagesSnapshot = Set<int>.from(_sessionPagesViewed);
    final ayahsSnapshot = Set<String>.from(_sessionAyahsViewed);
    _sessionStart = restartSession ? now : null;
    if (elapsed == 0 && pagesSnapshot.isEmpty && ayahsSnapshot.isEmpty) {
      return;
    }
    _statsFlushing = true;
    final ayahCounts = <int, int>{
      for (final s in _allSurahs) s.number: s.ayahCount,
    };
    try {
      await _readingService.recordSession(
        now: now,
        elapsedSeconds: elapsed,
        pages: pagesSnapshot,
        ayahRefs: ayahsSnapshot,
        surahAyahCounts: ayahCounts,
      );
      _sessionAyahsViewed.removeAll(ayahsSnapshot);
      if (restartSession) {
        _sessionPagesViewed.clear();
        _scheduleVisibilityCheck();
      }
    } finally {
      _statsFlushing = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _isAppResumed = true;
      _setWakelock(true);
      _sessionStart ??= DateTime.now();
      _scheduleVisibilityCheck();
      final tracked = _trackedRecitationController;
      if (tracked != null) {
        tracked.setVisualTrackingEnabled(true);
        _syncRecitationHighlightFromController(allowAutoScroll: true);
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _isAppResumed = false;
      _pendingRecitationScrollRef = null;
      _trackedRecitationController?.setVisualTrackingEnabled(false);
      _cancelAllDwellTimers();
      _stopAutoScroll();
      _setWakelock(false);
      _flushReadingStats(restartSession: false);
    }
  }

  Future<void> _loadInitialState() async {
    final loaded = await Future.wait<Object>(<Future<Object>>[
      _service.loadFontScale(),
      _service.loadAyahBookmarks(),
      _service.loadFavorites(),
      if (_allSurahs.isEmpty || !_metadata.isAvailable)
        _service.loadDocument()
      else
        Future<QuranDocument>.value(QuranDocument.empty),
      _readingService.loadPreferences(),
      _readingService.loadNotes(),
      _readingService.loadVisibleAyahMenuActions(),
    ]);
    if (!mounted) {
      return;
    }

    final savedScale = loaded[0] as double;
    final bookmarks = loaded[1] as Set<String>;
    final favSurahs = loaded[2] as Set<String>;
    final doc = loaded[3] as QuranDocument;
    final prefs = loaded[4] as QuranReadingPreferences;
    final notes = loaded[5] as Map<String, String>;
    final visibleMenuActions = loaded[6] as Set<QuranAyahMenuAction>;

    // مواءمة خلفية القراءة مع إعداد المظهر العام إن لم يختر المستخدم الخلفية الورقية.
    QuranReadingPreferences resolvedPrefs = prefs;
    final controller = widget.settingsController;
    if (controller != null && prefs.background != QuranReadingBackground.sepia) {
      resolvedPrefs = prefs.copyWith(
        background: controller.themeMode == ThemeMode.dark
            ? QuranReadingBackground.dark
            : QuranReadingBackground.light,
      );
    }

    setState(() {
      _fontScale = savedScale;
      _bookmarkedAyahs = bookmarks;
      _favoriteSurahs = favSurahs;
      _isFavorite = favSurahs.contains(_currentSurah.id);
      _prefs = resolvedPrefs;
      _ayahNotes = notes;
      _visibleAyahMenuActions = visibleMenuActions;
      final prevDocAvailable = _cachedFullDocument.isAvailable;
      if (_allSurahs.isEmpty && doc.isAvailable) {
        _allSurahs = doc.surahs;
      }
      if (!_metadata.isAvailable && doc.metadata.isAvailable) {
        _metadata = doc.metadata;
      }
      if (!prevDocAvailable && _allSurahs.isNotEmpty && _metadata.isAvailable) {
        _pageDataCache.clear();
        _cachedFullDocument = QuranDocument(
          surahs: _allSurahs,
          totalAyahs: _allSurahs.fold<int>(0, (acc, s) => acc + s.ayahCount),
          noticeLines: widget.noticeLines,
          metadata: _metadata,
        );
      }
      _prepareContinuousTarget(
        targetPage: _activeTargetPage ?? widget.initialPageNumber,
        targetAyah: _highlightedAyahNumber ?? widget.initialAyahNumber,
      );
    });

    final activeRecitation = QuranRecitationService.instance.activeController;
    if (activeRecitation != null) {
      _attachRecitationTracking(activeRecitation);
    }

    if (_isContinuousMode) {
      _scheduleEnsureContinuousTargetVisible();
    } else if (widget.initialAyahNumber != null) {
      _scheduleJumpToAyah(widget.initialAyahNumber!);
    } else if (widget.initialScrollOffset > 0 && _normalizedQuery.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) {
          return;
        }
        final maxExtent = _scrollController.position.maxScrollExtent;
        final target = widget.initialScrollOffset.clamp(0.0, maxExtent);
        _scrollController.jumpTo(target);
      });
    }

    final startAyah = widget.initialAyahNumber ?? 1;
    _lastSavedOffset = widget.initialScrollOffset;
    _hasSavedLastRead = true;
    await _service.saveLastRead(_currentSurah.id, widget.initialScrollOffset);
    await _service.saveLastReadAyah(_currentSurah.number, startAyah);
    if (startAyah > 1 || widget.initialScrollOffset > 0) {
      await _service.saveSurahPosition(
        _currentSurah.number,
        startAyah,
        widget.initialScrollOffset,
      );
    }
  }

  bool get _isContinuousMode =>
      _prefs.mode == QuranReadingMode.continuousPages &&
      _metadata.hasPages &&
      _cachedFullDocument.isAvailable;

  ScrollController get _activeScrollController =>
      _isContinuousMode ? _pageScrollController : _scrollController;

  void _prepareContinuousTarget({
    int? targetPage,
    int? targetAyah,
    bool reanchorController = false,
  }) {
    if (!_metadata.hasPages) {
      return;
    }
    final effectiveAyah = targetAyah ?? 1;
    final surahFirstPage = _metadata.pageForAyah(_currentSurah.number, 1);
    final resolvedPage = targetPage ??
        _metadata.pageForAyah(_currentSurah.number, effectiveAyah) ??
        1;
    final pageIndex =
        _metadata.pageStarts.indexWhere((p) => p.number == resolvedPage);
    final nextAnchorIndex = pageIndex >= 0 ? pageIndex : 0;
    final shouldAlignHeading =
        effectiveAyah <= 1 && (targetPage == null || targetPage == surahFirstPage);
    final nextTargetSurah = shouldAlignHeading ? _currentSurah.number : null;

    final anchorChanged = nextAnchorIndex != _anchorPageIndex;
    _activeTargetPage = resolvedPage;
    _anchorPageIndex = nextAnchorIndex;
    _targetSurahNumber = nextTargetSurah;
    if (reanchorController && (anchorChanged || shouldAlignHeading)) {
      _continuousViewEpoch += 1;
      _centerSliverKey = GlobalKey();
      _targetSurahHeadingKey = GlobalKey();
      _lastPageTrackerOffset = 0.0;
      final oldController = _pageScrollController;
      oldController.removeListener(_onPageScroll);
      _pageScrollController = ScrollController()..addListener(_onPageScroll);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        oldController.dispose();
      });
    }
  }

  void _cancelPageJump() {
    _isJumpingToTargetPage = false;
    _pageJumpAttempts = 0;
  }

  void _scheduleEnsureContinuousTargetVisible() {
    if (_targetSurahNumber == null) {
      _cancelPageJump();
      _scheduleVisibilityCheck();
      return;
    }
    _isJumpingToTargetPage = true;
    _pageJumpAttempts = 0;
    _attemptEnsureContinuousTargetVisible();
  }

  void _attemptEnsureContinuousTargetVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isJumpingToTargetPage || !_pageScrollController.hasClients) {
        _cancelPageJump();
        return;
      }
      final headingContext = _targetSurahHeadingKey.currentContext;
      if (headingContext != null) {
        Scrollable.ensureVisible(
          headingContext,
          alignment: 0.0,
          duration: Duration.zero,
        );
        _cancelPageJump();
        _scheduleVisibilityCheck();
        return;
      }
      if (_pageJumpAttempts >= 4) {
        _cancelPageJump();
        _scheduleVisibilityCheck();
        return;
      }
      _pageJumpAttempts += 1;
      _attemptEnsureContinuousTargetVisible();
    });
  }

  void _scheduleJumpToAyah(int ayahNumber) {
    final targetIndex =
        _visibleAyahs.indexWhere((a) => a.ayahNumber == ayahNumber);
    if (targetIndex < 0) {
      return;
    }
    _jumpAttempts = 0;
    _attemptEnsureAyahVisible(targetIndex);
  }

  void _attemptEnsureAyahVisible(int targetIndex) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) {
        return;
      }
      final keyContext = _targetAyahKey?.currentContext;
      if (keyContext != null) {
        Scrollable.ensureVisible(
          keyContext,
          alignment: 0.08,
          duration: const Duration(milliseconds: 220),
        );
        return;
      }
      if (_jumpAttempts >= 4) {
        return;
      }
      _jumpAttempts += 1;
      final maxExtent = _scrollController.position.maxScrollExtent;
      final total = _visibleAyahs.length;
      final ratioEstimate =
          total > 1 ? (targetIndex / total) * maxExtent : 0.0;
      final estimate = (_jumpAttempts == 1
              ? targetIndex * _estimatedAyahExtent * _fontScale
              : ratioEstimate)
          .clamp(0.0, maxExtent);
      _scrollController.jumpTo(estimate);
      _attemptEnsureAyahVisible(targetIndex);
    });
  }

  int _estimateVisibleAyahFromOffset(double offset) {
    if (_visibleAyahs.isEmpty) {
      return 1;
    }
    if (!_scrollController.hasClients) {
      return _visibleAyahs.first.ayahNumber;
    }
    final maxExtent = _scrollController.position.maxScrollExtent;
    if (maxExtent <= 0 || offset <= 0) {
      return _visibleAyahs.first.ayahNumber;
    }
    final fraction = (offset / maxExtent).clamp(0.0, 1.0);
    final idx = (fraction * (_visibleAyahs.length - 1))
        .round()
        .clamp(0, _visibleAyahs.length - 1);
    return _visibleAyahs[idx].ayahNumber;
  }

  void _saveOffsetIfNeeded(double offset, {double minDelta = 1.0}) {
    if (_normalizedQuery.isNotEmpty) {
      return;
    }
    if (_hasSavedLastRead && (offset - _lastSavedOffset).abs() < minDelta) {
      return;
    }
    final ayahNum = _estimateVisibleAyahFromOffset(offset);
    _lastSavedOffset = offset;
    _hasSavedLastRead = true;
    _service.saveLastRead(_currentSurah.id, offset);
    _service.saveLastReadAyah(_currentSurah.number, ayahNum);
    _service.saveSurahPosition(_currentSurah.number, ayahNum, offset);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) {
      return;
    }
    _scheduleVisibilityCheck();
    if (_normalizedQuery.isNotEmpty) {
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

  void _onPageScroll() {
    if (!_pageScrollController.hasClients || _metadata.pageStarts.isEmpty) {
      return;
    }
    _scheduleVisibilityCheck();
    if (_isJumpingToTargetPage) {
      return;
    }
    final currentOffset = _pageScrollController.offset;
    if ((currentOffset - _lastPageTrackerOffset).abs() < 48.0) {
      return;
    }
    _lastPageTrackerOffset = currentOffset;
    final viewportBox = _viewportBoxFor(_pageScrollController);
    if (viewportBox == null || _mountedPageItems.isEmpty) {
      return;
    }
    int? topPage;
    double bestScore = double.infinity;
    final viewportHeight = viewportBox.size.height;
    for (final entry in _mountedPageItems.entries) {
      final renderObj = entry.value.context.findRenderObject();
      if (renderObj is! RenderBox || !renderObj.attached || !renderObj.hasSize) {
        continue;
      }
      final top = renderObj.localToGlobal(Offset.zero, ancestor: viewportBox).dy;
      final bottom = top + renderObj.size.height;
      if (bottom <= 0) {
        continue;
      }
      final score = top <= 0 ? -top : top + viewportHeight;
      if (score < bestScore) {
        bestScore = score;
        topPage = entry.key;
      }
    }
    if (topPage != null) {
      _activeTargetPage = topPage;
    }
  }

  void _startAutoScroll() {
    _autoScrollTimer?.cancel();
    if (!mounted) {
      return;
    }
    setState(() {
      _autoScrollActive = true;
      _autoScrollBarVisible = true;
    });
    _autoScrollTimer = Timer.periodic(_autoScrollTick, (_) {
      if (!mounted) {
        _stopAutoScroll(updateState: false, hideBar: true);
        return;
      }
      final controller = _activeScrollController;
      if (!controller.hasClients) {
        return;
      }
      final maxExtent = controller.position.maxScrollExtent;
      final step =
          _prefs.autoScrollSpeed * (_autoScrollTick.inMilliseconds / 1000.0);
      final next = controller.offset + step;
      if (next >= maxExtent) {
        controller.jumpTo(maxExtent);
        _stopAutoScroll();
        return;
      }
      controller.jumpTo(next);
    });
  }

  void _stopAutoScroll({bool updateState = true, bool hideBar = false}) {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
    if (updateState && mounted && (_autoScrollActive || (hideBar && _autoScrollBarVisible))) {
      setState(() {
        _autoScrollActive = false;
        if (hideBar) {
          _autoScrollBarVisible = false;
        }
      });
    } else {
      _autoScrollActive = false;
      if (hideBar) {
        _autoScrollBarVisible = false;
      }
    }
  }

  void _toggleAutoScroll() {
    if (_autoScrollActive) {
      _stopAutoScroll();
    } else {
      _startAutoScroll();
    }
  }

  Future<void> _updatePreferences(QuranReadingPreferences next) async {
    final prevMode = _prefs.mode;
    final enteringContinuous = next.mode != prevMode &&
        next.mode == QuranReadingMode.continuousPages &&
        _metadata.hasPages &&
        _cachedFullDocument.isAvailable;
    setState(() {
      _prefs = next;
      if (enteringContinuous) {
        _prepareContinuousTarget(
          targetAyah: _highlightedAyahNumber ?? widget.initialAyahNumber,
        );
      }
    });
    await _readingService.savePreferences(next);
    if (next.mode != prevMode) {
      _stopAutoScroll();
      if (enteringContinuous) {
        _scheduleEnsureContinuousTargetVisible();
      }
    }
  }

  void _recomputeVisibleAyahs() {
    if (_normalizedQuery.isEmpty) {
      _visibleAyahs = _currentSurah.ayahs;
      return;
    }
    final filtered = <QuranAyah>[];
    for (int i = 0; i < _currentSurah.ayahs.length; i++) {
      if (_currentSurah.matchesAyahAt(i, _normalizedQuery, _imlaeiQuery)) {
        filtered.add(_currentSurah.ayahs[i]);
      }
    }
    _visibleAyahs = filtered;
  }

  void _onSearchChanged(String raw) {
    _cancelAllDwellTimers();
    setState(() {
      _normalizedQuery = ArabicNormalizer.normalizeQuranSkeleton(raw);
      _imlaeiQuery = ArabicNormalizer.normalizeQuranImlaei(raw);
      _recomputeVisibleAyahs();
    });
    _scheduleVisibilityCheck();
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

  Future<void> _copyText(String text, {String? message}) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: AppDurations.snackBar,
          content: Text(message ?? context.l10n.readerCopied),
        ),
      );
  }

  QuranSurah _surahForAyah(QuranAyah ayah) {
    if (ayah.surahNumber == _currentSurah.number) {
      return _currentSurah;
    }
    return _cachedFullDocument.findByNumber(ayah.surahNumber) ?? _currentSurah;
  }

  String _surahNameForNumber(int surahNumber) {
    if (surahNumber == _currentSurah.number) {
      return _currentSurah.name;
    }
    return _cachedFullDocument.findByNumber(surahNumber)?.name ??
        QuranSurahNames.nameFor(surahNumber);
  }

  Future<void> _copyAyahWithRef(QuranAyah ayah) {
    return _copyText(
      QuranService.formatAyahForShare(_surahForAyah(ayah), ayah),
      message: context.l10n.quranAyahCopiedWithRef,
    );
  }

  Future<void> _shareAyahWithRef(QuranAyah ayah) async {
    final text = QuranService.formatAyahForShare(_surahForAyah(ayah), ayah);
    try {
      final customShare = widget.onShareAyah;
      if (customShare != null) {
        await customShare(text);
      } else {
        await SharePlus.instance.share(ShareParams(text: text));
      }
    } catch (_) {
      if (!mounted) {
        return;
      }
      await _copyText(
        text,
        message: context.l10n.quranAyahReadyToShare,
      );
    }
  }

  void _toggleAyahSelection(QuranAyah ayah) {
    final next = Set<String>.from(_selectedAyahRefs.value);
    if (!next.remove(ayah.refKey)) {
      next.add(ayah.refKey);
    }
    _selectedAyahRefs.value = Set<String>.unmodifiable(next);
  }

  void _clearAyahSelection() {
    if (_selectedAyahRefs.value.isNotEmpty) {
      _selectedAyahRefs.value = const <String>{};
    }
  }

  List<QuranAyah> _resolveSelectedAyahs() {
    final refs = _selectedAyahRefs.value;
    if (refs.isEmpty) {
      return const <QuranAyah>[];
    }
    final resolved = <QuranAyah>[];
    for (final refKey in refs) {
      final parsed = QuranAyahRef.parse(refKey);
      if (parsed == null) {
        continue;
      }
      final surah = parsed.surahNumber == _currentSurah.number
          ? _currentSurah
          : _cachedFullDocument.findByNumber(parsed.surahNumber);
      if (surah == null) {
        continue;
      }
      final ayah = surah.ayahByNumber(parsed.ayahNumber);
      if (ayah != null) {
        resolved.add(ayah);
      }
    }
    return resolved;
  }

  Future<void> _copySelectedAyahs() async {
    final selected = _resolveSelectedAyahs();
    if (selected.isEmpty) {
      return;
    }
    final formatted = QuranService.formatMultipleAyahsForShare(
      selected,
      _surahNameForNumber,
    );
    await _copyText(formatted, message: context.l10n.quranAyahCopiedWithRef);
    _clearAyahSelection();
  }

  Future<void> _shareSelectedAyahs() async {
    final selected = _resolveSelectedAyahs();
    if (selected.isEmpty) {
      return;
    }
    final text = QuranService.formatMultipleAyahsForShare(
      selected,
      _surahNameForNumber,
    );
    try {
      final customShare = widget.onShareAyah;
      if (customShare != null) {
        await customShare(text);
      } else {
        await SharePlus.instance.share(ShareParams(text: text));
      }
    } catch (_) {
      if (!mounted) {
        return;
      }
      await _copyText(text, message: context.l10n.quranAyahReadyToShare);
    }
    _clearAyahSelection();
  }

  Future<void> _openAssignFolderForAyah(QuranAyah ayah) async {
    final folders = await _service.loadFavoriteFolders();
    if (!mounted) {
      return;
    }
    await showQuranAssignFolderDialog(
      context: context,
      service: _service,
      initialFolders: folders,
      itemKey: ayah.refKey,
    );
  }

  String _ayahMenuActionLabel(
    AppStrings l10n,
    QuranAyahMenuAction action, {
    required bool isBookmarked,
  }) {
    return switch (action) {
      QuranAyahMenuAction.copy => l10n.quranCopyAyah,
      QuranAyahMenuAction.share => l10n.quranShareAyah,
      QuranAyahMenuAction.multiSelect => l10n.quranAyahMenuSelectMultiple,
      QuranAyahMenuAction.bookmark => isBookmarked
          ? l10n.quranAyahMenuRemoveBookmark
          : l10n.quranBookmarkAyah,
      QuranAyahMenuAction.folder => l10n.quranFolderAssign,
      QuranAyahMenuAction.note => l10n.quranPersonalNote,
    };
  }

  IconData _ayahMenuActionIcon(
    QuranAyahMenuAction action, {
    required bool isBookmarked,
    required bool hasNote,
  }) {
    return switch (action) {
      QuranAyahMenuAction.copy => Icons.copy_rounded,
      QuranAyahMenuAction.share => Icons.share_rounded,
      QuranAyahMenuAction.multiSelect => Icons.checklist_rounded,
      QuranAyahMenuAction.bookmark => isBookmarked
          ? Icons.bookmark_added_rounded
          : Icons.bookmark_add_outlined,
      QuranAyahMenuAction.folder => Icons.folder_outlined,
      QuranAyahMenuAction.note =>
        hasNote ? Icons.sticky_note_2_rounded : Icons.note_alt_outlined,
    };
  }

  void _runAyahMenuAction(QuranAyahMenuAction action, QuranAyah ayah) {
    switch (action) {
      case QuranAyahMenuAction.copy:
        unawaited(_copyAyahWithRef(ayah));
      case QuranAyahMenuAction.share:
        unawaited(_shareAyahWithRef(ayah));
      case QuranAyahMenuAction.multiSelect:
        _toggleAyahSelection(ayah);
      case QuranAyahMenuAction.bookmark:
        unawaited(_toggleAyahBookmark(ayah));
      case QuranAyahMenuAction.folder:
        unawaited(_openAssignFolderForAyah(ayah));
      case QuranAyahMenuAction.note:
        unawaited(_editAyahNote(ayah));
    }
  }

  Future<void> _showCustomizeAyahMenuDialog() async {
    final l10n = context.l10n;
    final selected = Set<QuranAyahMenuAction>.from(_visibleAyahMenuActions);
    String? hint;
    final result = await showDialog<Set<QuranAyahMenuAction>>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: Text(l10n.quranAyahMenuCustomizeTitle),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final action in QuranAyahMenuAction.values)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: selected.contains(action),
                        secondary: Icon(
                          _ayahMenuActionIcon(
                            action,
                            isBookmarked: false,
                            hasNote: false,
                          ),
                        ),
                        title: Text(
                          _ayahMenuActionLabel(
                            l10n,
                            action,
                            isBookmarked: false,
                          ),
                        ),
                        onChanged: (checked) {
                          setDialogState(() {
                            if (checked == true) {
                              selected.add(action);
                              hint = null;
                            } else if (selected.length > 1) {
                              selected.remove(action);
                              hint = null;
                            } else {
                              hint = l10n.quranAyahMenuKeepOneHint;
                            }
                          });
                        },
                      ),
                    if (hint != null)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs),
                        child: Text(
                          hint!,
                          style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                                color: Theme.of(ctx).colorScheme.error,
                              ),
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(l10n.tasbeehCancel),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.of(dialogContext).pop(selected),
                  child: Text(l10n.tasbeehSave),
                ),
              ],
            );
          },
        );
      },
    );
    if (result == null || result.isEmpty || !mounted) {
      return;
    }
    setState(() => _visibleAyahMenuActions = Set<QuranAyahMenuAction>.from(result));
    await _readingService.saveVisibleAyahMenuActions(result);
  }

  /// قائمة سفلية كسولة تُبنى فقط عند الضغط المطول على الآية وتعرض الخيارات المفعلة فقط.
  Future<void> _showAyahActionSheet(QuranAyah ayah) async {
    final readerTheme = _resolveReaderTheme();
    final palette = readerTheme.extension<AppPalette>() ?? AppTheme.light().extension<AppPalette>()!;
    final l10n = context.l10n;
    final surahName = _surahNameForNumber(ayah.surahNumber);
    final previewText = QuranService.splitLeadingBasmala(
      ayah.surahNumber,
      ayah.ayahNumber,
      ayah.text,
    ).text;
    final isBookmarked = _bookmarkedAyahs.contains(ayah.refKey);
    final hasNote = (_ayahNotes[ayah.refKey] ?? '').isNotEmpty;
    final activeActions = QuranAyahMenuAction.values
        .where(_visibleAyahMenuActions.contains)
        .toList(growable: false);

    final selectedAction = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.lg)),
      ),
      builder: (sheetContext) {
        return Theme(
          data: readerTheme,
          child: SafeArea(
            child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: AppSpacing.md),
                    decoration: BoxDecoration(
                      color: palette.border,
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                    ),
                  ),
                ),
                Text(
                  '$surahName ﴿${QuranService.toArabicDigits(ayah.ayahNumber)}﴾',
                  textDirection: TextDirection.rtl,
                  style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                        color: palette.primary,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  previewText,
                  textDirection: TextDirection.rtl,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(sheetContext).textTheme.bodyLarge?.copyWith(
                        fontFamily: QuranService.quranFontFamily,
                        fontSize: 18,
                        height: 1.9,
                        color: palette.textPrimary,
                      ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Divider(color: palette.border, height: 1),
                const SizedBox(height: AppSpacing.xs),
                for (final action in activeActions)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      _ayahMenuActionIcon(
                        action,
                        isBookmarked: isBookmarked,
                        hasNote: hasNote,
                      ),
                      color: (action == QuranAyahMenuAction.bookmark &&
                                  isBookmarked) ||
                              (action == QuranAyahMenuAction.note && hasNote)
                          ? palette.accent
                          : palette.primary,
                    ),
                    title: Text(
                      _ayahMenuActionLabel(
                        l10n,
                        action,
                        isBookmarked: isBookmarked,
                      ),
                      style: Theme.of(sheetContext)
                          .textTheme
                          .bodyLarge
                          ?.copyWith(color: palette.textPrimary),
                    ),
                    onTap: () => Navigator.of(sheetContext).pop(action.name),
                  ),
                Divider(color: palette.border, height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.tune_rounded,
                    color: palette.textSecondary,
                  ),
                  title: Text(
                    l10n.quranAyahMenuCustomize,
                    style: Theme.of(sheetContext)
                        .textTheme
                        .bodyLarge
                        ?.copyWith(color: palette.textSecondary),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop('_customize'),
                ),
              ],
            ),
          ),
          ),
        );
      },
    );

    if (selectedAction == null || !mounted) {
      return;
    }
    if (selectedAction == '_customize') {
      await _showCustomizeAyahMenuDialog();
      return;
    }
    for (final action in QuranAyahMenuAction.values) {
      if (action.name == selectedAction) {
        _runAyahMenuAction(action, ayah);
        break;
      }
    }
  }

  Future<void> _shareAyahAsImage(QuranAyah ayah) async {
    final isSepia = _prefs.background == QuranReadingBackground.sepia;
    final isDark = !isSepia &&
        (_prefs.background == QuranReadingBackground.dark ||
            Theme.of(context).brightness == Brightness.dark);
    try {
      final customShareImage = widget.onShareAyahImage;
      if (customShareImage != null) {
        final bytes = await QuranAyahImageService.renderAyahPng(
          surah: _currentSurah,
          ayah: ayah,
          isDark: isDark,
          isSepia: isSepia,
        );
        await customShareImage(
          bytes,
          QuranAyahImageService.fileNameFor(_currentSurah, ayah),
        );
      } else {
        await QuranAyahImageService.shareAyahImage(
          surah: _currentSurah,
          ayah: ayah,
          isDark: isDark,
          isSepia: isSepia,
        );
      }
    } catch (_) {
      if (!mounted) {
        return;
      }
      await _copyText(
        QuranService.formatAyahForShare(_currentSurah, ayah),
        message: context.l10n.quranAyahReadyToShare,
      );
    }
  }

  Future<void> _editAyahNote(QuranAyah ayah) async {
    final l10n = context.l10n;
    final refKey = ayah.refKey;
    final existing = _ayahNotes[refKey] ?? '';
    String draft = existing;

    final result = await showDialog<String?>(
      context: context,
      builder: (dialogContext) {
        final surahName = _cachedFullDocument.findByNumber(ayah.surahNumber)?.name ??
            _currentSurah.name;
        return AlertDialog(
          title: Text(
            '${l10n.quranPersonalNote} ($surahName: ${ayah.ayahNumber})',
          ),
          content: TextFormField(
            initialValue: existing,
            autofocus: true,
            minLines: 2,
            maxLines: 5,
            onChanged: (value) => draft = value,
            decoration: InputDecoration(
              hintText: l10n.quranNoteHint,
              border: const OutlineInputBorder(),
            ),
          ),
          actions: [
            if (existing.isNotEmpty)
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(''),
                child: Text(l10n.quranDeleteNote),
              ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(null),
              child: Text(l10n.tasbeehCancel),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(draft),
              child: Text(l10n.tasbeehSave),
            ),
          ],
        );
      },
    );

    if (result == null || !mounted) {
      return;
    }
    final updated = await _readingService.saveNote(refKey, result);
    if (!mounted) {
      return;
    }
    setState(() => _ayahNotes = updated);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: AppDurations.snackBar,
          content: Text(
            result.trim().isEmpty ? l10n.quranNoteDeleted : l10n.quranNoteSaved,
          ),
        ),
      );
  }

  Future<void> _copySurah() async {
    await _copyText(QuranService.formatSurahForShare(_currentSurah));
  }

  Future<void> _showJumpToAyahDialog() async {
    final l10n = context.l10n;
    final maxAyah = _currentSurah.ayahCount;
    if (maxAyah < 1) {
      return;
    }
    String rawInput = '';
    String? errorText;

    final target = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            void submit() {
              final parsed = QuranService.parseArabicOrAsciiInt(rawInput);
              if (parsed == null || parsed < 1 || parsed > maxAyah) {
                setDialogState(() {
                  errorText = l10n.quranInvalidAyah;
                });
                return;
              }
              Navigator.of(dialogContext).pop(parsed);
            }

            return AlertDialog(
              title: Text(l10n.quranJumpToAyah),
              content: TextField(
                autofocus: true,
                keyboardType: TextInputType.number,
                onChanged: (value) {
                  rawInput = value;
                  if (errorText != null) {
                    setDialogState(() => errorText = null);
                  }
                },
                onSubmitted: (_) => submit(),
                decoration: InputDecoration(
                  hintText: '1 - $maxAyah',
                  errorText: errorText,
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
    _searchController.clear();
    final targetPage = _metadata.pageForAyah(_currentSurah.number, target);
    setState(() {
      _normalizedQuery = '';
      _imlaeiQuery = '';
      _recomputeVisibleAyahs();
      _highlightedAyahNumber = target;
      _activeTargetPage = targetPage;
      _targetAyahKey = GlobalKey();
      if (_isContinuousMode) {
        _prepareContinuousTarget(
          targetPage: targetPage,
          targetAyah: target,
          reanchorController: true,
        );
      }
    });
    _scheduleVisibilityCheck();
    await _service.saveLastReadAyah(_currentSurah.number, target);
    await _service.saveSurahPosition(
      _currentSurah.number,
      target,
      _scrollController.hasClients ? _scrollController.offset : 0.0,
    );
    if (_isContinuousMode) {
      _scheduleEnsureContinuousTargetVisible();
    } else {
      _scheduleJumpToAyah(target);
    }
  }

  Future<void> _selectBackground(QuranReadingBackground bg) async {
    final controller = widget.settingsController;
    if (controller != null && bg != QuranReadingBackground.sepia) {
      await controller.setThemeMode(
        bg == QuranReadingBackground.dark ? ThemeMode.dark : ThemeMode.light,
      );
      if (!mounted) {
        return;
      }
      setState(() => _prefs = _prefs.copyWith(background: bg));
      // نُبقي المفتاح المخزن غير ورقي حتى يتبع القارئ إعداد المظهر العام دون تعارض.
      await _readingService.savePreferences(
        _prefs.copyWith(background: QuranReadingBackground.light),
      );
      return;
    }
    await _updatePreferences(_prefs.copyWith(background: bg));
  }

  Future<void> _toggleNightMode(BuildContext outerContext) async {
    final isDark = _prefs.background == QuranReadingBackground.dark ||
        (_prefs.background != QuranReadingBackground.sepia &&
            Theme.of(outerContext).brightness == Brightness.dark &&
            widget.settingsController?.themeMode != ThemeMode.light);
    await _selectBackground(
      isDark ? QuranReadingBackground.light : QuranReadingBackground.dark,
    );
  }

  Future<void> _showDisplaySettingsSheet() async {
    final l10n = context.l10n;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final canContinuous =
                _metadata.hasPages && _cachedFullDocument.isAvailable;
            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.quranDisplaySettings,
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    // وضع القراءة
                    Text(
                      l10n.quranReadingModeLabel,
                      style: Theme.of(ctx).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.sm,
                      children: [
                        ChoiceChip(
                          label: Text(l10n.quranModeAyahByAyah),
                          selected:
                              _prefs.mode == QuranReadingMode.ayahByAyah,
                          onSelected: (_) async {
                            await _updatePreferences(
                              _prefs.copyWith(mode: QuranReadingMode.ayahByAyah),
                            );
                            if (ctx.mounted) {
                              setSheetState(() {});
                            }
                          },
                        ),
                        ChoiceChip(
                          label: Text(l10n.quranModeContinuousPages),
                          selected: _prefs.mode ==
                              QuranReadingMode.continuousPages,
                          onSelected: canContinuous
                              ? (_) async {
                                  await _updatePreferences(
                                    _prefs.copyWith(
                                      mode: QuranReadingMode.continuousPages,
                                    ),
                                  );
                                  if (ctx.mounted) {
                                    setSheetState(() {});
                                  }
                                }
                              : null,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    // ألوان الخلفية
                    Text(
                      l10n.quranBackgroundLabel,
                      style: Theme.of(ctx).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.sm,
                      children: [
                        ChoiceChip(
                          label: Text(l10n.quranBgLight),
                          selected:
                              _prefs.background == QuranReadingBackground.light,
                          onSelected: (_) async {
                            await _selectBackground(
                              QuranReadingBackground.light,
                            );
                            if (ctx.mounted) {
                              setSheetState(() {});
                            }
                          },
                        ),
                        ChoiceChip(
                          label: Text(l10n.quranBgDark),
                          selected:
                              _prefs.background == QuranReadingBackground.dark,
                          onSelected: (_) async {
                            await _selectBackground(
                              QuranReadingBackground.dark,
                            );
                            if (ctx.mounted) {
                              setSheetState(() {});
                            }
                          },
                        ),
                        ChoiceChip(
                          label: Text(l10n.quranBgSepia),
                          selected:
                              _prefs.background == QuranReadingBackground.sepia,
                          onSelected: (_) async {
                            await _selectBackground(
                              QuranReadingBackground.sepia,
                            );
                            if (ctx.mounted) {
                              setSheetState(() {});
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    // تباعد الأسطر
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${l10n.quranLineSpacingLabel}: '
                            '${_prefs.lineHeight.toStringAsFixed(2)}',
                            style: Theme.of(ctx).textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      min: QuranReadingPreferences.minLineHeightPercent
                          .toDouble(),
                      max: QuranReadingPreferences.maxLineHeightPercent
                          .toDouble(),
                      divisions: 8,
                      value: _prefs.lineHeightPercent.toDouble(),
                      onChanged: (val) {
                        setState(() {
                          _prefs = _prefs.copyWith(
                            lineHeightPercent: val.round(),
                          );
                        });
                        setSheetState(() {});
                      },
                      onChangeEnd: (val) => _readingService.savePreferences(
                        _prefs.copyWith(lineHeightPercent: val.round()),
                      ),
                    ),
                    const Divider(),
                    // التمرير التلقائي
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${l10n.quranAutoScroll} '
                            '(${_prefs.autoScrollSpeed})',
                            style: Theme.of(ctx).textTheme.bodyMedium,
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            _toggleAutoScroll();
                          },
                          icon: Icon(
                            _autoScrollActive
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 18,
                          ),
                          label: Text(
                            _autoScrollActive
                                ? l10n.quranAutoScrollPause
                                : l10n.quranAutoScrollStart,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      min: QuranReadingPreferences.minAutoScrollSpeed
                          .toDouble(),
                      max: QuranReadingPreferences.maxAutoScrollSpeed
                          .toDouble(),
                      divisions: 7,
                      value: _prefs.autoScrollSpeed.toDouble(),
                      onChanged: (val) {
                        setState(() {
                          _prefs = _prefs.copyWith(
                            autoScrollSpeed: val.round(),
                          );
                        });
                        setSheetState(() {});
                      },
                      onChangeEnd: (val) => _readingService.savePreferences(
                        _prefs.copyWith(autoScrollSpeed: val.round()),
                      ),
                    ),
                    const Divider(),
                    // وضع الحفظ
                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(l10n.quranMemoMode),
                        subtitle: Text(l10n.quranMemoHideAyahs),
                        value: _memorizationMode,
                        onChanged: (enabled) {
                          setState(() {
                            _memorizationMode = enabled;
                            _revealedAyahs.clear();
                            if (!enabled) {
                              _reviewCompletedRepeats = 0;
                            }
                          });
                          setSheetState(() {});
                        },
                      ),
                    ),
                    if (_memorizationMode)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${l10n.quranMemoRepeatLabel}: $_reviewTargetRepeats',
                              style: Theme.of(ctx).textTheme.bodyMedium,
                            ),
                          ),
                          IconButton(
                            tooltip: '${l10n.quranMemoRepeatLabel} -',
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            onPressed: _reviewTargetRepeats > 1
                                ? () {
                                    setState(() => _reviewTargetRepeats -= 1);
                                    setSheetState(() {});
                                  }
                                : null,
                            icon:
                                const Icon(Icons.remove_circle_outline_rounded),
                          ),
                          IconButton(
                            tooltip: '${l10n.quranMemoRepeatLabel} +',
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            onPressed: _reviewTargetRepeats < 10
                                ? () {
                                    setState(() => _reviewTargetRepeats += 1);
                                    setSheetState(() {});
                                  }
                                : null,
                            icon: const Icon(Icons.add_circle_outline_rounded),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _toggleSurahFavorite() async {
    final l10n = context.l10n;
    final wasFavorite = _isFavorite;
    final nextValue = !wasFavorite;

    setState(() {
      _isFavorite = nextValue;
      if (nextValue) {
        _favoriteSurahs.add(_currentSurah.id);
      } else {
        _favoriteSurahs.remove(_currentSurah.id);
      }
    });
    final favs = await _service.loadFavorites();
    if (nextValue) {
      favs.add(_currentSurah.id);
    } else {
      favs.remove(_currentSurah.id);
    }
    await _service.saveFavorites(favs);

    if (!mounted) {
      return;
    }

    if (wasFavorite) {
      final surahId = _currentSurah.id;
      AppConfirmation.showUndoBanner(
        context,
        message: l10n.readerFavoriteRemoved,
        undoLabel: l10n.undoAction,
        onUndo: () async {
          if (mounted && _currentSurah.id == surahId) {
            setState(() {
              _isFavorite = true;
              _favoriteSurahs.add(surahId);
            });
          }
          final restored = await _service.loadFavorites();
          restored.add(surahId);
          await _service.saveFavorites(restored);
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

  Future<void> _toggleAyahBookmark(QuranAyah ayah) async {
    final l10n = context.l10n;
    final ref = ayah.refKey;
    final wasBookmarked = _bookmarkedAyahs.contains(ref);

    setState(() {
      if (wasBookmarked) {
        _bookmarkedAyahs.remove(ref);
      } else {
        _bookmarkedAyahs.add(ref);
      }
    });
    await _service.saveAyahBookmarks(_bookmarkedAyahs);

    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: AppDurations.snackBar,
          content: Text(
            wasBookmarked
                ? l10n.quranBookmarkRemoved
                : l10n.quranBookmarkAdded,
          ),
        ),
      );
  }

  QuranSurah? _adjacentSurah(int delta) {
    if (_allSurahs.isEmpty) {
      return null;
    }
    final targetNumber = _currentSurah.number + delta;
    if (targetNumber < 1 || targetNumber > 114) {
      return null;
    }
    for (final s in _allSurahs) {
      if (s.number == targetNumber) {
        return s;
      }
    }
    return null;
  }

  void _toggleRevealAyah(QuranAyah ayah) {
    setState(() {
      if (!_revealedAyahs.remove(ayah.refKey)) {
        _revealedAyahs.add(ayah.refKey);
      }
    });
  }

  void _revealAllCurrentAyahs() {
    setState(() {
      for (final a in _currentSurah.ayahs) {
        _revealedAyahs.add(a.refKey);
      }
    });
  }

  bool get _allCurrentSurahAyahsRevealed =>
      _currentSurah.ayahs.every((a) => _revealedAyahs.contains(a.refKey));

  void _hideAllCurrentAyahs() {
    setState(() => _revealedAyahs.clear());
  }

  void _completeMemorizationRound() {
    final l10n = context.l10n;
    final nextCount = _reviewCompletedRepeats + 1;
    setState(() {
      _reviewCompletedRepeats = nextCount;
      _revealedAyahs.clear();
    });
    if (nextCount >= _reviewTargetRepeats && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: AppDurations.snackBar,
            content: Text(l10n.quranMemoRoundDone),
          ),
        );
    }
  }

  Future<void> _switchToSurah(
    QuranSurah next, {
    bool fromRecitation = false,
  }) async {
    _stopAutoScroll();
    _saveOffsetTimer?.cancel();
    if (_scrollController.hasClients) {
      _saveOffsetIfNeeded(_scrollController.offset);
    }
    _searchController.clear();
    final savedNext = await _service.loadSurahPosition(next.number);
    if (!mounted) {
      return;
    }
    final restoredAyah = savedNext?.ayahNumber;
    final restoredOffset = savedNext?.scrollOffset ?? 0.0;
    final nextPage = _metadata.pageForAyah(next.number, restoredAyah ?? 1);
    setState(() {
      _currentSurah = next;
      _isFavorite = _favoriteSurahs.contains(next.id);
      _normalizedQuery = '';
      _imlaeiQuery = '';
      _highlightedAyahNumber = restoredAyah;
      _activeTargetPage = nextPage;
      _targetAyahKey = restoredAyah != null ? GlobalKey() : null;
      _revealedAyahs.clear();
      _reviewCompletedRepeats = 0;
      _clearAyahSelection();
      _recomputeVisibleAyahs();
      _lastSavedOffset = restoredOffset;
      _hasSavedLastRead = true;
      if (_isContinuousMode) {
        _prepareContinuousTarget(
          targetPage: nextPage,
          targetAyah: restoredAyah,
          reanchorController: true,
        );
      }
    });
    _cancelAllDwellTimers();
    _scheduleVisibilityCheck();
    if (_isContinuousMode) {
      _scheduleEnsureContinuousTargetVisible();
    } else if (restoredAyah != null && restoredAyah > 1) {
      _scheduleJumpToAyah(restoredAyah);
    } else if (_scrollController.hasClients) {
      final maxExtent = _scrollController.position.maxScrollExtent;
      _scrollController.jumpTo(restoredOffset.clamp(0.0, maxExtent));
    }
    final activeController =
        _recitationController ?? QuranRecitationService.instance.activeController;
    if (activeController != null && !fromRecitation && !activeController.isActive) {
      unawaited(
        activeController.switchSurah(
          next.number,
          surahName: next.name,
        ),
      );
    }
    await _service.saveLastRead(next.id, restoredOffset);
    await _service.saveLastReadAyah(next.number, restoredAyah ?? 1);
  }

  Future<String?> _onRecitationChangeSurah(int targetNumber) async {
    for (final s in _allSurahs) {
      if (s.number == targetNumber) {
        await _switchToSurah(s, fromRecitation: true);
        return s.name;
      }
    }
    return null;
  }

  void _attachRecitationTracking(QuranRecitationController controller) {
    if (_trackedRecitationController == controller) {
      controller.setVisualTrackingEnabled(_isAppResumed);
      _syncRecitationHighlightFromController(allowAutoScroll: true);
      return;
    }
    _trackedRecitationController?.activeAyahRefNotifier
        .removeListener(_onRecitationActiveAyahChanged);
    _trackedRecitationController = controller;
    controller.activeAyahRefNotifier
        .addListener(_onRecitationActiveAyahChanged);
    controller.setVisualTrackingEnabled(_isAppResumed);
    _syncRecitationHighlightFromController(allowAutoScroll: true);
  }

  void _detachRecitationTracking() {
    final prev = _trackedRecitationController;
    if (prev != null) {
      prev.activeAyahRefNotifier.removeListener(_onRecitationActiveAyahChanged);
      prev.setVisualTrackingEnabled(false);
    }
    _trackedRecitationController = null;
    _pendingRecitationScrollRef = null;
    _recitationAutoScrollResumeTimer?.cancel();
    _recitationAutoScrollResumeTimer = null;
    _recitationHighlightRegistry.setActiveRef(null);
    _recitationActiveAyahNotifier.value = null;
  }

  void _onRecitationActiveAyahChanged() {
    _syncRecitationHighlightFromController(allowAutoScroll: true);
  }

  void _syncRecitationHighlightFromController({
    required bool allowAutoScroll,
  }) {
    if (!mounted) {
      return;
    }
    final nextRef = _isAppResumed
        ? _trackedRecitationController?.activeAyahRef
        : null;
    _recitationHighlightRegistry.setActiveRef(nextRef);
    if (_recitationActiveAyahNotifier.value != nextRef) {
      _recitationActiveAyahNotifier.value = nextRef;
    }
    if (allowAutoScroll &&
        nextRef != null &&
        _isAppResumed &&
        !_recitationAutoScrollPaused &&
        !_isUserDraggingScroll &&
        _normalizedQuery.isEmpty) {
      _scrollToRecitationAyah(nextRef);
    }
  }

  void _pauseRecitationAutoScroll() {
    _recitationAutoScrollPaused = true;
    _pendingRecitationScrollRef = null;
    _scheduleRecitationAutoScrollResume();
  }

  void _scheduleRecitationAutoScrollResume() {
    _recitationAutoScrollResumeTimer?.cancel();
    _recitationAutoScrollResumeTimer = Timer(
      _recitationAutoScrollResumeDelay,
      () {
        if (!mounted || _isUserDraggingScroll) {
          return;
        }
        _recitationAutoScrollPaused = false;
        final activeRef = _trackedRecitationController?.activeAyahRef;
        if (activeRef != null && _isAppResumed && _normalizedQuery.isEmpty) {
          _scrollToRecitationAyah(activeRef);
        }
      },
    );
  }

  void _scrollToRecitationAyah(String refKey) {
    final parsed = QuranAyahRef.parse(refKey);
    if (parsed == null) {
      return;
    }
    if (_isContinuousMode) {
      final pageNum = _metadata.pageForAyah(
        parsed.surahNumber,
        parsed.ayahNumber,
      );
      if (pageNum == null) {
        return;
      }
      final mountedPage = _mountedPageItems[pageNum];
      if (mountedPage != null) {
        final renderObj = mountedPage.context.findRenderObject();
        if (renderObj is RenderBox && renderObj.attached) {
          Scrollable.ensureVisible(
            mountedPage.context,
            alignment: 0.08,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          );
          return;
        }
      }
      _pendingRecitationScrollRef = refKey;
      final pages = _metadata.pageStarts;
      final idx = pages.indexWhere((p) => p.number == pageNum);
      if (idx >= 0) {
        _prepareContinuousTarget(
          targetPage: pageNum,
          targetAyah: parsed.ayahNumber,
        );
        if (mounted) {
          setState(() {
            _anchorPageIndex = idx;
            _continuousViewEpoch += 1;
          });
        }
      }
      return;
    }

    if (parsed.surahNumber != _currentSurah.number) {
      return;
    }
    _pendingRecitationScrollRef = refKey;
    _recitationScrollAttempts = 0;
    _attemptEnsureRecitationAyahVisible(parsed.ayahNumber, refKey);
  }

  void _attemptEnsureRecitationAyahVisible(int ayahNumber, String refKey) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_isAppResumed ||
          _recitationAutoScrollPaused ||
          _isUserDraggingScroll ||
          _pendingRecitationScrollRef != refKey ||
          !_scrollController.hasClients) {
        return;
      }
      final mountedItem = _mountedAyahItems[refKey];
      if (mountedItem != null) {
        final renderObj = mountedItem.context.findRenderObject();
        if (renderObj is RenderBox && renderObj.attached) {
          _pendingRecitationScrollRef = null;
          Scrollable.ensureVisible(
            mountedItem.context,
            alignment: 0.25,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          );
          return;
        }
      }
      if (_recitationScrollAttempts >= 3) {
        _pendingRecitationScrollRef = null;
        return;
      }
      final targetIndex =
          _visibleAyahs.indexWhere((a) => a.ayahNumber == ayahNumber);
      if (targetIndex < 0) {
        _pendingRecitationScrollRef = null;
        return;
      }
      _recitationScrollAttempts += 1;
      final maxExtent = _scrollController.position.maxScrollExtent;
      final total = _visibleAyahs.length;
      final ratioEstimate =
          total > 1 ? (targetIndex / total) * maxExtent : 0.0;
      final estimate = (_recitationScrollAttempts == 1
              ? targetIndex * _estimatedAyahExtent * _fontScale
              : ratioEstimate)
          .clamp(0.0, maxExtent);
      _scrollController.jumpTo(estimate);
      _attemptEnsureRecitationAyahVisible(ayahNumber, refKey);
    });
  }

  Future<QuranRecitationController> _ensureRecitationController() async {
    final existing = _recitationController;
    if (existing != null) {
      existing.attachScreenSurahSync(
        _allSurahs.isNotEmpty ? _onRecitationChangeSurah : null,
      );
      _attachRecitationTracking(existing);
      return existing;
    }

    if (widget.recitationSource != null || widget.audioEngine != null) {
      _ownsRecitationController = true;
      final local = QuranRecitationController(
        surahNumber: _currentSurah.number,
        surahName: _currentSurah.name,
        source: widget.recitationSource,
        engine: widget.audioEngine,
        onChangeSurah: _allSurahs.isNotEmpty ? _onRecitationChangeSurah : null,
      );
      _recitationController = local;
      _attachRecitationTracking(local);
      return local;
    }

    final shared = await QuranRecitationService.instance.ensureController(
      initialSurahNumber: _currentSurah.number,
      initialSurahName: _currentSurah.name,
    );
    shared.attachScreenSurahSync(
      _allSurahs.isNotEmpty ? _onRecitationChangeSurah : null,
    );
    _ownsRecitationController = false;
    _recitationController = shared;
    _attachRecitationTracking(shared);
    return shared;
  }

  Future<void> _showRecitationSheet() async {
    final controller = await _ensureRecitationController();
    if (!mounted) {
      return;
    }
    final readerTheme = _resolveReaderTheme();
    final palette = readerTheme.extension<AppPalette>() ??
        AppTheme.light().extension<AppPalette>()!;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RecitationPlayerSheet(
        controller: controller,
        palette: palette,
      ),
    );
  }

  String _formatHeaderSubtitle(AppStrings l10n) {
    final parts = <String>[
      '${_currentSurah.number}',
      '${_currentSurah.ayahCount} ${l10n.quranAyahCountLabel}',
    ];
    final rev = _metadata.revelationTypeFor(_currentSurah.number);
    if (rev == RevelationType.meccan) {
      parts.add(l10n.quranMakki);
    } else if (rev == RevelationType.medinan) {
      parts.add(l10n.quranMadani);
    }
    final range =
        _metadata.juzRangeForSurah(_currentSurah.number, _currentSurah.ayahCount);
    if (range != null) {
      parts.add(
        range.start == range.end
            ? '${l10n.quranJuzLabel} ${range.start}'
            : '${l10n.quranJuzLabel} ${range.start}–${range.end}',
      );
    }
    final pages =
        _metadata.pageRangeForSurah(_currentSurah.number, _currentSurah.ayahCount);
    if (pages != null) {
      parts.add(
        pages.start == pages.end
            ? '${l10n.quranPageLabel} ${pages.start}'
            : '${l10n.quranPageLabel} ${pages.start}–${pages.end}',
      );
    }
    return parts.join(' • ');
  }

  ThemeData _resolveReaderTheme() {
    switch (_prefs.background) {
      case QuranReadingBackground.dark:
        return AppTheme.dark();
      case QuranReadingBackground.sepia:
        final base = AppTheme.light();
        return base.copyWith(
          scaffoldBackgroundColor: _kSepiaPalette.background,
          appBarTheme: base.appBarTheme.copyWith(
            backgroundColor: _kSepiaPalette.surface,
            foregroundColor: _kSepiaPalette.textPrimary,
          ),
          extensions: const <ThemeExtension<dynamic>>[_kSepiaPalette],
        );
      case QuranReadingBackground.light:
        return AppTheme.light();
    }
  }

  @override
  void dispose() {
    _isAppResumed = false;
    _cancelPageJump();
    _cancelAllDwellTimers();
    _mountedPageItems.clear();
    _mountedAyahItems.clear();
    _pageDataCache.clear();
    WidgetsBinding.instance.removeObserver(this);
    _stopAutoScroll(updateState: false);
    _setWakelock(false);
    _flushReadingStats(restartSession: false);
    _saveOffsetTimer?.cancel();
    if (_scrollController.hasClients) {
      _saveOffsetIfNeeded(_scrollController.offset);
    }
    final activePage = _activeTargetPage;
    if (_isContinuousMode && activePage != null) {
      final pageStart = _metadata.pageStartFor(activePage);
      if (pageStart != null &&
          (pageStart.ayahNumber > 1 ||
              pageStart.surahNumber != _currentSurah.number)) {
        _service.saveSurahPosition(
          pageStart.surahNumber,
          pageStart.ayahNumber,
          0.0,
        );
      }
    }
    _detachRecitationTracking();
    _recitationController?.attachScreenSurahSync(null);
    if (_ownsRecitationController) {
      _recitationController?.dispose();
    }
    _recitationController = null;
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _pageScrollController.removeListener(_onPageScroll);
    _pageScrollController.dispose();
    _searchController.dispose();
    _selectedAyahRefs.dispose();
    _recitationActiveAyahNotifier.dispose();
    super.dispose();
  }

  ({
    List<QuranAyah> ayahs,
    List<String> ayahRefs,
    int? juzNum,
    int? hizbNum,
    bool hasObligatorySajda,
    List<({
      int? headingSurahNumber,
      String? headingName,
      String? headingBasmala,
      String? firstAyahDisplayText,
      List<QuranAyah> ayahs,
    })> segments,
  }) _getOrBuildPageData(int pageNumber) {
    final cached = _pageDataCache[pageNumber];
    if (cached != null) {
      return cached;
    }
    final pageAyahs = _cachedFullDocument.ayahsOnPage(pageNumber);
    if (pageAyahs.isEmpty) {
      const empty = (
        ayahs: <QuranAyah>[],
        ayahRefs: <String>[],
        juzNum: null,
        hizbNum: null,
        hasObligatorySajda: false,
        segments: <({
          int? headingSurahNumber,
          String? headingName,
          String? headingBasmala,
          String? firstAyahDisplayText,
          List<QuranAyah> ayahs,
        })>[],
      );
      _pageDataCache[pageNumber] = empty;
      return empty;
    }
    final juzNum = _metadata.juzForAyah(
      pageAyahs.first.surahNumber,
      pageAyahs.first.ayahNumber,
    );
    final hizbNum = _metadata
        .hizbForAyah(
          pageAyahs.first.surahNumber,
          pageAyahs.first.ayahNumber,
        )
        ?.hizb;
    final hasObligatorySajda = pageAyahs.any(
      (a) =>
          _metadata.sajdaForAyah(a.surahNumber, a.ayahNumber)?.isObligatory ??
          false,
    );
    final pageAyahRefs = pageAyahs.map((a) => a.refKey).toList(growable: false);
    final segments = <({
      int? headingSurahNumber,
      String? headingName,
      String? headingBasmala,
      String? firstAyahDisplayText,
      List<QuranAyah> ayahs,
    })>[];
    int? currentSurahNum;
    int? pendingHeadingSurah;
    String? pendingHeadingName;
    String? pendingHeadingBasmala;
    String? pendingFirstAyahDisplayText;
    final ayahBuffer = <QuranAyah>[];

    void flushSegment() {
      if (ayahBuffer.isEmpty) {
        return;
      }
      segments.add((
        headingSurahNumber: pendingHeadingSurah,
        headingName: pendingHeadingName,
        headingBasmala: pendingHeadingBasmala,
        firstAyahDisplayText: pendingFirstAyahDisplayText,
        ayahs: List<QuranAyah>.unmodifiable(ayahBuffer),
      ));
      pendingHeadingSurah = null;
      pendingHeadingName = null;
      pendingHeadingBasmala = null;
      pendingFirstAyahDisplayText = null;
      ayahBuffer.clear();
    }

    for (final ayah in pageAyahs) {
      if (currentSurahNum != ayah.surahNumber) {
        flushSegment();
        currentSurahNum = ayah.surahNumber;
        if (ayah.ayahNumber == 1) {
          pendingHeadingSurah = ayah.surahNumber;
          pendingHeadingName =
              _cachedFullDocument.findByNumber(ayah.surahNumber)?.name ??
                  QuranSurahNames.nameFor(ayah.surahNumber);
          final split = QuranService.splitLeadingBasmala(
            ayah.surahNumber,
            ayah.ayahNumber,
            ayah.text,
          );
          if (split.basmala != null) {
            pendingHeadingBasmala = split.basmala;
            pendingFirstAyahDisplayText = split.text;
          }
        }
      }
      ayahBuffer.add(ayah);
    }
    flushSegment();

    final data = (
      ayahs: List<QuranAyah>.unmodifiable(pageAyahs),
      ayahRefs: List<String>.unmodifiable(pageAyahRefs),
      juzNum: juzNum,
      hizbNum: hizbNum,
      hasObligatorySajda: hasObligatorySajda,
      segments: List<({
        int? headingSurahNumber,
        String? headingName,
        String? headingBasmala,
        String? firstAyahDisplayText,
        List<QuranAyah> ayahs,
      })>.unmodifiable(segments),
    );
    _pageDataCache[pageNumber] = data;
    return data;
  }

  Widget _buildContinuousPageCard(
    BuildContext themedContext,
    AppStrings l10n,
    AppPalette palette,
    TextStyle? ayahStyle,
    int pageNumber,
  ) {
    final data = _getOrBuildPageData(pageNumber);
    if (data.ayahs.isEmpty) {
      return const SizedBox.shrink();
    }
    final headerParts = <String>[
      '${l10n.quranPageWord} $pageNumber',
      if (data.juzNum != null) '${l10n.quranJuzLabel} ${data.juzNum}',
      if (data.hizbNum != null) '${l10n.quranHizbLabel} ${data.hizbNum}',
    ];
    final hasObligatorySajda = data.hasObligatorySajda;
    final onAyahTap = _memorizationMode ? _toggleRevealAyah : _editAyahNote;

    return _VisibilityTrackedItem<int>(
      key: ValueKey<int>(pageNumber),
      itemId: pageNumber,
      onMounted: (pageNum, ctx) => _mountPageItem(pageNum, ctx, data.ayahRefs),
      onUnmounted: _unmountPageItem,
      child: RepaintBoundary(
        child: Container(
          margin: const EdgeInsets.only(bottom: AppSpacing.md),
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(
              color: hasObligatorySajda ? palette.danger : palette.border,
              width: hasObligatorySajda ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      headerParts.join(' • '),
                      style: Theme.of(themedContext)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: palette.textSecondary),
                    ),
                  ),
                  if (hasObligatorySajda)
                    Text(
                      l10n.quranSajdaObligatory,
                      style: Theme.of(themedContext)
                          .textTheme
                          .labelSmall
                          ?.copyWith(
                            color: palette.danger,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                ],
              ),
              const Divider(height: AppSpacing.md),
              for (final segment in data.segments) ...[
                if (segment.headingSurahNumber != null &&
                    segment.headingName != null)
                  _SurahHeaderBlock(
                    key: segment.headingSurahNumber == _targetSurahNumber
                        ? _targetSurahHeadingKey
                        : ValueKey<String>(
                            'surah_heading_${segment.headingSurahNumber}',
                          ),
                    surahNumber: segment.headingSurahNumber!,
                    surahName: segment.headingName!,
                    basmala: segment.headingBasmala,
                    palette: palette,
                    ayahStyle: ayahStyle,
                  ),
                _ContinuousPageTextBlock(
                  ayahs: segment.ayahs,
                  firstAyahDisplayText: segment.firstAyahDisplayText,
                  metadata: _metadata,
                  ayahNotes: _ayahNotes,
                  palette: palette,
                  ayahStyle: ayahStyle,
                  memorizationMode: _memorizationMode,
                  revealedAyahs: _revealedAyahs,
                  selectedAyahRefsNotifier: _selectedAyahRefs,
                  activeRecitationAyahRefNotifier:
                      _recitationActiveAyahNotifier,
                  isDark: _prefs.background == QuranReadingBackground.dark,
                  onAyahTap: onAyahTap,
                  onAyahLongPress: _showAyahActionSheet,
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: Alignment.center,
                child: Text(
                  '$pageNumber',
                  style: Theme.of(themedContext)
                      .textTheme
                      .labelLarge
                      ?.copyWith(color: palette.textSecondary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContinuousPagesView(
    BuildContext themedContext,
    AppStrings l10n,
    AppPalette palette,
    TextStyle? ayahStyle,
  ) {
    final pages = _metadata.pageStarts;
    final anchor = _anchorPageIndex.clamp(0, pages.length - 1);
    final beforeCount = anchor;
    final afterCount = pages.length - anchor;

    return CustomScrollView(
      key: ValueKey<String>('continuous_${anchor}_$_continuousViewEpoch'),
      controller: _pageScrollController,
      center: _centerSliverKey,
      slivers: [
        if (beforeCount > 0)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              0,
            ),
            sliver: SliverList.builder(
              itemCount: beforeCount,
              itemBuilder: (context, index) {
                final pageStart = pages[anchor - 1 - index];
                return _buildContinuousPageCard(
                  themedContext,
                  l10n,
                  palette,
                  ayahStyle,
                  pageStart.number,
                );
              },
            ),
          ),
        SliverPadding(
          key: _centerSliverKey,
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            beforeCount == 0 ? AppSpacing.md : 0,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          sliver: SliverList.builder(
            itemCount: afterCount,
            itemBuilder: (context, index) {
              final pageStart = pages[anchor + index];
              return _buildContinuousPageCard(
                themedContext,
                l10n,
                palette,
                ayahStyle,
                pageStart.number,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMultiSelectBar(
    BuildContext themedContext,
    AppStrings l10n,
    AppPalette palette,
  ) {
    return ValueListenableBuilder<Set<String>>(
      valueListenable: _selectedAyahRefs,
      builder: (context, selectedRefs, _) {
        if (selectedRefs.isEmpty) {
          return const SizedBox.shrink();
        }
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: palette.primarySoft,
            border: Border(top: BorderSide(color: palette.primary)),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.xs,
            runSpacing: 2,
            children: [
              Text(
                '${l10n.quranSelectedAyahsLabel}: ${QuranService.toArabicDigits(selectedRefs.length)}',
                style: Theme.of(themedContext).textTheme.labelLarge?.copyWith(
                      color: palette.primary,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              Wrap(
                spacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: _copySelectedAyahs,
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: Text(l10n.quranCopySelected),
                  ),
                  TextButton.icon(
                    onPressed: _shareSelectedAyahs,
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: Text(l10n.quranShareSelected),
                  ),
                  IconButton(
                    tooltip: l10n.tasbeehCancel,
                    onPressed: _clearAyahSelection,
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAutoScrollBar(
    BuildContext themedContext,
    AppStrings l10n,
    AppPalette palette,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: _autoScrollActive
                ? l10n.quranAutoScrollPause
                : l10n.quranAutoScrollStart,
            onPressed: _toggleAutoScroll,
            icon: Icon(
              _autoScrollActive
                  ? Icons.pause_circle_rounded
                  : Icons.play_circle_rounded,
              color: palette.primary,
            ),
          ),
          Text(
            '${l10n.quranAutoScrollSpeed}: ${_prefs.autoScrollSpeed}',
            style: Theme.of(themedContext).textTheme.bodySmall,
          ),
          Expanded(
            child: Slider(
              min: QuranReadingPreferences.minAutoScrollSpeed.toDouble(),
              max: QuranReadingPreferences.maxAutoScrollSpeed.toDouble(),
              divisions: 7,
              value: _prefs.autoScrollSpeed.toDouble(),
              onChanged: (val) {
                setState(() {
                  _prefs = _prefs.copyWith(autoScrollSpeed: val.round());
                });
              },
              onChangeEnd: (val) => _readingService.savePreferences(
                _prefs.copyWith(autoScrollSpeed: val.round()),
              ),
            ),
          ),
          IconButton(
            tooltip: l10n.tasbeehCancel,
            onPressed: () => _stopAutoScroll(hideBar: true),
            icon: const Icon(Icons.close_rounded, size: 20),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final effectiveTheme = _resolveReaderTheme();
    final isDark = _prefs.background == QuranReadingBackground.dark;

    Widget buildScreen(BuildContext themedContext) {
      final l10n = themedContext.l10n;
      final palette = themedContext.palette;
      final baseBodySize =
          Theme.of(themedContext).textTheme.bodyLarge?.fontSize ?? 16.0;
      final ayahStyle = Theme.of(themedContext).textTheme.bodyLarge?.copyWith(
            fontFamily: QuranService.quranFontFamily,
            fontSize: (baseBodySize + 4.0) * _fontScale,
            height: _prefs.lineHeight,
            color: palette.textPrimary,
          );

      final visibleAyahs = _visibleAyahs;
      final prevSurah = _adjacentSurah(-1);
      final nextSurah = _adjacentSurah(1);

      return PopScope(
        canPop: true,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) {
            _stopAutoScroll(updateState: false);
            if (_scrollController.hasClients) {
              _saveOffsetIfNeeded(_scrollController.offset);
            }
          }
        },
        child: Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _currentSurah.name,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  _formatHeaderSubtitle(l10n),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(themedContext).textTheme.bodySmall?.copyWith(
                        color: palette.textSecondary,
                      ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: l10n.quranDisplaySettings,
                visualDensity: VisualDensity.compact,
                onPressed: _showDisplaySettingsSheet,
                icon: const Icon(Icons.tune_rounded),
              ),
              IconButton(
                tooltip: l10n.quranJumpToAyah,
                visualDensity: VisualDensity.compact,
                onPressed: _showJumpToAyahDialog,
                icon: const Icon(Icons.pin_outlined),
              ),
              IconButton(
                tooltip: l10n.quranNightMode,
                visualDensity: VisualDensity.compact,
                onPressed: () => _toggleNightMode(context),
                icon: Icon(
                  isDark ? Icons.light_mode_rounded : Icons.dark_mode_outlined,
                ),
              ),
              IconButton(
                tooltip: l10n.readerCopy,
                visualDensity: VisualDensity.compact,
                onPressed: _copySurah,
                icon: const Icon(Icons.copy_rounded),
              ),
              IconButton(
                tooltip: l10n.readerFavorite,
                visualDensity: VisualDensity.compact,
                onPressed: _toggleSurahFavorite,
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
                // شريط التحكم بحجم الخط والبحث داخل السورة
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
                  child: Column(
                    children: [
                      Row(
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
                              style:
                                  Theme.of(themedContext).textTheme.bodyMedium,
                            ),
                          ),
                          Semantics(
                            button: true,
                            label: l10n.quranRecitationTitle,
                            child: IconButton(
                              tooltip: l10n.quranRecitationTitle,
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              onPressed: _showRecitationSheet,
                              icon: Icon(
                                Icons.headphones_outlined,
                                color: palette.primary,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: l10n.readerZoomOut,
                            onPressed:
                                _fontScale > ReaderService.minFontScale + 0.01
                                    ? () => _changeFontScale(-_fontStep)
                                    : null,
                            icon: const Icon(
                              Icons.remove_circle_outline_rounded,
                            ),
                          ),
                          IconButton(
                            tooltip: l10n.readerZoomIn,
                            onPressed:
                                _fontScale < ReaderService.maxFontScale - 0.01
                                    ? () => _changeFontScale(_fontStep)
                                    : null,
                            icon: const Icon(Icons.add_circle_outline_rounded),
                          ),
                        ],
                      ),
                      if (!_isContinuousMode)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                          child: TextField(
                            controller: _searchController,
                            onChanged: _onSearchChanged,
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: l10n.quranAyahSearchHint,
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
                              fillColor: palette.background,
                              border: OutlineInputBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadii.sm),
                                borderSide: BorderSide(color: palette.border),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadii.sm),
                                borderSide: BorderSide(color: palette.border),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (QuranMetadata.prayerPairSurahs
                    .contains(_currentSurah.number))
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: palette.primarySoft,
                      border: Border(
                        bottom: BorderSide(color: palette.border),
                      ),
                    ),
                    child: Text(
                      l10n.quranPrayerPairNote,
                      textAlign: TextAlign.center,
                      style: Theme.of(themedContext)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: palette.textPrimary),
                    ),
                  ),
                if (_memorizationMode)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: palette.accentSoft,
                      border: Border(
                        bottom: BorderSide(color: palette.border),
                      ),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        Text(
                          '${l10n.quranMemoRepeatLabel}: $_reviewCompletedRepeats / $_reviewTargetRepeats',
                          style: Theme.of(themedContext)
                              .textTheme
                              .labelLarge
                              ?.copyWith(color: palette.accent),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed: _completeMemorizationRound,
                          child: Text(l10n.quranMemoCompleteRound),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed: _allCurrentSurahAyahsRevealed
                              ? _hideAllCurrentAyahs
                              : _revealAllCurrentAyahs,
                          child: Text(
                            _allCurrentSurahAyahsRevealed
                                ? l10n.quranMemoHideAll
                                : l10n.quranMemoRevealAll,
                          ),
                        ),
                        if (_reviewCompletedRepeats > 0)
                          IconButton(
                            tooltip: l10n.quranMemoResetRounds,
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            onPressed: () =>
                                setState(() => _reviewCompletedRepeats = 0),
                            icon: const Icon(Icons.replay_rounded, size: 20),
                          ),
                        IconButton(
                          tooltip: l10n.quranMemoExit,
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed: () => setState(() {
                            _memorizationMode = false;
                            _revealedAyahs.clear();
                            _reviewCompletedRepeats = 0;
                          }),
                          icon: const Icon(Icons.close_rounded, size: 20),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (notification) {
                      if (notification is ScrollStartNotification &&
                          notification.dragDetails != null) {
                        _isUserDraggingScroll = true;
                        _pauseRecitationAutoScroll();
                        if (_autoScrollActive) {
                          _stopAutoScroll();
                        }
                        if (_isJumpingToTargetPage) {
                          _cancelPageJump();
                        }
                      } else if (notification is ScrollEndNotification &&
                          _isUserDraggingScroll) {
                        _isUserDraggingScroll = false;
                        _scheduleRecitationAutoScrollResume();
                      }
                      return false;
                    },
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: _isContinuousMode
                            ? _buildContinuousPagesView(
                                themedContext,
                                l10n,
                                palette,
                                ayahStyle,
                              )
                            : visibleAyahs.isEmpty
                                ? ListView(
                                    padding:
                                        const EdgeInsets.all(AppSpacing.lg),
                                    children: [
                                      Padding(
                                        padding:
                                            const EdgeInsets.all(AppSpacing.xl),
                                        child: Text(
                                          l10n.readerEmptySearch,
                                          style: Theme.of(themedContext)
                                              .textTheme
                                              .bodyMedium,
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ],
                                  )
                                : Builder(
                                    builder: (listContext) {
                                      final showSurahHeader =
                                          _normalizedQuery.isEmpty &&
                                              _currentSurah.ayahs.isNotEmpty;
                                      final headerOffset =
                                          showSurahHeader ? 1 : 0;
                                      final firstSplit = showSurahHeader
                                          ? QuranService.splitLeadingBasmala(
                                              _currentSurah.number,
                                              _currentSurah
                                                  .ayahs.first.ayahNumber,
                                              _currentSurah.ayahs.first.text,
                                            )
                                          : null;
                                      return ListView.builder(
                                        controller: _scrollController,
                                        padding: const EdgeInsets.fromLTRB(
                                          AppSpacing.lg,
                                          AppSpacing.md,
                                          AppSpacing.lg,
                                          AppSpacing.xl,
                                        ),
                                        itemCount:
                                            visibleAyahs.length + headerOffset,
                                        itemBuilder: (context, rawIndex) {
                                          if (showSurahHeader &&
                                              rawIndex == 0) {
                                            return _SurahHeaderBlock(
                                              key: ValueKey<String>(
                                                'ayah_surah_heading_${_currentSurah.number}',
                                              ),
                                              surahNumber: _currentSurah.number,
                                              surahName: _currentSurah.name,
                                              basmala: firstSplit?.basmala,
                                              palette: palette,
                                              ayahStyle: ayahStyle,
                                            );
                                          }
                                          final index = rawIndex - headerOffset;
                                          final ayah = visibleAyahs[index];
                                          final displayAyahText =
                                              QuranService.splitLeadingBasmala(
                                            ayah.surahNumber,
                                            ayah.ayahNumber,
                                            ayah.text,
                                          ).text;
                                          final isTarget =
                                              _highlightedAyahNumber ==
                                                  ayah.ayahNumber;
                                      final isBookmarked =
                                          _bookmarkedAyahs.contains(ayah.refKey);
                                      final noteText = _ayahNotes[ayah.refKey];
                                      final hasNote =
                                          noteText != null && noteText.isNotEmpty;
                                      final sajda = _metadata.sajdaForAyah(
                                        ayah.surahNumber,
                                        ayah.ayahNumber,
                                      );
                                      final isObligatorySajda =
                                          sajda?.isObligatory ?? false;

                                      final juzNum = _metadata.hasJuz
                                          ? _metadata.juzForAyah(
                                              ayah.surahNumber,
                                              ayah.ayahNumber,
                                            )
                                          : null;
                                      final prevJuzNum =
                                          index > 0 && _metadata.hasJuz
                                              ? _metadata.juzForAyah(
                                                  visibleAyahs[index - 1]
                                                      .surahNumber,
                                                  visibleAyahs[index - 1]
                                                      .ayahNumber,
                                                )
                                              : null;
                                      final hizbInfo = _metadata.hasHizbs
                                          ? _metadata.hizbForAyah(
                                              ayah.surahNumber,
                                              ayah.ayahNumber,
                                            )
                                          : null;
                                      final prevHizbInfo =
                                          index > 0 && _metadata.hasHizbs
                                              ? _metadata.hizbForAyah(
                                                  visibleAyahs[index - 1]
                                                      .surahNumber,
                                                  visibleAyahs[index - 1]
                                                      .ayahNumber,
                                                )
                                              : null;
                                      final pageNum = _metadata.hasPages
                                          ? _metadata.pageForAyah(
                                              ayah.surahNumber,
                                              ayah.ayahNumber,
                                            )
                                          : null;
                                      final prevPageNum =
                                          index > 0 && _metadata.hasPages
                                              ? _metadata.pageForAyah(
                                                  visibleAyahs[index - 1]
                                                      .surahNumber,
                                                  visibleAyahs[index - 1]
                                                      .ayahNumber,
                                                )
                                              : null;

                                      final metaParts = <String>[
                                        if (juzNum != null &&
                                            (index == 0 ||
                                                juzNum != prevJuzNum))
                                          '${l10n.quranJuzLabel} $juzNum',
                                        if (hizbInfo != null &&
                                            (index == 0 ||
                                                hizbInfo.hizb !=
                                                    prevHizbInfo?.hizb))
                                          '${l10n.quranHizbLabel} ${hizbInfo.hizb}',
                                        if (pageNum != null &&
                                            (index == 0 ||
                                                pageNum != prevPageNum))
                                          '${l10n.quranPageLabel} $pageNum',
                                      ];

                                      final borderColor = isObligatorySajda
                                          ? palette.danger
                                          : isTarget
                                              ? palette.primary
                                              : palette.border;
                                      final bgColor = isObligatorySajda
                                          ? palette.danger.withAlpha(20)
                                          : isTarget
                                              ? palette.primarySoft
                                              : palette.surface;

                                      return _VisibilityTrackedItem<String>(
                                        key: ValueKey<String>(
                                          'ayah_dwell_${ayah.refKey}',
                                        ),
                                        itemId: ayah.refKey,
                                        onMounted: (refKey, ctx) =>
                                            _mountAyahItem(
                                          refKey,
                                          ctx,
                                          pageNum,
                                        ),
                                        onUnmounted: _unmountAyahItem,
                                        child: RepaintBoundary(
                                          child: _RecitationAyahHighlightCard(
                                            refKey: ayah.refKey,
                                            registry: _recitationHighlightRegistry,
                                            selectedAyahRefsNotifier:
                                                _selectedAyahRefs,
                                            palette: palette,
                                            isDark: isDark,
                                            isTarget: isTarget,
                                            targetKey:
                                                isTarget ? _targetAyahKey : null,
                                            isObligatorySajda: isObligatorySajda,
                                            defaultBorderColor: borderColor,
                                            defaultBgColor: bgColor,
                                            onLongPress: () =>
                                                _showAyahActionSheet(ayah),
                                            onToggleSelection: () =>
                                                _toggleAyahSelection(ayah),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                            Builder(
                                              builder: (headerContext) {
                                                final badge = Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: AppSpacing.sm,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: isObligatorySajda
                                                        ? palette.danger
                                                        : palette.primarySoft,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      AppRadii.sm,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    '${ayah.ayahNumber}',
                                                    style: Theme.of(
                                                            themedContext)
                                                        .textTheme
                                                        .labelLarge
                                                        ?.copyWith(
                                                          color:
                                                              isObligatorySajda
                                                                  ? Colors.white
                                                                  : palette
                                                                      .primary,
                                                        ),
                                                  ),
                                                );
                                                final actions = <Widget>[
                                                  IconButton(
                                                    tooltip:
                                                        l10n.quranPersonalNote,
                                                    padding: EdgeInsets.zero,
                                                    constraints:
                                                        const BoxConstraints(
                                                      minWidth: 48,
                                                      minHeight: 48,
                                                    ),
                                                    onPressed: () =>
                                                        _editAyahNote(ayah),
                                                    icon: Icon(
                                                      hasNote
                                                          ? Icons
                                                              .sticky_note_2_rounded
                                                          : Icons
                                                              .note_alt_outlined,
                                                      size: 18,
                                                      color: hasNote
                                                          ? palette.accent
                                                          : palette
                                                              .textSecondary,
                                                    ),
                                                  ),
                                                  IconButton(
                                                    tooltip:
                                                        l10n.quranBookmarkAyah,
                                                    padding: EdgeInsets.zero,
                                                    constraints:
                                                        const BoxConstraints(
                                                      minWidth: 48,
                                                      minHeight: 48,
                                                    ),
                                                    onPressed: () =>
                                                        _toggleAyahBookmark(
                                                            ayah),
                                                    icon: Icon(
                                                      isBookmarked
                                                          ? Icons
                                                              .bookmark_added_rounded
                                                          : Icons
                                                              .bookmark_add_outlined,
                                                      size: 19,
                                                      color: isBookmarked
                                                          ? palette.accent
                                                          : palette
                                                              .textSecondary,
                                                    ),
                                                  ),
                                                  IconButton(
                                                    tooltip: l10n.quranCopyAyah,
                                                    padding: EdgeInsets.zero,
                                                    constraints:
                                                        const BoxConstraints(
                                                      minWidth: 48,
                                                      minHeight: 48,
                                                    ),
                                                    onPressed: () =>
                                                        _copyAyahWithRef(ayah),
                                                    icon: Icon(
                                                      Icons.copy_rounded,
                                                      size: 18,
                                                      color:
                                                          palette.textSecondary,
                                                    ),
                                                  ),
                                                  IconButton(
                                                    tooltip:
                                                        l10n.quranShareAyah,
                                                    padding: EdgeInsets.zero,
                                                    constraints:
                                                        const BoxConstraints(
                                                      minWidth: 48,
                                                      minHeight: 48,
                                                    ),
                                                    onPressed: () =>
                                                        _shareAyahWithRef(ayah),
                                                    icon: Icon(
                                                      Icons.share_rounded,
                                                      size: 18,
                                                      color:
                                                          palette.textSecondary,
                                                    ),
                                                  ),
                                                  IconButton(
                                                    tooltip: l10n
                                                        .quranShareAyahImage,
                                                    padding: EdgeInsets.zero,
                                                    constraints:
                                                        const BoxConstraints(
                                                      minWidth: 48,
                                                      minHeight: 48,
                                                    ),
                                                    onPressed: () =>
                                                        _shareAyahAsImage(ayah),
                                                    icon: Icon(
                                                      Icons.image_outlined,
                                                      size: 18,
                                                      color:
                                                          palette.textSecondary,
                                                    ),
                                                  ),
                                                ];
                                                final metaLabel = metaParts
                                                        .isNotEmpty
                                                    ? Flexible(
                                                        child: Text(
                                                          metaParts.join(' • '),
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: Theme.of(
                                                                  themedContext)
                                                              .textTheme
                                                              .bodySmall
                                                              ?.copyWith(
                                                                color: palette
                                                                    .textSecondary,
                                                              ),
                                                        ),
                                                      )
                                                    : null;
                                                final isNarrow =
                                                    MediaQuery.sizeOf(
                                                              headerContext)
                                                            .width <
                                                        360;
                                                if (isNarrow) {
                                                  return Wrap(
                                                    alignment: WrapAlignment
                                                        .spaceBetween,
                                                    crossAxisAlignment:
                                                        WrapCrossAlignment
                                                            .center,
                                                    children: [
                                                      Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          badge,
                                                          if (metaLabel !=
                                                              null) ...[
                                                            const SizedBox(
                                                              width:
                                                                  AppSpacing.sm,
                                                            ),
                                                            metaLabel,
                                                          ],
                                                        ],
                                                      ),
                                                      Wrap(children: actions),
                                                    ],
                                                  );
                                                }
                                                return Row(
                                                  children: [
                                                    badge,
                                                    if (metaLabel != null) ...[
                                                      const SizedBox(
                                                        width: AppSpacing.sm,
                                                      ),
                                                      metaLabel,
                                                    ],
                                                    const Spacer(),
                                                    ...actions,
                                                  ],
                                                );
                                              },
                                            ),
                                            if (sajda != null) ...[
                                              const SizedBox(
                                                height: AppSpacing.xs,
                                              ),
                                              Row(
                                                children: [
                                                  Icon(
                                                    isObligatorySajda
                                                        ? Icons
                                                            .warning_amber_rounded
                                                        : Icons
                                                            .bookmark_rounded,
                                                    size: 16,
                                                    color: isObligatorySajda
                                                        ? palette.danger
                                                        : palette.accent,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    isObligatorySajda
                                                        ? l10n
                                                            .quranSajdaObligatory
                                                        : l10n
                                                            .quranSajdaRecommended,
                                                    style: Theme.of(
                                                            themedContext)
                                                        .textTheme
                                                        .labelMedium
                                                        ?.copyWith(
                                                          color:
                                                              isObligatorySajda
                                                                  ? palette
                                                                      .danger
                                                                  : palette
                                                                      .accent,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                  ),
                                                  if (isObligatorySajda) ...[
                                                    const SizedBox(
                                                      width: AppSpacing.sm,
                                                    ),
                                                    Flexible(
                                                      child: Text(
                                                        l10n.quranSajdaObligatoryAlert,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: Theme.of(
                                                                themedContext)
                                                            .textTheme
                                                            .bodySmall
                                                            ?.copyWith(
                                                              color: palette
                                                                  .danger,
                                                            ),
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ],
                                            const SizedBox(
                                              height: AppSpacing.xs,
                                            ),
                                             // نص الآية حرفياً كما ورد في ملف assets/data/quran-uthmani.txt دون أي تعديل.
                                             if (_memorizationMode &&
                                                 !_revealedAyahs
                                                     .contains(ayah.refKey))
                                               Semantics(
                                                 button: true,
                                                 label:
                                                     '${l10n.quranAyahLabel} ${ayah.ayahNumber}، ${l10n.quranMemoTapToReveal}',
                                                 child: InkWell(
                                                   borderRadius:
                                                       BorderRadius.circular(
                                                     AppRadii.sm,
                                                   ),
                                                   onTap: () =>
                                                       _toggleRevealAyah(ayah),
                                                   child: Container(
                                                     constraints:
                                                         const BoxConstraints(
                                                       minHeight: 56,
                                                     ),
                                                     alignment:
                                                         Alignment.center,
                                                     padding:
                                                         const EdgeInsets.all(
                                                       AppSpacing.md,
                                                     ),
                                                     decoration: BoxDecoration(
                                                       color:
                                                           palette.surfaceMuted,
                                                       borderRadius:
                                                           BorderRadius
                                                               .circular(
                                                         AppRadii.sm,
                                                       ),
                                                       border: Border.all(
                                                         color: palette.border,
                                                       ),
                                                     ),
                                                     child: Row(
                                                       mainAxisAlignment:
                                                           MainAxisAlignment
                                                               .center,
                                                       children: [
                                                         Icon(
                                                           Icons
                                                               .visibility_off_outlined,
                                                           size: 18,
                                                           color: palette
                                                               .textSecondary,
                                                         ),
                                                         const SizedBox(
                                                           width: AppSpacing.xs,
                                                         ),
                                                         Text(
                                                           l10n
                                                               .quranMemoTapToReveal,
                                                           style: Theme.of(
                                                             themedContext,
                                                           )
                                                               .textTheme
                                                               .bodyMedium
                                                               ?.copyWith(
                                                                 color: palette
                                                                     .textSecondary,
                                                               ),
                                                         ),
                                                       ],
                                                     ),
                                                   ),
                                                 ),
                                               )
                                             else if (_memorizationMode)
                                               GestureDetector(
                                                 onTap: () =>
                                                     _toggleRevealAyah(ayah),
                                                 child: Semantics(
                                                   label:
                                                       '${l10n.quranAyahLabel} ${ayah.ayahNumber}: $displayAyahText',
                                                   child: Text(
                                                     displayAyahText,
                                                     style: ayahStyle,
                                                   ),
                                                 ),
                                               )
                                             else
                                               Semantics(
                                                 label:
                                                     '${l10n.quranAyahLabel} ${ayah.ayahNumber}: $displayAyahText',
                                                 child: _normalizedQuery
                                                         .isNotEmpty
                                                     ? HighlightedQuranText(
                                                         text: displayAyahText,
                                                         query:
                                                             _searchController
                                                                 .text,
                                                         selectable: false,
                                                         style: ayahStyle,
                                                       )
                                                     : Text(
                                                         displayAyahText,
                                                         style: ayahStyle,
                                                       ),
                                               ),
                                            if (hasNote) ...[
                                              const SizedBox(
                                                height: AppSpacing.sm,
                                              ),
                                              Container(
                                                padding: const EdgeInsets.all(
                                                  AppSpacing.sm,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: palette.accentSoft,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                    AppRadii.sm,
                                                  ),
                                                  border: Border.all(
                                                    color: palette.accent
                                                        .withAlpha(90),
                                                  ),
                                                ),
                                                child: Row(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Icon(
                                                      Icons
                                                          .sticky_note_2_rounded,
                                                      size: 16,
                                                      color: palette.accent,
                                                    ),
                                                    const SizedBox(
                                                      width: AppSpacing.xs,
                                                    ),
                                                    Expanded(
                                                      child: Text(
                                                        noteText,
                                                        style: Theme.of(
                                                                themedContext)
                                                            .textTheme
                                                            .bodySmall
                                                            ?.copyWith(
                                                              color: palette
                                                                  .textPrimary,
                                                            ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                        },
                                      );
                                    },
                                  ),
                      ),
                    ),
                  ),
                ),
                _buildMultiSelectBar(themedContext, l10n, palette),
                if (_autoScrollBarVisible)
                  _buildAutoScrollBar(themedContext, l10n, palette),
                if (!_isContinuousMode &&
                    (prevSurah != null || nextSurah != null))
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      border: Border(
                        top: BorderSide(color: palette.border),
                      ),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: prevSurah != null
                                    ? () => _switchToSurah(prevSurah)
                                    : null,
                                icon: const Icon(
                                  Icons.arrow_back_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  l10n.quranPreviousSurah,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: nextSurah != null
                                    ? () => _switchToSurah(nextSurah)
                                    : null,
                                icon: const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  l10n.quranNextSurah,
                                  overflow: TextOverflow.ellipsis,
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
        ),
      );
    }

    return Theme(
      data: effectiveTheme,
      child: Builder(builder: buildScreen),
    );
  }
}

/// عنوان السورة بخط SurahNames وتحته حقل مستقل للبسملة متمركز تماماً بزخرفة متناظرة
/// (لغير الفاتحة حيث البسملة هي الآية 1، والتوبة حيث لا بسملة).
class _SurahHeaderBlock extends StatelessWidget {
  const _SurahHeaderBlock({
    super.key,
    required this.surahNumber,
    required this.surahName,
    this.basmala,
    required this.palette,
    this.ayahStyle,
  });

  final int surahNumber;
  final String surahName;
  final String? basmala;
  final AppPalette palette;
  final TextStyle? ayahStyle;

  @override
  Widget build(BuildContext context) {
    final displayName = QuranService.formatSurahHeadingForFont(
      surahNumber,
      surahName,
    );
    final hasBasmala = basmala != null && basmala!.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: palette.primarySoft,
              borderRadius: BorderRadius.circular(AppRadii.sm),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.center,
              child: Text(
                displayName,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
                maxLines: 1,
                softWrap: false,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontFamily: QuranService.surahNamesFontFamily,
                      fontSize: 30,
                      letterSpacing: 0,
                      fontWeight: FontWeight.w400,
                      height: 1.35,
                      color: palette.primary,
                    ),
              ),
            ),
          ),
          if (hasBasmala) ...[
            const SizedBox(height: AppSpacing.xs),
            _BasmalaBlock(
              key: ValueKey<String>('basmala_block_$surahNumber'),
              basmala: basmala!,
              palette: palette,
              ayahStyle: ayahStyle,
            ),
          ],
        ],
      ),
    );
  }
}

/// حقل مستقل للبسملة متمركز هندسياً بنسبة 50/50 بين جناحي زخرفة متناظرين،
/// مع تصغير تلقائي على الشاشات الضيقة دون قص أو تغيير في نص البسملة.
class _BasmalaBlock extends StatelessWidget {
  const _BasmalaBlock({
    super.key,
    required this.basmala,
    required this.palette,
    this.ayahStyle,
  });

  final String basmala;
  final AppPalette palette;
  final TextStyle? ayahStyle;

  static const double _minOrnamentReserve = 64.0;

  @override
  Widget build(BuildContext context) {
    final basmalaStyle = (ayahStyle ?? Theme.of(context).textTheme.bodyLarge)
        ?.copyWith(
      fontFamily: QuranService.quranFontFamily,
      fontSize: ((ayahStyle?.fontSize ?? 20.0) * 0.92),
      letterSpacing: 0,
      height: 1.5,
      color: palette.textPrimary,
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: palette.surfaceMuted.withAlpha(110),
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(
          color: palette.primary.withAlpha(38),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxTextWidth =
              math.max(0.0, constraints.maxWidth - _minOrnamentReserve);
          return Row(
            textDirection: TextDirection.rtl,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: _BasmalaOrnamentWing(
                  key: const ValueKey<String>('basmala_wing_right'),
                  diamondOnLeft: true,
                  lineColor: palette.primary.withAlpha(90),
                  accentColor: palette.accent.withAlpha(185),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxTextWidth),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.center,
                  child: Text(
                    basmala,
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    softWrap: false,
                    style: basmalaStyle,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _BasmalaOrnamentWing(
                  key: const ValueKey<String>('basmala_wing_left'),
                  diamondOnLeft: false,
                  lineColor: palette.primary.withAlpha(90),
                  accentColor: palette.accent.withAlpha(185),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BasmalaOrnamentWing extends StatelessWidget {
  const _BasmalaOrnamentWing({
    super.key,
    required this.diamondOnLeft,
    required this.lineColor,
    required this.accentColor,
  });

  final bool diamondOnLeft;
  final Color lineColor;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final diamond = Transform.rotate(
      angle: math.pi / 4,
      child: Container(
        width: 5,
        height: 5,
        color: accentColor,
      ),
    );
    final line = Expanded(
      child: Divider(
        color: lineColor,
        thickness: 1,
        height: 1,
      ),
    );
    return Row(
      textDirection: TextDirection.ltr,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: diamondOnLeft
          ? <Widget>[diamond, const SizedBox(width: 6), line]
          : <Widget>[line, const SizedBox(width: 6), diamond],
    );
  }
}

/// سجل خفيف لمُخطِرات التظليل لكل آية ظاهرة فقط، بحيث يُعاد رسم الآيتين
/// القديمة والجديدة فقط عند تغيّر الآية أثناء التلاوة.
class _RecitationAyahHighlightRegistry {
  final Map<String, ({ValueNotifier<bool> notifier, int refCount})> _entries =
      <String, ({ValueNotifier<bool> notifier, int refCount})>{};
  String? _activeRef;

  ValueNotifier<bool> acquire(String refKey) {
    final existing = _entries[refKey];
    if (existing != null) {
      _entries[refKey] = (
        notifier: existing.notifier,
        refCount: existing.refCount + 1,
      );
      return existing.notifier;
    }
    final notifier = ValueNotifier<bool>(refKey == _activeRef);
    _entries[refKey] = (notifier: notifier, refCount: 1);
    return notifier;
  }

  void release(String refKey) {
    final existing = _entries[refKey];
    if (existing == null) {
      return;
    }
    if (existing.refCount <= 1) {
      _entries.remove(refKey);
      existing.notifier.dispose();
    } else {
      _entries[refKey] = (
        notifier: existing.notifier,
        refCount: existing.refCount - 1,
      );
    }
  }

  void setActiveRef(String? nextRef) {
    if (_activeRef == nextRef) {
      return;
    }
    final prevRef = _activeRef;
    _activeRef = nextRef;
    if (prevRef != null) {
      _entries[prevRef]?.notifier.value = false;
    }
    if (nextRef != null) {
      _entries[nextRef]?.notifier.value = true;
    }
  }
}

/// غلاف بطاقة الآية يراقب مُخطِر الآية نفسها فقط دون إعادة بناء بقية الآيات
/// أو نص الآية والخط.
class _RecitationAyahHighlightCard extends StatefulWidget {
  const _RecitationAyahHighlightCard({
    required this.refKey,
    required this.registry,
    required this.selectedAyahRefsNotifier,
    required this.palette,
    required this.isDark,
    required this.isTarget,
    required this.targetKey,
    required this.isObligatorySajda,
    required this.defaultBorderColor,
    required this.defaultBgColor,
    required this.onLongPress,
    required this.onToggleSelection,
    required this.child,
  });

  final String refKey;
  final _RecitationAyahHighlightRegistry registry;
  final ValueNotifier<Set<String>> selectedAyahRefsNotifier;
  final AppPalette palette;
  final bool isDark;
  final bool isTarget;
  final GlobalKey? targetKey;
  final bool isObligatorySajda;
  final Color defaultBorderColor;
  final Color defaultBgColor;
  final VoidCallback onLongPress;
  final VoidCallback onToggleSelection;
  final Widget child;

  @override
  State<_RecitationAyahHighlightCard> createState() =>
      _RecitationAyahHighlightCardState();
}

class _RecitationAyahHighlightCardState
    extends State<_RecitationAyahHighlightCard> {
  late ValueNotifier<bool> _isRecitingNotifier;
  bool _isReciting = false;

  @override
  void initState() {
    super.initState();
    _isRecitingNotifier = widget.registry.acquire(widget.refKey);
    _isReciting = _isRecitingNotifier.value;
    _isRecitingNotifier.addListener(_onRecitingChanged);
  }

  @override
  void didUpdateWidget(covariant _RecitationAyahHighlightCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refKey != widget.refKey ||
        oldWidget.registry != widget.registry) {
      _isRecitingNotifier.removeListener(_onRecitingChanged);
      oldWidget.registry.release(oldWidget.refKey);
      _isRecitingNotifier = widget.registry.acquire(widget.refKey);
      _isReciting = _isRecitingNotifier.value;
      _isRecitingNotifier.addListener(_onRecitingChanged);
    }
  }

  void _onRecitingChanged() {
    final next = _isRecitingNotifier.value;
    if (next != _isReciting && mounted) {
      setState(() {
        _isReciting = next;
      });
    }
  }

  @override
  void dispose() {
    _isRecitingNotifier.removeListener(_onRecitingChanged);
    widget.registry.release(widget.refKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final isReciting = _isReciting;
    return ValueListenableBuilder<Set<String>>(
      valueListenable: widget.selectedAyahRefsNotifier,
      builder: (context, selectedRefs, cardContent) {
        final isSelected = selectedRefs.contains(widget.refKey);
        final isSelecting = selectedRefs.isNotEmpty;
        final effectiveBorder = isSelected
            ? palette.primary
            : widget.isObligatorySajda
                ? widget.defaultBorderColor
                : isReciting
                    ? palette.primary.withAlpha(widget.isDark ? 150 : 115)
                    : widget.defaultBorderColor;
        final effectiveBg = isSelected
            ? palette.primarySoft
            : isReciting
                ? palette.primary.withAlpha(widget.isDark ? 42 : 22)
                : widget.defaultBgColor;
        final haloShadow = (isReciting && !isSelected)
            ? <BoxShadow>[
                BoxShadow(
                  color: palette.primary.withAlpha(widget.isDark ? 56 : 28),
                  blurRadius: widget.isDark ? 14 : 12,
                  spreadRadius: 1,
                ),
              ]
            : null;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: widget.onLongPress,
          onTap: isSelecting ? widget.onToggleSelection : null,
          child: AnimatedContainer(
            key: widget.targetKey,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: effectiveBg,
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(
                color: effectiveBorder,
                width: (isSelected ||
                        widget.isTarget ||
                        isReciting ||
                        widget.isObligatorySajda)
                    ? 1.5
                    : 1.0,
              ),
              boxShadow: haloShadow,
            ),
            child: cardContent,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// كتلة نص متصلة لصفحة المصحف تربط كل آية وعلامتها بمستقبل نقر لفتح
/// نافذة الملاحظة الشخصية نفسها مع التخلص الآمن من جميع المستقبلات عند الإغلاق.
class _ContinuousPageTextBlock extends StatefulWidget {
  const _ContinuousPageTextBlock({
    required this.ayahs,
    this.firstAyahDisplayText,
    required this.metadata,
    required this.ayahNotes,
    required this.palette,
    required this.ayahStyle,
    this.memorizationMode = false,
    this.revealedAyahs = const <String>{},
    required this.selectedAyahRefsNotifier,
    this.activeRecitationAyahRefNotifier,
    this.isDark = false,
    required this.onAyahTap,
    required this.onAyahLongPress,
  });

  final List<QuranAyah> ayahs;
  final String? firstAyahDisplayText;
  final QuranMetadata metadata;
  final Map<String, String> ayahNotes;
  final AppPalette palette;
  final TextStyle? ayahStyle;
  final bool memorizationMode;
  final Set<String> revealedAyahs;
  final ValueNotifier<Set<String>> selectedAyahRefsNotifier;
  final ValueNotifier<String?>? activeRecitationAyahRefNotifier;
  final bool isDark;
  final ValueChanged<QuranAyah> onAyahTap;
  final ValueChanged<QuranAyah> onAyahLongPress;

  @override
  State<_ContinuousPageTextBlock> createState() =>
      _ContinuousPageTextBlockState();
}

class _ContinuousPageTextBlockState extends State<_ContinuousPageTextBlock> {
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];
  final GlobalKey _textKey = GlobalKey();
  final Set<String> _ayahRefSet = <String>{};
  String? _activeRecitationRefInBlock;
  List<({int start, int end, QuranAyah ayah})> _spanRanges =
      const <({int start, int end, QuranAyah ayah})>[];

  @override
  void initState() {
    super.initState();
    _rebuildAyahRefSet();
    _rebuildRecognizers();
    widget.activeRecitationAyahRefNotifier
        ?.addListener(_onRecitationAyahChanged);
    _activeRecitationRefInBlock = _resolveRelevantRecitationRef();
  }

  @override
  void didUpdateWidget(covariant _ContinuousPageTextBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeRecitationAyahRefNotifier !=
        widget.activeRecitationAyahRefNotifier) {
      oldWidget.activeRecitationAyahRefNotifier
          ?.removeListener(_onRecitationAyahChanged);
      widget.activeRecitationAyahRefNotifier
          ?.addListener(_onRecitationAyahChanged);
    }
    if (!_hasSameAyahs(oldWidget.ayahs, widget.ayahs)) {
      _disposeRecognizers();
      _rebuildAyahRefSet();
      _rebuildRecognizers();
    }
    _activeRecitationRefInBlock = _resolveRelevantRecitationRef();
  }

  void _rebuildAyahRefSet() {
    _ayahRefSet
      ..clear()
      ..addAll(widget.ayahs.map((a) => a.refKey));
  }

  String? _resolveRelevantRecitationRef() {
    final next = widget.activeRecitationAyahRefNotifier?.value;
    return (next != null && _ayahRefSet.contains(next)) ? next : null;
  }

  void _onRecitationAyahChanged() {
    final relevant = _resolveRelevantRecitationRef();
    if (relevant != _activeRecitationRefInBlock && mounted) {
      setState(() {
        _activeRecitationRefInBlock = relevant;
      });
    }
  }

  bool _hasSameAyahs(List<QuranAyah> a, List<QuranAyah> b) {
    if (a.length != b.length) {
      return false;
    }
    for (int i = 0; i < a.length; i++) {
      if (a[i].refKey != b[i].refKey) {
        return false;
      }
    }
    return true;
  }

  void _handleAyahTap(QuranAyah ayah) {
    if (widget.selectedAyahRefsNotifier.value.isNotEmpty) {
      final next = Set<String>.from(widget.selectedAyahRefsNotifier.value);
      if (!next.remove(ayah.refKey)) {
        next.add(ayah.refKey);
      }
      widget.selectedAyahRefsNotifier.value = Set<String>.unmodifiable(next);
      return;
    }
    widget.onAyahTap(ayah);
  }

  void _rebuildRecognizers() {
    for (int i = 0; i < widget.ayahs.length; i++) {
      final ayah = widget.ayahs[i];
      _recognizers.add(
        TapGestureRecognizer()..onTap = () => _handleAyahTap(ayah),
      );
    }
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  void _handleLongPressStart(LongPressStartDetails details) {
    if (_spanRanges.isEmpty) {
      return;
    }
    final renderObj = _textKey.currentContext?.findRenderObject();
    if (renderObj is! RenderParagraph) {
      return;
    }
    final localPos = renderObj.globalToLocal(details.globalPosition);
    final pos = renderObj.getPositionForOffset(localPos);
    final offset = pos.offset;
    for (final range in _spanRanges) {
      if (offset >= range.start && offset < range.end) {
        widget.onAyahLongPress(range.ayah);
        return;
      }
    }
    // عند الضغط على الحافة الأخيرة للنص يُطابق آخر آية ضمن الكتلة.
    final last = _spanRanges.last;
    if (offset >= last.end && _spanRanges.isNotEmpty) {
      widget.onAyahLongPress(last.ayah);
    }
  }

  @override
  void dispose() {
    widget.activeRecitationAyahRefNotifier
        ?.removeListener(_onRecitationAyahChanged);
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = widget.palette;
    final ayahStyle = widget.ayahStyle;
    final recitationHaloColor =
        palette.primary.withAlpha(widget.isDark ? 58 : 34);

    return ValueListenableBuilder<Set<String>>(
      valueListenable: widget.selectedAyahRefsNotifier,
      builder: (context, selectedRefs, _) {
        final spans = <InlineSpan>[];
        final nextRanges = <({int start, int end, QuranAyah ayah})>[];
        int cursor = 0;

        for (int i = 0; i < widget.ayahs.length; i++) {
          final ayah = widget.ayahs[i];
          final sajda = widget.metadata.sajdaForAyah(
            ayah.surahNumber,
            ayah.ayahNumber,
          );
          final isObligatory = sajda?.isObligatory ?? false;
          final hasNote = widget.ayahNotes.containsKey(ayah.refKey);
          final isHidden = widget.memorizationMode &&
              !widget.revealedAyahs.contains(ayah.refKey);
          final isSelected = selectedRefs.contains(ayah.refKey);
          final isReciting = _activeRecitationRefInBlock == ayah.refKey;
          final recognizer = _recognizers[i];

          final displayText = (i == 0 && widget.firstAyahDisplayText != null)
              ? widget.firstAyahDisplayText!
              : ayah.text;
          final renderedBody = isHidden ? '••••••••••' : displayText;
          final markerText =
              hasNote ? ' ﴿${ayah.ayahNumber}•﴾ ' : ' ﴿${ayah.ayahNumber}﴾ ';

          final start = cursor;
          cursor += renderedBody.length + markerText.length;
          nextRanges.add((start: start, end: cursor, ayah: ayah));

          final highlightBg = isSelected
              ? palette.primarySoft
              : (isReciting ? recitationHaloColor : null);

          spans.add(
            TextSpan(
              text: renderedBody,
              semanticsLabel: isHidden
                  ? '${l10n.quranAyahLabel} ${ayah.ayahNumber}، ${l10n.quranMemoTapToReveal}'
                  : null,
              recognizer: recognizer,
              style: ayahStyle?.copyWith(
                backgroundColor: highlightBg,
                color: isHidden
                    ? palette.textSecondary
                    : (isObligatory ? palette.danger : palette.textPrimary),
              ),
            ),
          );
          spans.add(
            TextSpan(
              text: markerText,
              recognizer: recognizer,
              style: ayahStyle?.copyWith(
                backgroundColor: highlightBg,
                fontSize: (ayahStyle.fontSize ?? 20) * 0.8,
                color: isObligatory
                    ? palette.danger
                    : (hasNote ? palette.accent : palette.primary),
              ),
            ),
          );
        }
        _spanRanges = nextRanges;

        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onLongPressStart: _handleLongPressStart,
          child: Text.rich(
            TextSpan(children: spans),
            key: _textKey,
            textAlign: TextAlign.justify,
            textDirection: TextDirection.rtl,
          ),
        );
      },
    );
  }
}

/// يراقب تركيب وإلغاء تركيب عنصر داخل القائمة لحساب مدة ظهوره الفعلي على الشاشة
/// دون أي `GlobalKey` أو إعادة بناء إضافية.
class _VisibilityTrackedItem<T> extends StatefulWidget {
  const _VisibilityTrackedItem({
    super.key,
    required this.itemId,
    required this.onMounted,
    required this.onUnmounted,
    required this.child,
  });

  final T itemId;
  final void Function(T id, BuildContext context) onMounted;
  final void Function(T id, BuildContext context) onUnmounted;
  final Widget child;

  @override
  State<_VisibilityTrackedItem<T>> createState() =>
      _VisibilityTrackedItemState<T>();
}

class _VisibilityTrackedItemState<T> extends State<_VisibilityTrackedItem<T>> {
  @override
  void initState() {
    super.initState();
    widget.onMounted(widget.itemId, context);
  }

  @override
  void didUpdateWidget(covariant _VisibilityTrackedItem<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemId != widget.itemId) {
      oldWidget.onUnmounted(oldWidget.itemId, context);
      widget.onMounted(widget.itemId, context);
    }
  }

  @override
  void dispose() {
    widget.onUnmounted(widget.itemId, context);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
