import 'dart:async';

import 'package:audioplayers/audioplayers.dart';

import 'quran_recitation_contracts.dart';

/// تنفيذ محرّك الصوت باستخدام حزمة audioplayers (تشغيل عبر الإنترنت فقط).
/// يترك إدارة التركيز الصوتي لحزمة audio_session حتى لا يتعارضا.
/// يدعم تجهيز الملف التالي مسبقاً عبر مشغّل احتياطي يُنشأ عند الحاجة فقط لتقليل الفجوة بين الآيات.
class AudioplayersQuranEngine implements PreloadableQuranAudioEngine {
  AudioplayersQuranEngine({AudioPlayer? player})
      : _player = player ?? AudioPlayer() {
    _bindActivePlayer(_player);
  }

  static final AudioContext _audioContext = AudioContext(
    android: const AudioContextAndroid(
      isSpeakerphoneOn: false,
      stayAwake: true,
      contentType: AndroidContentType.music,
      usageType: AndroidUsageType.media,
      audioFocus: AndroidAudioFocus.none,
    ),
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.playback,
      options: const <AVAudioSessionOptions>{
        AVAudioSessionOptions.allowBluetooth,
        AVAudioSessionOptions.allowAirPlay,
      },
    ),
  );

  AudioPlayer _player;
  AudioPlayer? _standbyPlayer;
  String? _preloadedUrl;
  final Set<AudioPlayer> _configuredPlayers = <AudioPlayer>{};
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _durationController =
      StreamController<Duration>.broadcast();
  final StreamController<void> _completeController =
      StreamController<void>.broadcast();
  StreamSubscription<Duration>? _activePositionSub;
  StreamSubscription<Duration>? _activeDurationSub;
  StreamSubscription<void>? _activeCompleteSub;
  double _volume = 1.0;
  bool _disposed = false;

  @override
  Stream<Duration> get onPositionChanged => _positionController.stream;

  @override
  Stream<Duration> get onDurationChanged => _durationController.stream;

  @override
  Stream<void> get onComplete => _completeController.stream;

  void _bindActivePlayer(AudioPlayer player) {
    unawaited(_activePositionSub?.cancel());
    unawaited(_activeDurationSub?.cancel());
    unawaited(_activeCompleteSub?.cancel());
    _activePositionSub = player.onPositionChanged.listen((pos) {
      if (!_disposed && !_positionController.isClosed) {
        _positionController.add(pos);
      }
    });
    _activeDurationSub = player.onDurationChanged.listen(_emitDuration);
    _activeCompleteSub = player.onPlayerComplete.listen((_) {
      if (!_disposed && !_completeController.isClosed) {
        _completeController.add(null);
      }
    });
  }

  void _emitDuration(Duration duration) {
    if (_disposed || _durationController.isClosed) {
      return;
    }
    if (duration > Duration.zero) {
      _durationController.add(duration);
    }
  }

  Future<void> _publishCurrentDuration() async {
    if (_disposed) {
      return;
    }
    try {
      final current = await _player.getDuration();
      if (current != null && current > Duration.zero) {
        _emitDuration(current);
      }
    } catch (_) {
      // تجاهل الأخطاء على المنصات أو الحالات التي لا تتوفر فيها المدة بعد.
    }
  }

  Future<void> _ensureContext(AudioPlayer player) async {
    if (_configuredPlayers.contains(player) || _disposed) {
      return;
    }
    _configuredPlayers.add(player);
    try {
      await player.setAudioContext(_audioContext);
    } catch (_) {
      // تجاهل الأخطاء على المنصات التي لا تدعم ضبط سياق الصوت.
    }
  }

  @override
  Future<void> preloadUrl(String httpsUrl) async {
    if (_disposed) {
      return;
    }
    final validated = validateHttpsAudioUrl(httpsUrl);
    if (validated == null || _preloadedUrl == validated) {
      return;
    }
    final standby = _standbyPlayer ?? AudioPlayer();
    _standbyPlayer = standby;
    try {
      await _ensureContext(standby);
      await standby.setReleaseMode(ReleaseMode.stop);
      await standby.setSourceUrl(validated);
      if (_disposed) {
        return;
      }
      _preloadedUrl = validated;
    } catch (_) {
      _preloadedUrl = null;
      // التجهيز المسبق تحسين اختياري؛ عند الفشل سيُحمَّل الرابط بالمسار الاعتيادي مع إعادة المحاولة.
    }
  }

  @override
  Future<void> playUrl(String httpsUrl) async {
    if (_disposed) {
      return;
    }
    final validated = validateHttpsAudioUrl(httpsUrl);
    if (validated == null) {
      throw const RecitationException(
        RecitationErrorKind.invalidAudioUrl,
        'Rejected non-HTTPS or invalid audio URL',
      );
    }

    final standby = _standbyPlayer;
    if (standby != null && _preloadedUrl == validated) {
      final previous = _player;
      _player = standby;
      _standbyPlayer = previous;
      _preloadedUrl = null;
      _bindActivePlayer(_player);
      try {
        await previous.stop();
      } catch (_) {
        // تجاهل أخطاء إيقاف المشغّل السابق أثناء التبديل السلس.
      }
      await _player.setVolume(_volume);
      await _player.resume();
      await _publishCurrentDuration();
      return;
    }

    await _ensureContext(_player);
    await _player.setVolume(_volume);
    await _player.play(UrlSource(validated));
    await _publishCurrentDuration();
  }

  @override
  Future<void> resume() async {
    if (_disposed) {
      return;
    }
    await _ensureContext(_player);
    await _player.resume();
    await _publishCurrentDuration();
  }

  @override
  Future<void> pause() async {
    if (_disposed) {
      return;
    }
    await _player.pause();
  }

  @override
  Future<void> stop() async {
    if (_disposed) {
      return;
    }
    _preloadedUrl = null;
    await _player.stop();
    final standby = _standbyPlayer;
    if (standby != null) {
      try {
        await standby.stop();
      } catch (_) {
        // تجاهل أخطاء إيقاف المشغّل الاحتياطي.
      }
    }
  }

  @override
  Future<void> seek(Duration position) async {
    if (_disposed) {
      return;
    }
    await _player.seek(position < Duration.zero ? Duration.zero : position);
  }

  @override
  Future<void> setVolume(double volume) async {
    if (_disposed) {
      return;
    }
    _volume = volume.clamp(0.0, 1.0);
    await _player.setVolume(_volume);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _preloadedUrl = null;
    await _activePositionSub?.cancel();
    _activePositionSub = null;
    await _activeDurationSub?.cancel();
    _activeDurationSub = null;
    await _activeCompleteSub?.cancel();
    _activeCompleteSub = null;
    if (!_positionController.isClosed) {
      await _positionController.close();
    }
    if (!_durationController.isClosed) {
      await _durationController.close();
    }
    if (!_completeController.isClosed) {
      await _completeController.close();
    }
    final players = <AudioPlayer>[
      _player,
      if (_standbyPlayer != null) _standbyPlayer!,
    ];
    _standbyPlayer = null;
    for (final p in players) {
      try {
        await p.stop();
      } catch (_) {
        // تجاهل أخطاء الإيقاف أثناء التخلص من المشغّل.
      }
      try {
        await p.dispose();
      } catch (_) {
        // تجاهل أخطاء التحرير أثناء إغلاق الشاشة.
      }
    }
  }
}
