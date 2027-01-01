import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'quran_models.dart';
import 'quran_recitation_contracts.dart';

/// متحكّم تشغيل التلاوة عبر الإنترنت (سورة كاملة لكل ملف، بدون تنزيل).
/// يدعم التشغيل في الخلفية والانتقال التلقائي للسورة التالية والتعامل مع المكالمات ونزع السماعة.
class QuranRecitationController extends ChangeNotifier {
  QuranRecitationController({
    required int surahNumber,
    String surahName = '',
    QuranRecitationSource? source,
    QuranAudioEngine? engine,
    Future<String?> Function(int surahNumber)? onChangeSurah,
    this.autoAdvance = true,
    this.onBeforePlay,
    this.onAfterStop,
  })  : _surahNumber = surahNumber.clamp(1, 114),
        _surahName = surahName.trim().isNotEmpty
            ? surahName.trim()
            : QuranSurahNames.nameFor(surahNumber.clamp(1, 114)),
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

  /// رد نداء اختياري لتفعيل جلسة الصوت قبل بدء التشغيل.
  final Future<void> Function()? onBeforePlay;

  /// رد نداء اختياري لتحرير جلسة الصوت عند الإيقاف الكامل.
  final Future<void> Function()? onAfterStop;

  Future<String?> Function(int surahNumber)? _onChangeSurah;

  final Map<int, String> _urlCache = <int, String>{};
  int _surahNumber;
  String _surahName;
  RecitationPlaybackState _playback = RecitationPlaybackState.initial;
  bool _hasLoadedCurrentUrl = false;
  bool _resumeAfterInterruption = false;
  int _loadOpId = 0;
  bool _disposed = false;

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<void>? _completeSub;

  int get surahNumber => _surahNumber;
  String get surahName => _surahName;
  QuranRecitationSource get source => _source;
  RecitationPlaybackState get playback => _playback;

  bool get isSourceEnabled => _source.info.isEnabled;
  bool get isPlaying => _playback.status == RecitationPlaybackStatus.playing;
  bool get isLoading => _playback.status == RecitationPlaybackStatus.loading;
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
    _hasLoadedCurrentUrl = false;
    _resumeAfterInterruption = false;
    if (autoAdvance && canGoNext) {
      unawaited(nextSurah());
      return;
    }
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

    if (onBeforePlay != null) {
      try {
        await onBeforePlay!();
      } catch (_) {
        // المتابعة حتى لو تعذّر تفعيل جلسة الصوت على بيئة اختبار أو منصة غير مدعومة.
      }
    }
    if (_disposed) {
      return;
    }

    if (_playback.status == RecitationPlaybackStatus.paused &&
        _hasLoadedCurrentUrl) {
      final opId = ++_loadOpId;
      try {
        await _engine.setVolume(_fullVolume);
        await _engine.resume();
        if (_disposed || opId != _loadOpId) {
          return;
        }
        _playback = _playback.copyWith(
          status: RecitationPlaybackStatus.playing,
          errorKind: RecitationErrorKind.none,
        );
        _safeNotify();
      } catch (e) {
        if (_disposed || opId != _loadOpId) {
          return;
        }
        _hasLoadedCurrentUrl = false;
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
    _urlCache.remove(_surahNumber);
    _hasLoadedCurrentUrl = false;
    _resumeAfterInterruption = false;
    await _loadAndPlayCurrentSurah();
  }

  Future<void> _loadAndPlayCurrentSurah() async {
    final targetSurah = _surahNumber;
    final opId = ++_loadOpId;
    _playback = _playback.copyWith(
      status: RecitationPlaybackStatus.loading,
      errorKind: RecitationErrorKind.none,
    );
    _safeNotify();

    try {
      var url = _urlCache[targetSurah];
      if (url == null) {
        url = await _source.resolveAudioUrl(targetSurah);
        if (_disposed || opId != _loadOpId || _surahNumber != targetSurah) {
          return;
        }
        final validated = validateHttpsAudioUrl(url);
        if (validated == null) {
          throw const RecitationException(
            RecitationErrorKind.invalidAudioUrl,
            'Non-HTTPS audio URL rejected',
          );
        }
        url = validated;
        _urlCache[targetSurah] = url;
      }

      if (onBeforePlay != null) {
        try {
          await onBeforePlay!();
        } catch (_) {
          // تجاهل أخطاء جلسة الصوت على البيئات غير المدعومة.
        }
      }
      if (_disposed || opId != _loadOpId || _surahNumber != targetSurah) {
        return;
      }
      await _engine.setVolume(_fullVolume);
      await _engine.playUrl(url);
      if (_disposed || opId != _loadOpId || _surahNumber != targetSurah) {
        return;
      }
      _hasLoadedCurrentUrl = true;
      _playback = _playback.copyWith(
        status: RecitationPlaybackStatus.playing,
        errorKind: RecitationErrorKind.none,
      );
      _safeNotify();
    } catch (e) {
      if (_disposed || opId != _loadOpId) {
        return;
      }
      _urlCache.remove(targetSurah);
      _hasLoadedCurrentUrl = false;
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
      _playback = _playback.copyWith(
        status: RecitationPlaybackStatus.paused,
        errorKind: RecitationErrorKind.none,
      );
      _safeNotify();
    } catch (e) {
      if (_disposed || opId != _loadOpId) {
        return;
      }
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
    _hasLoadedCurrentUrl = false;
    _resumeAfterInterruption = false;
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

  Future<void> previousSurah() async {
    if (!canGoPrevious || _disposed) {
      return;
    }
    final target = _surahNumber - 1;
    final opId = ++_loadOpId;
    final resolvedName = await _onChangeSurah?.call(target);
    if (_disposed || opId != _loadOpId) {
      return;
    }
    final effectiveName =
        resolvedName != null && resolvedName.trim().isNotEmpty
            ? resolvedName.trim()
            : QuranSurahNames.nameFor(target);
    await switchSurah(
      target,
      surahName: effectiveName,
      autoPlay: true,
    );
  }

  Future<void> nextSurah() async {
    if (!canGoNext || _disposed) {
      return;
    }
    final target = _surahNumber + 1;
    final opId = ++_loadOpId;
    final resolvedName = await _onChangeSurah?.call(target);
    if (_disposed || opId != _loadOpId) {
      return;
    }
    final effectiveName =
        resolvedName != null && resolvedName.trim().isNotEmpty
            ? resolvedName.trim()
            : QuranSurahNames.nameFor(target);
    await switchSurah(
      target,
      surahName: effectiveName,
      autoPlay: true,
    );
  }

  Future<void> switchSurah(
    int newSurahNumber, {
    String? surahName,
    bool autoPlay = false,
  }) async {
    if (_disposed) {
      return;
    }
    final clamped = newSurahNumber.clamp(1, 114);
    ++_loadOpId;
    _surahNumber = clamped;
    _surahName = surahName != null && surahName.trim().isNotEmpty
        ? surahName.trim()
        : QuranSurahNames.nameFor(clamped);
    _hasLoadedCurrentUrl = false;
    _resumeAfterInterruption = false;
    _playback = RecitationPlaybackState.initial;
    _safeNotify();
    try {
      await _engine.stop();
    } catch (_) {
      // تجاهل أخطاء الإيقاف عند تبديل السورة.
    }
    if (autoPlay && !_disposed) {
      await play();
    }
  }

  @override
  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    ++_loadOpId;
    _onChangeSurah = null;
    unawaited(_positionSub?.cancel());
    unawaited(_durationSub?.cancel());
    unawaited(_completeSub?.cancel());
    unawaited(_engine.dispose());
    super.dispose();
  }
}
