import 'package:flutter/foundation.dart';

import 'tasbeeh_service.dart';

/// وحدة التحكم بمنطق التسبيح (تسبيحة الزهراء عليها السلام، المفتوح، المخصص).
class TasbeehController extends ChangeNotifier {
  TasbeehController({TasbeehService? service})
      : _service = service ?? const TasbeehService();

  static const int zahraPhase1 = 34; // الله أكبر
  static const int zahraPhase2 = 33; // الحمد لله
  static const int zahraPhase3 = 33; // سبحان الله
  static const int zahraTotal = zahraPhase1 + zahraPhase2 + zahraPhase3; // 100

  final TasbeehService _service;

  TasbeehMode _mode = TasbeehMode.zahra;
  int _zahraCount = 0;
  int _openCount = 0;
  int _customCount = 0;
  String _customPhrase = '';
  int _customTarget = 33;
  bool _vibrationEnabled = true;
  bool _soundEnabled = false;
  bool _disposed = false;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  TasbeehMode get mode => _mode;
  int get zahraCount => _zahraCount;
  int get openCount => _openCount;
  int get customCount => _customCount;
  String get customPhrase => _customPhrase;
  int get customTarget => _customTarget;
  bool get vibrationEnabled => _vibrationEnabled;
  bool get soundEnabled => _soundEnabled;

  /// رقم المرحلة الحالية في تسبيحة الزهراء: 0 (الله أكبر)، 1 (الحمد لله)، 2 (سبحان الله)، 3 (اكتملت).
  int get zahraPhaseIndex {
    if (_zahraCount < zahraPhase1) {
      return 0;
    }
    if (_zahraCount < zahraPhase1 + zahraPhase2) {
      return 1;
    }
    if (_zahraCount < zahraTotal) {
      return 2;
    }
    return 3;
  }

  /// العدد الظاهر داخل المرحلة الحالية لتسبيحة الزهراء.
  int get zahraPhaseCount {
    if (_zahraCount < zahraPhase1) {
      return _zahraCount;
    }
    if (_zahraCount < zahraPhase1 + zahraPhase2) {
      return _zahraCount - zahraPhase1;
    }
    if (_zahraCount < zahraTotal) {
      return _zahraCount - zahraPhase1 - zahraPhase2;
    }
    return zahraPhase3;
  }

  /// هدف المرحلة الحالية لتسبيحة الزهراء.
  int get zahraPhaseTarget {
    switch (zahraPhaseIndex) {
      case 0:
        return zahraPhase1;
      case 1:
        return zahraPhase2;
      default:
        return zahraPhase3;
    }
  }

  bool get isCurrentCompleted {
    switch (_mode) {
      case TasbeehMode.zahra:
        return _zahraCount >= zahraTotal;
      case TasbeehMode.custom:
        return _customCount >= _customTarget;
      case TasbeehMode.open:
        return false;
    }
  }

  int get currentDisplayCount {
    switch (_mode) {
      case TasbeehMode.zahra:
        return zahraPhaseCount;
      case TasbeehMode.open:
        return _openCount;
      case TasbeehMode.custom:
        return _customCount;
    }
  }

  int? get currentTarget {
    switch (_mode) {
      case TasbeehMode.zahra:
        return zahraPhaseTarget;
      case TasbeehMode.open:
        return null;
      case TasbeehMode.custom:
        return _customTarget;
    }
  }

  double? get currentProgress {
    switch (_mode) {
      case TasbeehMode.zahra:
        return _zahraCount / zahraTotal;
      case TasbeehMode.open:
        return null;
      case TasbeehMode.custom:
        return (_customCount / _customTarget).clamp(0.0, 1.0);
    }
  }

  Future<void> load() async {
    final state = await _service.load();
    if (_disposed) {
      return;
    }
    _mode = state.mode;
    _zahraCount = state.zahraCount;
    _openCount = state.openCount;
    _customCount = state.customCount;
    _customPhrase = state.customPhrase;
    _customTarget = state.customTarget;
    _vibrationEnabled = state.vibrationEnabled;
    _soundEnabled = state.soundEnabled;
    _safeNotify();
  }

  Future<void> setMode(TasbeehMode newMode) async {
    if (_mode == newMode) {
      return;
    }
    _mode = newMode;
    _safeNotify();
    await _persist();
  }

  /// يزيد العداد خطوة واحدة. يعيد `true` عند حدوث انتقال تلقائي أو اكتمال.
  Future<bool> increment() async {
    bool transitioned = false;

    switch (_mode) {
      case TasbeehMode.zahra:
        if (_zahraCount >= zahraTotal) {
          _zahraCount = 0;
        } else {
          final prevPhase = zahraPhaseIndex;
          _zahraCount += 1;
          transitioned = zahraPhaseIndex != prevPhase;
        }
        break;
      case TasbeehMode.open:
        _openCount += 1;
        break;
      case TasbeehMode.custom:
        if (_customCount >= _customTarget) {
          _customCount = 0;
        } else {
          _customCount += 1;
          transitioned = _customCount == _customTarget;
        }
        break;
    }

    _safeNotify();
    await _persist();
    return transitioned;
  }

  Future<void> updateCustom({
    required String phrase,
    required int target,
  }) async {
    _customPhrase = phrase.trim();
    _customTarget = target.clamp(1, 10000);
    if (_customCount > _customTarget) {
      _customCount = 0;
    }
    _safeNotify();
    await _persist();
  }

  Future<void> setVibrationEnabled(bool value) async {
    if (_vibrationEnabled == value) {
      return;
    }
    _vibrationEnabled = value;
    _safeNotify();
    await _persist();
  }

  Future<void> setSoundEnabled(bool value) async {
    if (_soundEnabled == value) {
      return;
    }
    _soundEnabled = value;
    _safeNotify();
    await _persist();
  }

  Future<void> resetCurrent() async {
    switch (_mode) {
      case TasbeehMode.zahra:
        _zahraCount = 0;
        break;
      case TasbeehMode.open:
        _openCount = 0;
        break;
      case TasbeehMode.custom:
        _customCount = 0;
        break;
    }
    _safeNotify();
    await _persist();
  }

  Future<void> _persist() {
    return _service.save(
      TasbeehState(
        mode: _mode,
        zahraCount: _zahraCount,
        openCount: _openCount,
        customCount: _customCount,
        customPhrase: _customPhrase,
        customTarget: _customTarget,
        vibrationEnabled: _vibrationEnabled,
        soundEnabled: _soundEnabled,
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
