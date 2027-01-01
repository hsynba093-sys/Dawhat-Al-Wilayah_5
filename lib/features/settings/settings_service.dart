import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// خدمة بسيطة لحفظ واسترجاع إعدادات المستخدم محلياً بدون إنترنت.
class SettingsService {
  const SettingsService();

  static const String _themeModeKey = 'theme_mode';
  static const String _fontScaleKey = 'font_scale';

  Future<ThemeMode> loadThemeMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_themeModeKey);
      if (raw == 'dark') {
        return ThemeMode.dark;
      }
      return ThemeMode.light;
    } catch (_) {
      return ThemeMode.light;
    }
  }

  Future<void> saveThemeMode(ThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = mode == ThemeMode.dark ? 'dark' : 'light';
      await prefs.setString(_themeModeKey, value);
    } catch (_) {
      // في حال تعذر الوصول للتخزين المحلي يستمر التطبيق بدون توقف.
    }
  }

  Future<double> loadFontScale() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getDouble(_fontScaleKey) ?? 1.0;
      return raw.isFinite ? raw : 1.0;
    } catch (_) {
      return 1.0;
    }
  }

  Future<void> saveFontScale(double scale) async {
    if (!scale.isFinite) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_fontScaleKey, scale);
    } catch (_) {
      // في حال تعذر الوصول للتخزين المحلي يستمر التطبيق بدون توقف.
    }
  }
}
