import 'dart:async';
import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../notifications/prayer_notification_service.dart';
import 'audioplayers_engine.dart';
import 'quran_models.dart';
import 'quran_recitation_contracts.dart';
import 'quran_recitation_controller.dart';
import 'quran_service.dart';

/// معالج الوسائط في الخلفية وعلى شاشة القفل مع إشعار الوسائط وأزرار السماعة.
class QuranRecitationAudioHandler extends BaseAudioHandler with SeekHandler {
  QuranRecitationAudioHandler(this.controller) {
    controller.addListener(_syncFromController);
    _syncFromController();
  }

  final QuranRecitationController controller;
  int? _lastMediaSurah;
  String? _lastMediaReciterId;
  String? _lastMediaSource;
  String? _lastMediaTitle;
  Duration? _lastMediaDuration;
  AudioProcessingState? _lastProcessingState;
  bool? _lastPlaying;
  bool? _lastLoading;
  Duration? _lastEmittedPosition;
  DateTime? _lastEmitTime;

  static const Duration _positionJumpThreshold = Duration(milliseconds: 1500);
  static const Duration _periodicSyncInterval = Duration(seconds: 15);

  void _syncFromController() {
    final surahNum = controller.surahNumber;
    final entry = controller.activeReciterEntry;
    final sourceName = controller.currentSourceName;
    final rawName = controller.surahName.trim();
    final displaySurahName = QuranService.normalizeDisplaySurahName(
      surahNum,
      rawName.isNotEmpty ? rawName : QuranSurahNames.nameFor(surahNum),
    );
    final title = 'سورة $displaySurahName';
    final state = controller.playback;
    final duration = state.duration > Duration.zero ? state.duration : null;

    final mediaChanged = _lastMediaSurah != surahNum ||
        _lastMediaReciterId != entry.id ||
        _lastMediaSource != sourceName ||
        _lastMediaTitle != title ||
        _lastMediaDuration != duration;
    if (mediaChanged) {
      _lastMediaSurah = surahNum;
      _lastMediaReciterId = entry.id;
      _lastMediaSource = sourceName;
      _lastMediaTitle = title;
      _lastMediaDuration = duration;
      mediaItem.add(
        MediaItem(
          id: 'surah_${entry.id}_$surahNum',
          title: title,
          displayTitle: title,
          artist: entry.shortName,
          displaySubtitle: entry.shortName,
          album: 'القرآن الكريم • $sourceName',
          duration: duration,
        ),
      );
    }

    final isPlaying = state.status == RecitationPlaybackStatus.playing;
    final isLoading = state.status == RecitationPlaybackStatus.loading;
    final keepPlayingState =
        isPlaying || (isLoading && controller.isTransitioningToPlay);
    final processingState = switch (state.status) {
      RecitationPlaybackStatus.loading => AudioProcessingState.loading,
      RecitationPlaybackStatus.playing ||
      RecitationPlaybackStatus.paused =>
        AudioProcessingState.ready,
      RecitationPlaybackStatus.error => AudioProcessingState.error,
      RecitationPlaybackStatus.idle => AudioProcessingState.idle,
    };

    var clampedPosition =
        state.position < Duration.zero ? Duration.zero : state.position;
    if (duration != null && clampedPosition > duration) {
      clampedPosition = duration;
    }

    final now = DateTime.now();
    final stateChanged = mediaChanged ||
        _lastProcessingState != processingState ||
        _lastPlaying != keepPlayingState ||
        _lastLoading != isLoading;

    final shouldEmitPositionTick = _shouldEmitPositionUpdate(
      clampedPosition: clampedPosition,
      now: now,
      isPlaying: isPlaying,
    );

    if (!stateChanged && !shouldEmitPositionTick) {
      return;
    }

    _lastProcessingState = processingState;
    _lastPlaying = keepPlayingState;
    _lastLoading = isLoading;
    _lastEmittedPosition = clampedPosition;
    _lastEmitTime = now;

    playbackState.add(
      PlaybackState(
        controls: <MediaControl>[
          MediaControl.skipToPrevious,
          if (isPlaying || isLoading) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const <MediaAction>{
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
          MediaAction.playPause,
          MediaAction.play,
          MediaAction.pause,
          MediaAction.stop,
          MediaAction.skipToPrevious,
          MediaAction.skipToNext,
        },
        androidCompactActionIndices: const <int>[0, 1, 2],
        processingState: processingState,
        playing: keepPlayingState,
        updatePosition: clampedPosition,
        bufferedPosition: clampedPosition,
        speed: isPlaying ? 1.0 : 0.0,
      ),
    );
  }

  bool _shouldEmitPositionUpdate({
    required Duration clampedPosition,
    required DateTime now,
    required bool isPlaying,
  }) {
    final prevPos = _lastEmittedPosition;
    final prevTime = _lastEmitTime;
    if (prevPos == null || prevTime == null) {
      return true;
    }
    if (prevPos == Duration.zero && clampedPosition > Duration.zero) {
      return true;
    }
    final elapsed = now.difference(prevTime);
    final expectedPos = isPlaying ? prevPos + elapsed : prevPos;
    final drift = (clampedPosition - expectedPos).abs();
    if (drift >= _positionJumpThreshold) {
      return true;
    }
    if (isPlaying && elapsed >= _periodicSyncInterval) {
      return true;
    }
    return false;
  }

  @override
  Future<void> play() => controller.play();

  @override
  Future<void> pause() => controller.pause();

  @override
  Future<void> stop() async {
    await controller.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => controller.seek(position);

  @override
  Future<void> skipToPrevious() => controller.previousSurah();

  @override
  Future<void> skipToNext() => controller.nextSurah();

  @override
  Future<void> onTaskRemoved() async {
    if (!controller.isPlaying && !controller.isLoading) {
      await stop();
    }
  }

  void detach() {
    controller.removeListener(_syncFromController);
  }
}

/// خدمة مشتركة على مستوى التطبيق لإدارة مشغّل التلاوة في الخلفية وجلسة الصوت.
class QuranRecitationService {
  QuranRecitationService._();

  static final QuranRecitationService instance = QuranRecitationService._();

  static const String notificationChannelId = 'com.dawhatalwilayah.recitation';
  static const String notificationIconResource = 'drawable/ic_stat_recitation';
  static const String reciterPrefsKey = 'quran_recitation_reciter';
  static const String reciterFilterPrefsKey = 'quran_recitation_reciter_filter';
  static const String remoteRecitersCacheKey =
      'quran_recitation_remote_reciters_v1';

  static Future<RecitationReciter> loadSavedReciter() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return RecitationReciter.fromId(prefs.getString(reciterPrefsKey));
    } catch (error, stackTrace) {
      debugPrint(
        'QuranRecitationService: loadSavedReciter failed: $error\n$stackTrace',
      );
      return RecitationReciter.defaultReciter;
    }
  }

  static Future<String> loadSavedReciterId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return sanitizeReciterId(prefs.getString(reciterPrefsKey)) ??
          RecitationReciter.defaultReciter.id;
    } catch (error, stackTrace) {
      debugPrint(
        'QuranRecitationService: loadSavedReciterId failed: $error\n$stackTrace',
      );
      return RecitationReciter.defaultReciter.id;
    }
  }

  static Future<void> saveReciter(RecitationReciter reciter) =>
      saveReciterId(reciter.id);

  static Future<void> saveReciterId(String reciterId) async {
    final validId = sanitizeReciterId(reciterId);
    if (validId == null) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(reciterPrefsKey, validId);
    } catch (error, stackTrace) {
      debugPrint(
        'QuranRecitationService: saveReciterId failed: $error\n$stackTrace',
      );
    }
  }

  static Future<List<ReciterCatalogEntry>> loadSavedRemoteReciters() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(remoteRecitersCacheKey);
      if (raw == null || raw.isEmpty ||
          raw.length > QuranFoundationRecitationSource.maxResponseBytes) {
        return const <ReciterCatalogEntry>[];
      }
      return parseRemoteReciters(jsonDecode(raw));
    } catch (error, stackTrace) {
      debugPrint(
        'QuranRecitationService: loadSavedRemoteReciters failed: $error\n$stackTrace',
      );
      return const <ReciterCatalogEntry>[];
    }
  }

  static Future<void> saveRemoteReciters(
    List<ReciterCatalogEntry> remoteReciters,
  ) async {
    try {
      final payload = jsonEncode(<String, Object>{
        'reciters': <Map<String, Object?>>[
          for (final entry in remoteReciters)
            if (entry.isRemote &&
                (entry.urlTemplate == null ||
                    validateHttpsUrlTemplate(entry.urlTemplate) != null))
              entry.toJson(),
        ],
      });
      if (payload.length > QuranFoundationRecitationSource.maxResponseBytes) {
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(remoteRecitersCacheKey, payload);
    } catch (error, stackTrace) {
      debugPrint(
        'QuranRecitationService: saveRemoteReciters failed: $error\n$stackTrace',
      );
    }
  }

  static Future<ReciterTimingFilter> loadSavedReciterFilter() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return ReciterTimingFilter.fromId(
        prefs.getString(reciterFilterPrefsKey),
      );
    } catch (error, stackTrace) {
      debugPrint(
        'QuranRecitationService: loadSavedReciterFilter failed: $error\n$stackTrace',
      );
      return ReciterTimingFilter.defaultFilter;
    }
  }

  static Future<void> saveReciterFilter(ReciterTimingFilter filter) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(reciterFilterPrefsKey, filter.id);
    } catch (error, stackTrace) {
      debugPrint(
        'QuranRecitationService: saveReciterFilter failed: $error\n$stackTrace',
      );
    }
  }

  QuranRecitationController? _controller;
  QuranRecitationAudioHandler? _handler;
  Future<QuranRecitationController>? _initFuture;
  AudioSession? _audioSession;
  StreamSubscription<void>? _noisySub;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;
  bool _audioServiceInitAttempted = false;
  bool _notificationPermissionRequested = false;
  Object? _lastInitError;

  QuranRecitationController? get activeController => _controller;

  /// يشير إلى نجاح تهيئة `AudioService` وربط إشعار الوسائط.
  bool get isMediaServiceReady => _handler != null;

  /// آخر خطأ حدث أثناء تهيئة `AudioService` (إن وُجد).
  Object? get lastInitError => _lastInitError;

  Future<QuranRecitationController> ensureController({
    required int initialSurahNumber,
    required String initialSurahName,
  }) async {
    final existing = _controller;
    if (existing != null) {
      if (!existing.isActive) {
        await existing.switchSurah(
          initialSurahNumber,
          surahName: initialSurahName,
        );
      }
      return existing;
    }

    final pending = _initFuture;
    if (pending != null) {
      return pending;
    }

    final future = _initialize(
      initialSurahNumber: initialSurahNumber,
      initialSurahName: initialSurahName,
    );
    _initFuture = future;
    try {
      return await future;
    } finally {
      _initFuture = null;
    }
  }

  Future<void> _requestNotificationPermissionOnce() async {
    if (_notificationPermissionRequested) {
      return;
    }
    _notificationPermissionRequested = true;
    try {
      await PrayerNotificationService.requestNotificationPermissionOnly();
    } catch (error, stackTrace) {
      debugPrint(
        'QuranRecitationService: POST_NOTIFICATIONS request failed: $error\n$stackTrace',
      );
    }
  }

  Future<void> _setupAudioSession(QuranRecitationController controller) async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      _audioSession = session;
      await _noisySub?.cancel();
      await _interruptionSub?.cancel();
      _noisySub = session.becomingNoisyEventStream.listen((_) {
        unawaited(controller.handleBecomingNoisy());
      });
      _interruptionSub = session.interruptionEventStream.listen((event) {
        unawaited(
          controller.handleAudioInterruption(
            begin: event.begin,
            duck: event.type == AudioInterruptionType.duck,
          ),
        );
      });
    } catch (error, stackTrace) {
      // في بيئات الاختبار أو المنصات غير المدعومة يستمر التشغيل بدون audio_session.
      debugPrint(
        'QuranRecitationService: audio_session setup failed: $error\n$stackTrace',
      );
    }
  }

  Future<void> _initAudioService(QuranRecitationController controller) async {
    if (_audioServiceInitAttempted || _handler != null) {
      return;
    }
    _audioServiceInitAttempted = true;
    try {
      final handler = await AudioService.init(
        builder: () => QuranRecitationAudioHandler(controller),
        config: const AudioServiceConfig(
          androidNotificationChannelId: notificationChannelId,
          androidNotificationChannelName: 'تلاوة القرآن الكريم',
          androidNotificationChannelDescription:
              'التحكم في تشغيل التلاوة في الخلفية وعلى شاشة القفل',
          androidNotificationIcon: notificationIconResource,
          androidNotificationOngoing: false,
          androidStopForegroundOnPause: false,
          androidNotificationClickStartsActivity: true,
          androidResumeOnClick: true,
        ),
      );
      _handler = handler;
      _lastInitError = null;
    } catch (error, stackTrace) {
      _handler = null;
      _lastInitError = error;
      debugPrint(
        'QuranRecitationService: AudioService.init FAILED — '
        'media notification will not appear: $error\n$stackTrace',
      );
    }
  }

  Future<QuranRecitationController> _initialize({
    required int initialSurahNumber,
    required String initialSurahName,
  }) async {
    final savedRemoteReciters = await loadSavedRemoteReciters();
    final savedReciterId = await loadSavedReciterId();
    final savedFilter = await loadSavedReciterFilter();
    final controller = QuranRecitationController(
      surahNumber: initialSurahNumber,
      surahName: initialSurahName,
      initialReciterId: savedReciterId,
      initialRemoteReciters: savedRemoteReciters,
      initialReciterFilter: savedFilter,
      onReciterChanged: saveReciter,
      onReciterIdChanged: saveReciterId,
      onReciterFilterChanged: saveReciterFilter,
      onRemoteRecitersUpdated: saveRemoteReciters,
      source: const QuranFoundationRecitationSource(),
      engine: AudioplayersQuranEngine(),
      maxTransientRetries: 2,
      retryBaseDelay: const Duration(milliseconds: 600),
      onBeforePlay: () async {
        await _requestNotificationPermissionOnce();
        await _audioSession?.setActive(true);
      },
      onAfterStop: () async {
        await _audioSession?.setActive(false);
      },
    );

    await _setupAudioSession(controller);
    await _initAudioService(controller);

    _controller = controller;
    unawaited(controller.refreshRecitersCatalog());
    return controller;
  }

  Future<void> stopAndRelease() async {
    final handler = _handler;
    final controller = _controller;
    _handler = null;
    _controller = null;
    handler?.detach();
    await _noisySub?.cancel();
    _noisySub = null;
    await _interruptionSub?.cancel();
    _interruptionSub = null;
    if (handler != null) {
      await handler.stop();
    } else if (controller != null) {
      await controller.stop();
    }
    controller?.dispose();
  }
}
