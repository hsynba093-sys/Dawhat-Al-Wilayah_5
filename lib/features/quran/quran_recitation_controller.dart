import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'quran_models.dart';
import 'quran_recitation_contracts.dart';

/// متحكّم تشغيل التلاوة عبر الإنترنت (سورة كاملة لكل ملف، بدون تنزيل).
/// يدعم التشغيل في الخلفية والانتقال التلقائي للسورة التالية والجلب المسبق لرابطها
/// وإعادة المحاولة المحدودة عند ضعف الشبكة والتعامل مع المكالمات ونزع السماعة.
class QuranRecitationController extends ChangeNotifier {
  QuranRecitationController({
    required int surahNumber,
    String surahName = '',
    RecitationReciter initialReciter = RecitationReciter.abdulbasit,
    QuranRecitationSource? source,
    QuranAudioEngine? engine,
    Future<String?> Function(int surahNumber)? onChangeSurah,
    this.onReciterChanged,
    this.autoAdvance = true,
    this.maxTransientRetries = 0,
    this.retryBaseDelay = const Duration(milliseconds: 600),
    this.onBeforePlay,
    this.onAfterStop,
  })  : _surahNumber = surahNumber.clamp(1, 114),
        _surahName = surahName.trim().isNotEmpty
            ? surahName.trim()
            : QuranSurahNames.nameFor(surahNumber.clamp(1, 114)),
        _reciter = initialReciter,
        _source = source ?? const QuranFoundationRecitationSource(),
        _engine = engine ?? const NoOpAudioEngine(),
        _onChangeSurah = onChangeSurah {
    _positionSub = _engine.onPositionChanged.listen(_handlePositionChanged);
    _durationSub = _engine.onDurationChanged.listen(_handleDurationChanged);
    _completeSub = _engine.onComplete.listen((_) => _handleComplete());
  }

  static const double _duckVolume = 0.35;
  static const double _fullVolume = 1.0;

  final QuranRecitationSource _source;
  final QuranAudioEngine _engine;

  /// تفعيل الانتقال التلقائي للسورة التالية عند انتهاء الحالية.
  final bool autoAdvance;

  /// عدد إعادة المحاولات الإضافية عند أخطاء الشبكة المؤقتة.
  final int maxTransientRetries;

  /// التأخير الأساسي قبل إعادة المحاولة (يتضاعف تدريجياً).
  final Duration retryBaseDelay;

  /// رد نداء اختياري لتفعيل جلسة الصوت قبل بدء التشغيل.
  final Future<void> Function()? onBeforePlay;

  /// رد نداء اختياري لتحرير جلسة الصوت عند الإيقاف الكامل.
  final Future<void> Function()? onAfterStop;

  /// رد نداء اختياري لحفظ القارئ المختار عند تغييره.
  final Future<void> Function(RecitationReciter reciter)? onReciterChanged;

  Future<String?> Function(int surahNumber)? _onChangeSurah;

  final Map<(RecitationReciter, int), RecitationTrack> _trackCache =
      <(RecitationReciter, int), RecitationTrack>{};
  final Map<(RecitationReciter, int), Future<RecitationTrack>>
      _inFlightResolves = <(RecitationReciter, int), Future<RecitationTrack>>{};
  List<AyahTimestamp> _currentTimestamps = const <AyahTimestamp>[];
  final ValueNotifier<String?> activeAyahRefNotifier =
      ValueNotifier<String?>(null);
  bool _visualTrackingEnabled = true;
  int _surahNumber;
  String _surahName;
  RecitationReciter _reciter;
  RecitationPlaybackState _playback = RecitationPlaybackState.initial;
  bool _hasLoadedCurrentUrl = false;
  bool _resumeAfterInterruption = false;
  bool _keepForegroundWhileLoading = false;
  int _loadOpId = 0;
  int _surahSwitchSeq = 0;
  int? _pendingStartAyah;
  String? _currentTrackSourceName;
  List<RecitationQueueItem> _ayahQueue = const <RecitationQueueItem>[];
  int _ayahQueueIndex = -1;
  bool _disposed = false;

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<void>? _completeSub;

  int get surahNumber => _surahNumber;
  String get surahName => _surahName;
  RecitationReciter get reciter => _reciter;
  QuranRecitationSource get source => _source;
  String get currentSourceName =>
      _currentTrackSourceName ?? _reciter.sourceName;
  String get sourceAttribution => (_reciter.isAyahByAyah ||
          _reciter.isDirectSurah ||
          _source is QuranFoundationRecitationSource)
      ? QuranFoundationRecitationSource.attributionFor(
          _reciter,
          sourceName: currentSourceName,
        )
      : _source.info.name;
  RecitationPlaybackState get playback => _playback;
  List<AyahTimestamp> get currentTimestamps => _currentTimestamps;
  String? get activeAyahRef => activeAyahRefNotifier.value;
  bool get isVisualTrackingEnabled => _visualTrackingEnabled;
  bool get isAyahByAyahMode =>
      _ayahQueue.isNotEmpty &&
      _ayahQueueIndex >= 0 &&
      _ayahQueueIndex < _ayahQueue.length;
  RecitationQueueItem? get currentQueueItem =>
      isAyahByAyahMode ? _ayahQueue[_ayahQueueIndex] : null;

  bool get isSourceEnabled => _source.info.isEnabled;
  bool get isPlaying => _playback.status == RecitationPlaybackStatus.playing;
  bool get isLoading => _playback.status == RecitationPlaybackStatus.loading;
  bool get isTransitioningToPlay => _keepForegroundWhileLoading;
  bool get isActive =>
      _playback.status == RecitationPlaybackStatus.playing ||
      _playback.status == RecitationPlaybackStatus.paused ||
      _playback.status == RecitationPlaybackStatus.loading;
  bool get canGoPrevious => _surahNumber > 1;
  bool get canGoNext => _surahNumber < 114;

  /// يربط أو يفصل رد نداء مزامنة السورة مع شاشة القراءة دون إيقاف الصوت عند إغلاقها.
  void attachScreenSurahSync(
    Future<String?> Function(int surahNumber)? callback,
  ) {
    _onChangeSurah = callback;
  }

  /// يفعّل أو يوقف التحديث البصري للآية الحالية (يُعطّل في الخلفية وتُعاد المزامنة فور العودة).
  void setVisualTrackingEnabled(bool enabled) {
    if (_disposed || _visualTrackingEnabled == enabled) {
      return;
    }
    _visualTrackingEnabled = enabled;
    if (enabled) {
      _syncActiveAyahForCurrentPosition();
    }
  }

  void _setActiveAyahRef(String? ref) {
    if (_disposed || activeAyahRefNotifier.value == ref) {
      return;
    }
    activeAyahRefNotifier.value = ref;
  }

  void _syncActiveAyahForCurrentPosition() {
    if (_disposed || !_visualTrackingEnabled) {
      return;
    }
    if (isAyahByAyahMode) {
      _setActiveAyahRef(currentQueueItem?.refKey);
      return;
    }
    if (!isActive || _currentTimestamps.isEmpty) {
      _setActiveAyahRef(null);
      return;
    }
    final match = findTimestampAtPositionMs(
      _currentTimestamps,
      _playback.position.inMilliseconds,
    );
    _setActiveAyahRef(match?.refKey);
  }

  int? _currentAyahNumberForSwitch() {
    if (isAyahByAyahMode) {
      final ayah = currentQueueItem?.ayahNumber;
      return (ayah != null && ayah >= 1) ? ayah : null;
    }
    final activeRef = activeAyahRefNotifier.value;
    if (activeRef != null) {
      final parts = activeRef.split(':');
      if (parts.length == 2 && int.tryParse(parts[0]) == _surahNumber) {
        final ayah = int.tryParse(parts[1]);
        if (ayah != null && ayah >= 1) {
          return ayah;
        }
      }
    }
    if (_currentTimestamps.isNotEmpty && _playback.position > Duration.zero) {
      return findTimestampAtPositionMs(
        _currentTimestamps,
        _playback.position.inMilliseconds,
      )?.ayahNumber;
    }
    return null;
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _handlePositionChanged(Duration position) {
    if (_disposed || _playback.status == RecitationPlaybackStatus.error) {
      return;
    }
    final clamped = position < Duration.zero ? Duration.zero : position;
    if (clamped == _playback.position) {
      return;
    }
    _playback = _playback.copyWith(position: clamped);
    if (_visualTrackingEnabled && _currentTimestamps.isNotEmpty) {
      _syncActiveAyahForCurrentPosition();
    }
    _safeNotify();
  }

  void _handleDurationChanged(Duration duration) {
    if (_disposed) {
      return;
    }
    final clamped = duration < Duration.zero ? Duration.zero : duration;
    if (clamped == _playback.duration) {
      return;
    }
    _playback = _playback.copyWith(duration: clamped);
    _safeNotify();
  }

  void _handleComplete() {
    if (_disposed) {
      return;
    }
    if (isAyahByAyahMode && _ayahQueueIndex + 1 < _ayahQueue.length) {
      _hasLoadedCurrentUrl = false;
      _resumeAfterInterruption = false;
      _keepForegroundWhileLoading = true;
      unawaited(_advanceToNextAyahInQueue());
      return;
    }
    _hasLoadedCurrentUrl = false;
    _resumeAfterInterruption = false;
    _pendingStartAyah = null;
    _clearAyahQueue();
    if (autoAdvance && canGoNext) {
      unawaited(_switchAdjacentSurah(_surahNumber + 1, stopPrevious: false));
      return;
    }
    _keepForegroundWhileLoading = false;
    _setActiveAyahRef(null);
    _playback = _playback.copyWith(
      status: RecitationPlaybackStatus.idle,
      position: Duration.zero,
      errorKind: RecitationErrorKind.none,
    );
    _safeNotify();
    if (onAfterStop != null) {
      unawaited(onAfterStop!());
    }
  }

  void _clearAyahQueue() {
    _ayahQueue = const <RecitationQueueItem>[];
    _ayahQueueIndex = -1;
  }

  void _preloadNextQueueItemIfPossible() {
    if (_disposed || _engine is! PreloadableQuranAudioEngine) {
      return;
    }
    String? nextUrl;
    if (isAyahByAyahMode && _ayahQueueIndex + 1 < _ayahQueue.length) {
      nextUrl = _ayahQueue[_ayahQueueIndex + 1].audioUrl;
    } else if (_reciter.isAyahByAyah && autoAdvance && canGoNext) {
      final nextSurah = _surahNumber + 1;
      final nextQueue = buildEveryAyahQueue(
        reciter: _reciter,
        surahNumber: nextSurah,
        ayahCount: QuranSurahNames.ayahCountFor(nextSurah),
      );
      if (nextQueue.isNotEmpty) {
        nextUrl = nextQueue.first.audioUrl;
      }
    }
    if (nextUrl == null) {
      return;
    }
    unawaited(
      _engine.preloadUrl(nextUrl).catchError((Object error) {
        debugPrint('QuranRecitationController: preload failed: $error');
      }),
    );
  }

  Future<void> _advanceToNextAyahInQueue() async {
    final targetReciter = _reciter;
    final targetSurah = _surahNumber;
    final nextIndex = _ayahQueueIndex + 1;
    final opId = ++_loadOpId;
    await _playQueueItemAt(
      nextIndex,
      targetReciter: targetReciter,
      targetSurah: targetSurah,
      opId: opId,
    );
  }

  Future<void> _playQueueItemAt(
    int index, {
    required RecitationReciter targetReciter,
    required int targetSurah,
    required int opId,
  }) async {
    if (_disposed ||
        opId != _loadOpId ||
        _surahNumber != targetSurah ||
        _reciter != targetReciter ||
        index < 0 ||
        index >= _ayahQueue.length) {
      return;
    }
    final item = _ayahQueue[index];
    _ayahQueueIndex = index;
    _pendingStartAyah = null;
    _currentTrackSourceName = targetReciter.sourceName;
    _syncActiveAyahForCurrentPosition();

    try {
      await _playUrlWithRetry(item.audioUrl, targetReciter, targetSurah, opId);
      if (_disposed ||
          opId != _loadOpId ||
          _surahNumber != targetSurah ||
          _reciter != targetReciter) {
        return;
      }
      _hasLoadedCurrentUrl = true;
      _keepForegroundWhileLoading = false;
      _playback = _playback.copyWith(
        status: RecitationPlaybackStatus.playing,
        position: Duration.zero,
        duration: Duration.zero,
        errorKind: RecitationErrorKind.none,
      );
      _syncActiveAyahForCurrentPosition();
      _safeNotify();
      _preloadNextQueueItemIfPossible();
    } catch (e) {
      if (_disposed || opId != _loadOpId) {
        return;
      }
      _hasLoadedCurrentUrl = false;
      _keepForegroundWhileLoading = false;
      _playback = _playback.copyWith(
        status: RecitationPlaybackStatus.error,
        errorKind: _classifyError(e),
      );
      _safeNotify();
    }
  }

  RecitationErrorKind _classifyError(Object error) {
    if (error is RecitationException) {
      return error.kind;
    }
    if (error is SocketException ||
        error is HandshakeException ||
        error is HttpException ||
        error is TimeoutException) {
      return RecitationErrorKind.networkUnavailable;
    }
    return RecitationErrorKind.unknown;
  }

  Future<RecitationTrack> _resolveValidatedTrackOnce(
    RecitationReciter targetReciter,
    int targetSurah,
  ) {
    final cacheKey = (targetReciter, targetSurah);
    final cached = _trackCache[cacheKey];
    if (cached != null) {
      return Future<RecitationTrack>.value(cached);
    }
    final existing = _inFlightResolves[cacheKey];
    if (existing != null) {
      return existing;
    }

    final Future<RecitationTrack> rawFuture;
    if (_source is QuranRecitationReciterSource) {
      rawFuture = _source.resolveTrackForReciter(
        targetSurah,
        reciter: targetReciter,
      );
    } else if (_source is QuranRecitationTrackSource) {
      rawFuture = _source.resolveTrack(targetSurah);
    } else {
      rawFuture = _source
          .resolveAudioUrl(targetSurah)
          .then((url) => RecitationTrack(audioUrl: url));
    }

    final future = rawFuture.then((track) {
      final validated = validateHttpsAudioUrl(track.audioUrl);
      if (validated == null) {
        throw const RecitationException(
          RecitationErrorKind.invalidAudioUrl,
          'Non-HTTPS audio URL rejected',
        );
      }
      final validatedTrack = RecitationTrack(
        audioUrl: validated,
        timestamps: track.timestamps,
        sourceName: track.sourceName,
      );
      if (!_disposed) {
        _trackCache[cacheKey] = validatedTrack;
      }
      return validatedTrack;
    }).whenComplete(() {
      _inFlightResolves.remove(cacheKey);
    });

    _inFlightResolves[cacheKey] = future;
    return future;
  }

  Future<RecitationTrack> _resolveTrackWithRetry(
    RecitationReciter targetReciter,
    int targetSurah,
    int opId,
  ) async {
    final maxAttempts = maxTransientRetries < 0 ? 1 : maxTransientRetries + 1;
    Object? lastError;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (_disposed ||
          opId != _loadOpId ||
          _surahNumber != targetSurah ||
          _reciter != targetReciter) {
        throw const RecitationException(
          RecitationErrorKind.unknown,
          'Superseded load operation',
        );
      }
      try {
        return await _resolveValidatedTrackOnce(targetReciter, targetSurah);
      } catch (e) {
        lastError = e;
        final kind = _classifyError(e);
        final canRetry = kind == RecitationErrorKind.networkUnavailable &&
            attempt + 1 < maxAttempts;
        if (!canRetry) {
          rethrow;
        }
        final delay = retryBaseDelay * (attempt + 1);
        if (delay > Duration.zero) {
          await Future<void>.delayed(delay);
        }
      }
    }
    throw lastError ??
        const RecitationException(RecitationErrorKind.networkUnavailable);
  }

  Future<void> _playUrlWithRetry(
    String url,
    RecitationReciter targetReciter,
    int targetSurah,
    int opId,
  ) async {
    final maxAttempts = maxTransientRetries < 0 ? 1 : maxTransientRetries + 1;
    Object? lastError;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (_disposed ||
          opId != _loadOpId ||
          _surahNumber != targetSurah ||
          _reciter != targetReciter) {
        return;
      }
      try {
        await _engine.setVolume(_fullVolume);
        await _engine.playUrl(url);
        return;
      } catch (e) {
        lastError = e;
        final kind = _classifyError(e);
        final canRetry = kind == RecitationErrorKind.networkUnavailable &&
            attempt + 1 < maxAttempts;
        if (!canRetry) {
          rethrow;
        }
        final delay = retryBaseDelay * (attempt + 1);
        if (delay > Duration.zero) {
          await Future<void>.delayed(delay);
        }
      }
    }
    if (lastError != null) {
      throw lastError;
    }
  }

  void _prefetchNextSurahIfEnabled() {
    if (_disposed ||
        !autoAdvance ||
        !isSourceEnabled ||
        !canGoNext ||
        _reciter.isAyahByAyah ||
        _reciter.isDirectSurah) {
      return;
    }
    final nextReciter = _reciter;
    final next = _surahNumber + 1;
    final cacheKey = (nextReciter, next);
    if (_trackCache.containsKey(cacheKey) ||
        _inFlightResolves.containsKey(cacheKey)) {
      return;
    }
    unawaited(
      _resolveValidatedTrackOnce(nextReciter, next).then<void>(
        (_) {},
        onError: (Object error, StackTrace stackTrace) {
          // الجلب المسبق تحسين اختياري ولا يؤثر على حالة السورة الحالية.
          debugPrint(
            'QuranRecitationController: prefetch ${nextReciter.id}:$next failed: $error',
          );
        },
      ),
    );
  }

  Future<void> togglePlayPause() async {
    if (_playback.status == RecitationPlaybackStatus.playing ||
        _playback.status == RecitationPlaybackStatus.loading) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> play() async {
    if (_disposed) {
      return;
    }
    _resumeAfterInterruption = false;
    if (!isSourceEnabled) {
      _keepForegroundWhileLoading = false;
      _playback = _playback.copyWith(
        status: RecitationPlaybackStatus.error,
        errorKind: RecitationErrorKind.sourceUnavailable,
      );
      _safeNotify();
      return;
    }

    if (_playback.status == RecitationPlaybackStatus.playing) {
      return;
    }

    if (_playback.status == RecitationPlaybackStatus.paused &&
        _hasLoadedCurrentUrl) {
      final opId = ++_loadOpId;
      if (onBeforePlay != null) {
        try {
          await onBeforePlay!();
        } catch (_) {
          // المتابعة حتى لو تعذّر تفعيل جلسة الصوت على بيئة اختبار أو منصة غير مدعومة.
        }
      }
      if (_disposed || opId != _loadOpId) {
        return;
      }
      try {
        await _engine.setVolume(_fullVolume);
        await _engine.resume();
        if (_disposed || opId != _loadOpId) {
          return;
        }
        _keepForegroundWhileLoading = false;
        _playback = _playback.copyWith(
          status: RecitationPlaybackStatus.playing,
          errorKind: RecitationErrorKind.none,
        );
        _syncActiveAyahForCurrentPosition();
        _safeNotify();
        _prefetchNextSurahIfEnabled();
      } catch (e) {
        if (_disposed || opId != _loadOpId) {
          return;
        }
        _hasLoadedCurrentUrl = false;
        _keepForegroundWhileLoading = false;
        _playback = _playback.copyWith(
          status: RecitationPlaybackStatus.error,
          errorKind: _classifyError(e),
        );
        _safeNotify();
      }
      return;
    }

    await _loadAndPlayCurrentSurah();
  }

  Future<void> retry() async {
    if (_disposed) {
      return;
    }
    if (_reciter.isAyahByAyah && isAyahByAyahMode) {
      _hasLoadedCurrentUrl = false;
      _resumeAfterInterruption = false;
      final opId = ++_loadOpId;
      _keepForegroundWhileLoading = true;
      _playback = _playback.copyWith(
        status: RecitationPlaybackStatus.loading,
        errorKind: RecitationErrorKind.none,
      );
      _safeNotify();
      if (onBeforePlay != null) {
        try {
          await onBeforePlay!();
        } catch (_) {
          // تجاهل أخطاء جلسة الصوت على البيئات غير المدعومة.
        }
      }
      await _playQueueItemAt(
        _ayahQueueIndex,
        targetReciter: _reciter,
        targetSurah: _surahNumber,
        opId: opId,
      );
      return;
    }
    _trackCache.remove((_reciter, _surahNumber));
    _currentTrackSourceName = null;
    _currentTimestamps = const <AyahTimestamp>[];
    _setActiveAyahRef(null);
    _hasLoadedCurrentUrl = false;
    _resumeAfterInterruption = false;
    await _loadAndPlayCurrentSurah();
  }

  Future<void> _loadAndPlayCurrentSurah({bool stopPrevious = false}) async {
    final targetReciter = _reciter;
    final targetSurah = _surahNumber;
    final opId = ++_loadOpId;
    _keepForegroundWhileLoading = true;
    _playback = _playback.copyWith(
      status: RecitationPlaybackStatus.loading,
      errorKind: RecitationErrorKind.none,
    );
    _safeNotify();

    try {
      if (stopPrevious) {
        try {
          await _engine.stop();
        } catch (_) {
          // تجاهل أخطاء الإيقاف عند تبديل السورة أو القارئ.
        }
        if (_disposed ||
            opId != _loadOpId ||
            _surahNumber != targetSurah ||
            _reciter != targetReciter) {
          return;
        }
      }

      if (onBeforePlay != null) {
        try {
          await onBeforePlay!();
        } catch (_) {
          // تجاهل أخطاء جلسة الصوت على البيئات غير المدعومة.
        }
      }
      if (_disposed ||
          opId != _loadOpId ||
          _surahNumber != targetSurah ||
          _reciter != targetReciter) {
        return;
      }

      if (targetReciter.isAyahByAyah) {
        final queue = buildEveryAyahQueue(
          reciter: targetReciter,
          surahNumber: targetSurah,
          ayahCount: QuranSurahNames.ayahCountFor(targetSurah),
        );
        if (queue.isEmpty) {
          throw const RecitationException(
            RecitationErrorKind.sourceUnavailable,
            'Empty EveryAyah queue',
          );
        }
        _ayahQueue = queue;
        _currentTimestamps = const <AyahTimestamp>[];
        _currentTrackSourceName = targetReciter.sourceName;
        final targetAyah = _pendingStartAyah;
        var startIndex = 0;
        if (targetAyah != null) {
          final matchIndex = queue.indexWhere((i) => i.ayahNumber == targetAyah);
          if (matchIndex >= 0) {
            startIndex = matchIndex;
          }
        }
        await _playQueueItemAt(
          startIndex,
          targetReciter: targetReciter,
          targetSurah: targetSurah,
          opId: opId,
        );
        return;
      }

      if (targetReciter.isDirectSurah) {
        _clearAyahQueue();
        final url = buildArchiveOrgSurahUrl(targetReciter, targetSurah);
        if (url == null) {
          throw const RecitationException(
            RecitationErrorKind.invalidAudioUrl,
            'Invalid direct Archive.org surah URL',
          );
        }
        _currentTrackSourceName = targetReciter.sourceName;
        _currentTimestamps = const <AyahTimestamp>[];
        await _playUrlWithRetry(url, targetReciter, targetSurah, opId);
        if (_disposed ||
            opId != _loadOpId ||
            _surahNumber != targetSurah ||
            _reciter != targetReciter) {
          return;
        }
        _pendingStartAyah = null;
        _hasLoadedCurrentUrl = true;
        _keepForegroundWhileLoading = false;
        _playback = _playback.copyWith(
          status: RecitationPlaybackStatus.playing,
          position: Duration.zero,
          errorKind: RecitationErrorKind.none,
        );
        _syncActiveAyahForCurrentPosition();
        _safeNotify();
        return;
      }

      _clearAyahQueue();
      final track = await _resolveTrackWithRetry(targetReciter, targetSurah, opId);
      if (_disposed ||
          opId != _loadOpId ||
          _surahNumber != targetSurah ||
          _reciter != targetReciter) {
        return;
      }

      final targetAyah = _pendingStartAyah;
      final targetTimestamp = targetAyah != null
          ? findTimestampForAyah(track.timestamps, targetAyah)
          : null;
      var startPosition = targetTimestamp != null
          ? Duration(milliseconds: targetTimestamp.timestampFromMs)
          : Duration.zero;

      _currentTrackSourceName = sanitizeRecitationSource(
        track.sourceName,
        fallback: targetReciter.sourceName,
      );
      _currentTimestamps = track.timestamps;
      await _playUrlWithRetry(track.audioUrl, targetReciter, targetSurah, opId);
      if (_disposed ||
          opId != _loadOpId ||
          _surahNumber != targetSurah ||
          _reciter != targetReciter) {
        return;
      }

      if (startPosition > Duration.zero) {
        try {
          await _engine.seek(startPosition);
        } catch (error) {
          debugPrint(
            'QuranRecitationController: initial seek to ayah $targetAyah failed: $error',
          );
          startPosition = Duration.zero;
        }
        if (_disposed ||
            opId != _loadOpId ||
            _surahNumber != targetSurah ||
            _reciter != targetReciter) {
          return;
        }
      }

      _pendingStartAyah = null;
      _hasLoadedCurrentUrl = true;
      _keepForegroundWhileLoading = false;
      _playback = _playback.copyWith(
        status: RecitationPlaybackStatus.playing,
        position: startPosition,
        errorKind: RecitationErrorKind.none,
      );
      _syncActiveAyahForCurrentPosition();
      _safeNotify();
      _prefetchNextSurahIfEnabled();
    } catch (e) {
      if (_disposed || opId != _loadOpId) {
        return;
      }
      _trackCache.remove((targetReciter, targetSurah));
      _currentTrackSourceName = null;
      _currentTimestamps = const <AyahTimestamp>[];
      _setActiveAyahRef(null);
      _hasLoadedCurrentUrl = false;
      _keepForegroundWhileLoading = false;
      _playback = _playback.copyWith(
        status: RecitationPlaybackStatus.error,
        errorKind: _classifyError(e),
      );
      _safeNotify();
    }
  }

  Future<void> pause({bool fromInterruption = false}) async {
    if (_disposed) {
      return;
    }
    if (!fromInterruption) {
      _resumeAfterInterruption = false;
    }
    final wasLoading = _playback.status == RecitationPlaybackStatus.loading;
    final opId = ++_loadOpId;
    if (wasLoading) {
      _hasLoadedCurrentUrl = false;
      _keepForegroundWhileLoading = false;
      _playback = _playback.copyWith(
        status: RecitationPlaybackStatus.idle,
        errorKind: RecitationErrorKind.none,
      );
      _safeNotify();
      try {
        await _engine.stop();
      } catch (_) {
        // تجاهل أخطاء الإيقاف عند إلغاء التحميل.
      }
      return;
    }

    if (_playback.status != RecitationPlaybackStatus.playing) {
      return;
    }
    try {
      await _engine.pause();
      if (_disposed || opId != _loadOpId) {
        return;
      }
      _keepForegroundWhileLoading = false;
      _playback = _playback.copyWith(
        status: RecitationPlaybackStatus.paused,
        errorKind: RecitationErrorKind.none,
      );
      _safeNotify();
    } catch (e) {
      if (_disposed || opId != _loadOpId) {
        return;
      }
      _keepForegroundWhileLoading = false;
      _playback = _playback.copyWith(
        status: RecitationPlaybackStatus.error,
        errorKind: _classifyError(e),
      );
      _safeNotify();
    }
  }

  /// إيقاف مؤقت فوري عند نزع السماعة أو فصل البلوتوث دون استئناف تلقائي.
  Future<void> handleBecomingNoisy() async {
    _resumeAfterInterruption = false;
    await pause();
  }

  /// معالجة المقاطعات الصوتية مثل المكالمات أو تنبيهات التطبيقات الأخرى.
  Future<void> handleAudioInterruption({
    required bool begin,
    required bool duck,
  }) async {
    if (_disposed) {
      return;
    }
    if (begin) {
      if (duck) {
        try {
          await _engine.setVolume(_duckVolume);
        } catch (_) {
          // تجاهل أخطاء خفض الصوت على المنصات غير المدعومة.
        }
        return;
      }
      _resumeAfterInterruption =
          _playback.status == RecitationPlaybackStatus.playing;
      await pause(fromInterruption: true);
    } else {
      if (duck) {
        try {
          await _engine.setVolume(_fullVolume);
        } catch (_) {
          // تجاهل أخطاء استعادة الصوت.
        }
        return;
      }
      if (_resumeAfterInterruption) {
        _resumeAfterInterruption = false;
        await play();
      }
    }
  }

  Future<void> stop() async {
    if (_disposed) {
      return;
    }
    ++_loadOpId;
    _pendingStartAyah = null;
    _clearAyahQueue();
    _hasLoadedCurrentUrl = false;
    _resumeAfterInterruption = false;
    _keepForegroundWhileLoading = false;
    _setActiveAyahRef(null);
    _playback = RecitationPlaybackState.initial;
    _safeNotify();
    try {
      await _engine.setVolume(_fullVolume);
      await _engine.stop();
    } catch (_) {
      // تجاهل أخطاء الإيقاف عند إغلاق الإشعار.
    }
    if (onAfterStop != null) {
      try {
        await onAfterStop!();
      } catch (_) {
        // تجاهل أخطاء تحرير جلسة الصوت.
      }
    }
  }

  Future<void> seek(Duration position) async {
    if (_disposed || !_hasLoadedCurrentUrl) {
      return;
    }
    var target = position < Duration.zero ? Duration.zero : position;
    if (_playback.duration > Duration.zero && target > _playback.duration) {
      target = _playback.duration;
    }
    _playback = _playback.copyWith(position: target);
    _syncActiveAyahForCurrentPosition();
    _safeNotify();
    try {
      await _engine.seek(target);
    } catch (e) {
      if (_disposed) {
        return;
      }
      _playback = _playback.copyWith(
        status: RecitationPlaybackStatus.error,
        errorKind: _classifyError(e),
      );
      _safeNotify();
    }
  }

  Future<void> _switchAdjacentSurah(
    int target, {
    bool stopPrevious = true,
  }) async {
    final fallbackName = QuranSurahNames.nameFor(target);
    final switchSeq = _surahSwitchSeq + 1;
    final syncFuture = _onChangeSurah?.call(target);
    if (syncFuture != null) {
      unawaited(
        syncFuture.then((resolvedName) {
          if (_disposed ||
              switchSeq != _surahSwitchSeq ||
              _surahNumber != target) {
            return;
          }
          final trimmed = resolvedName?.trim() ?? '';
          if (trimmed.isNotEmpty && trimmed != _surahName) {
            _surahName = trimmed;
            _safeNotify();
          }
        }).catchError((Object error, StackTrace stackTrace) {
          debugPrint(
            'QuranRecitationController: screen surah sync failed: $error',
          );
        }),
      );
    }
    await switchSurah(
      target,
      surahName: fallbackName,
      autoPlay: true,
      stopPrevious: stopPrevious,
    );
  }

  Future<void> previousSurah() async {
    if (!canGoPrevious || _disposed) {
      return;
    }
    await _switchAdjacentSurah(_surahNumber - 1);
  }

  Future<void> nextSurah() async {
    if (!canGoNext || _disposed) {
      return;
    }
    await _switchAdjacentSurah(_surahNumber + 1);
  }

  Future<void> switchSurah(
    int newSurahNumber, {
    String? surahName,
    bool autoPlay = false,
    bool stopPrevious = true,
  }) async {
    if (_disposed) {
      return;
    }
    final clamped = newSurahNumber.clamp(1, 114);
    ++_surahSwitchSeq;
    ++_loadOpId;
    _pendingStartAyah = null;
    _clearAyahQueue();
    _surahNumber = clamped;
    _surahName = surahName != null && surahName.trim().isNotEmpty
        ? surahName.trim()
        : QuranSurahNames.nameFor(clamped);
    _currentTrackSourceName = null;
    _currentTimestamps = const <AyahTimestamp>[];
    _setActiveAyahRef(null);
    _hasLoadedCurrentUrl = false;
    _resumeAfterInterruption = false;

    if (autoPlay) {
      if (!isSourceEnabled) {
        _keepForegroundWhileLoading = false;
        _playback = RecitationPlaybackState.initial.copyWith(
          status: RecitationPlaybackStatus.error,
          errorKind: RecitationErrorKind.sourceUnavailable,
        );
        _safeNotify();
        try {
          await _engine.stop();
        } catch (_) {
          // تجاهل أخطاء الإيقاف عند تبديل السورة.
        }
        return;
      }
      // الانتقال مباشرةً إلى حالة التحميل دون المرور بـ idle لإبقاء خدمة الخلفية فعّالة.
      _keepForegroundWhileLoading = true;
      _playback = const RecitationPlaybackState(
        status: RecitationPlaybackStatus.loading,
        position: Duration.zero,
        duration: Duration.zero,
        errorKind: RecitationErrorKind.none,
      );
      _safeNotify();
      await _loadAndPlayCurrentSurah(stopPrevious: stopPrevious);
      return;
    }

    _keepForegroundWhileLoading = false;
    _playback = RecitationPlaybackState.initial;
    _safeNotify();
    try {
      await _engine.stop();
    } catch (_) {
      // تجاهل أخطاء الإيقاف عند تبديل السورة.
    }
  }

  /// يبدّل القارئ ويحفظ الاختيار ويوقف الصوت الحالي ثم يحمّل القارئ الجديد من نفس الآية إن كانت متاحة.
  Future<void> selectReciter(
    RecitationReciter next, {
    bool autoPlay = true,
  }) async {
    if (_disposed || next == _reciter) {
      return;
    }
    final preservedAyah = autoPlay && isActive
        ? (_pendingStartAyah ?? _currentAyahNumberForSwitch())
        : null;
    _pendingStartAyah = preservedAyah;
    _clearAyahQueue();
    _reciter = next;
    ++_loadOpId;
    _currentTrackSourceName = null;
    _currentTimestamps = const <AyahTimestamp>[];
    _setActiveAyahRef(null);
    _hasLoadedCurrentUrl = false;
    _resumeAfterInterruption = false;

    final persistCallback = onReciterChanged;
    if (persistCallback != null) {
      unawaited(
        persistCallback(next).catchError((Object error, StackTrace stackTrace) {
          debugPrint(
            'QuranRecitationController: saving reciter ${next.id} failed: $error',
          );
        }),
      );
    }

    if (autoPlay) {
      if (!isSourceEnabled) {
        _pendingStartAyah = null;
        _keepForegroundWhileLoading = false;
        _playback = RecitationPlaybackState.initial.copyWith(
          status: RecitationPlaybackStatus.error,
          errorKind: RecitationErrorKind.sourceUnavailable,
        );
        _safeNotify();
        try {
          await _engine.stop();
        } catch (_) {
          // تجاهل أخطاء الإيقاف عند تبديل القارئ.
        }
        return;
      }
      _keepForegroundWhileLoading = true;
      _playback = const RecitationPlaybackState(
        status: RecitationPlaybackStatus.loading,
        position: Duration.zero,
        duration: Duration.zero,
        errorKind: RecitationErrorKind.none,
      );
      _safeNotify();
      await _loadAndPlayCurrentSurah(stopPrevious: true);
      return;
    }

    _pendingStartAyah = null;
    _keepForegroundWhileLoading = false;
    _playback = RecitationPlaybackState.initial;
    _safeNotify();
    try {
      await _engine.stop();
    } catch (_) {
      // تجاهل أخطاء الإيقاف عند تبديل القارئ.
    }
  }

  @override
  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    ++_loadOpId;
    ++_surahSwitchSeq;
    _onChangeSurah = null;
    unawaited(_positionSub?.cancel());
    unawaited(_durationSub?.cancel());
    unawaited(_completeSub?.cancel());
    activeAyahRefNotifier.dispose();
    unawaited(_engine.dispose());
    super.dispose();
  }
}
