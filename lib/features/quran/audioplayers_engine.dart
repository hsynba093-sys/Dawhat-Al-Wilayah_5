import 'dart:async';

import 'package:audioplayers/audioplayers.dart';

import 'quran_recitation_contracts.dart';

/// تنفيذ محرّك الصوت باستخدام حزمة audioplayers (تشغيل عبر الإنترنت فقط).
/// يترك إدارة التركيز الصوتي لحزمة audio_session حتى لا يتعارضا.
class AudioplayersQuranEngine implements QuranAudioEngine {
  AudioplayersQuranEngine({AudioPlayer? player})
      : _player = player ?? AudioPlayer() {
    _playerDurationSub = _player.onDurationChanged.listen(_emitDuration);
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

  final AudioPlayer _player;
  final StreamController<Duration> _durationController =
      StreamController<Duration>.broadcast();
  StreamSubscription<Duration>? _playerDurationSub;
  bool _contextConfigured = false;
  bool _disposed = false;

  @override
  Stream<Duration> get onPositionChanged => _player.onPositionChanged;

  @override
  Stream<Duration> get onDurationChanged => _durationController.stream;

  @override
  Stream<void> get onComplete => _player.onPlayerComplete;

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

  Future<void> _ensureContext() async {
    if (_contextConfigured || _disposed) {
      return;
    }
    _contextConfigured = true;
    try {
      await _player.setAudioContext(_audioContext);
    } catch (_) {
      // تجاهل الأخطاء على المنصات التي لا تدعم ضبط سياق الصوت.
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
    await _ensureContext();
    await _player.play(UrlSource(validated));
    await _publishCurrentDuration();
  }

  @override
  Future<void> resume() async {
    if (_disposed) {
      return;
    }
    await _ensureContext();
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
    await _player.stop();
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
    await _player.setVolume(volume.clamp(0.0, 1.0));
  }

  @override
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    await _playerDurationSub?.cancel();
    _playerDurationSub = null;
    if (!_durationController.isClosed) {
      await _durationController.close();
    }
    try {
      await _player.stop();
    } catch (_) {
      // تجاهل أخطاء الإيقاف أثناء التخلص من المشغّل.
    }
    try {
      await _player.dispose();
    } catch (_) {
      // تجاهل أخطاء التحرير أثناء إغلاق الشاشة.
    }
  }
}
