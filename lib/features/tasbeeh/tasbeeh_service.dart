import 'package:shared_preferences/shared_preferences.dart';

/// أوضاع المسبحة الثلاثة.
enum TasbeehMode {
  zahra,
  open,
  custom,
}

/// حالة التسبيح المحفوظة محلياً.
class TasbeehState {
  const TasbeehState({
    required this.mode,
    required this.zahraCount,
    required this.openCount,
    required this.customCount,
    required this.customPhrase,
    required this.customTarget,
    required this.vibrationEnabled,
    required this.soundEnabled,
  });

  final TasbeehMode mode;
  final int zahraCount;
  final int openCount;
  final int customCount;
  final String customPhrase;
  final int customTarget;
  final bool vibrationEnabled;
  final bool soundEnabled;

  static const TasbeehState defaults = TasbeehState(
    mode: TasbeehMode.zahra,
    zahraCount: 0,
    openCount: 0,
    customCount: 0,
    customPhrase: '',
    customTarget: 33,
    vibrationEnabled: true,
    soundEnabled: false,
  );
}

/// حفظ واسترجاع حالة التسبيح محلياً بدون إنترنت.
class TasbeehService {
  const TasbeehService();

  static const String _modeKey = 'tasbeeh_mode';
  static const String _zahraCountKey = 'tasbeeh_zahra_count';
  static const String _openCountKey = 'tasbeeh_open_count';
  static const String _customCountKey = 'tasbeeh_custom_count';
  static const String _customPhraseKey = 'tasbeeh_custom_phrase';
  static const String _customTargetKey = 'tasbeeh_custom_target';
  static const String _vibrationKey = 'tasbeeh_vibration';
  static const String _soundKey = 'tasbeeh_sound';

  Future<TasbeehState> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final modeName = prefs.getString(_modeKey);
      final mode = TasbeehMode.values.firstWhere(
        (m) => m.name == modeName,
        orElse: () => TasbeehMode.zahra,
      );
      final target = (prefs.getInt(_customTargetKey) ?? 33).clamp(1, 10000);
      return TasbeehState(
        mode: mode,
        zahraCount: (prefs.getInt(_zahraCountKey) ?? 0).clamp(0, 100),
        openCount: (prefs.getInt(_openCountKey) ?? 0).clamp(0, 1000000),
        customCount: (prefs.getInt(_customCountKey) ?? 0).clamp(0, 1000000),
        customPhrase: prefs.getString(_customPhraseKey) ?? '',
        customTarget: target,
        vibrationEnabled: prefs.getBool(_vibrationKey) ?? true,
        soundEnabled: prefs.getBool(_soundKey) ?? false,
      );
    } catch (_) {
      return TasbeehState.defaults;
    }
  }

  Future<void> save(TasbeehState state) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_modeKey, state.mode.name);
      await prefs.setInt(_zahraCountKey, state.zahraCount);
      await prefs.setInt(_openCountKey, state.openCount);
      await prefs.setInt(_customCountKey, state.customCount);
      await prefs.setString(_customPhraseKey, state.customPhrase);
      await prefs.setInt(_customTargetKey, state.customTarget);
      await prefs.setBool(_vibrationKey, state.vibrationEnabled);
      await prefs.setBool(_soundKey, state.soundEnabled);
    } catch (_) {
      // في حال تعذر الوصول للتخزين يستمر التطبيق بدون توقف.
    }
  }
}
