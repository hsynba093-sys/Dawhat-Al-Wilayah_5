import 'package:flutter/material.dart';

import 'settings_service.dart';

/// وحدة التحكم الخفيفة بإعدادات المظهر وحجم الخط.
class SettingsController extends ChangeNotifier {
  SettingsController({SettingsService? service})
      : _service = service ?? const SettingsService();

  static const double minFontScale = 0.9;
  static const double defaultFontScale = 1.0;
  static const double maxFontScale = 1.3;
  static const List<double> fontScaleSteps = <double>[0.9, 1.0, 1.15, 1.3];

  final SettingsService _service;

  ThemeMode _themeMode = ThemeMode.light;
  double _fontScale = defaultFontScale;

  ThemeMode get themeMode => _themeMode;
  double get fontScale => _fontScale;

  Future<void> load() async {
    final loadedTheme = await _service.loadThemeMode();
    final loadedScale = await _service.loadFontScale();
    _themeMode = loadedTheme;
    _fontScale = loadedScale.clamp(minFontScale, maxFontScale);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) {
      return;
    }
    _themeMode = mode;
    notifyListeners();
    await _service.saveThemeMode(mode);
  }

  Future<void> setFontScale(double scale) async {
    final clamped = scale.clamp(minFontScale, maxFontScale);
    if ((_fontScale - clamped).abs() < 0.001) {
      return;
    }
    _fontScale = clamped;
    notifyListeners();
    await _service.saveFontScale(clamped);
  }

  Future<void> reset() async {
    _themeMode = ThemeMode.light;
    _fontScale = defaultFontScale;
    notifyListeners();
    await _service.saveThemeMode(_themeMode);
    await _service.saveFontScale(_fontScale);
  }
}
