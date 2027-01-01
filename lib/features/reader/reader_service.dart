import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/reader_entry.dart';
import '../../models/section_item.dart';

/// آخر موضع قراءة محفوظ لقسم معين.
class LastReadPosition {
  const LastReadPosition({
    required this.entryId,
    required this.scrollOffset,
  });

  final String entryId;
  final double scrollOffset;
}

/// خدمة تحميل ملفات JSON المحلية وحفظ المفضلة وحجم خط القارئ وآخر موضع قراءة.
class ReaderService {
  const ReaderService();

  static const double minFontScale = 0.85;
  static const double defaultFontScale = 1.0;
  static const double maxFontScale = 2.0;

  static const String _fontScaleKey = 'reader_font_scale';
  static const String _favPrefix = 'reader_fav_';
  static const String _lastEntryPrefix = 'reader_last_entry_';
  static const String _lastOffsetPrefix = 'reader_last_offset_';

  static String assetPathFor(AppSectionId sectionId) {
    switch (sectionId) {
      case AppSectionId.quran:
        return 'assets/data/quran.json';
      case AppSectionId.duas:
        return 'assets/data/duas.json';
      case AppSectionId.ziyarat:
        return 'assets/data/ziyarat.json';
      case AppSectionId.adhkar:
        return 'assets/data/adhkar.json';
      case AppSectionId.taqeebat:
        return 'assets/data/taqeebat.json';
      case AppSectionId.narrations:
        return 'assets/data/narrations.json';
      case AppSectionId.deeds:
        return 'assets/data/deeds.json';
      case AppSectionId.rakaat:
        return 'assets/data/rakaat.json';
      case AppSectionId.guide:
        return 'assets/data/guide.json';
      case AppSectionId.tasbeeh:
      case AppSectionId.prayerTimes:
        return 'assets/data/quran.json';
    }
  }

  static const int _isolateThresholdChars = 50000;

  Future<List<ReaderEntry>> loadEntries(AppSectionId sectionId) async {
    try {
      final raw = await rootBundle.loadString(assetPathFor(sectionId));
      if (raw.length > _isolateThresholdChars) {
        return await Isolate.run(() => parseJson(raw));
      }
      return parseJson(raw);
    } catch (_) {
      return const <ReaderEntry>[];
    }
  }

  /// دالة مساعدة نقية لتحليل ملف JSON الخاص بالقسم ويسهل اختبارها مباشرة.
  static List<ReaderEntry> parseJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) {
        return const <ReaderEntry>[];
      }
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ReaderEntry.fromJson)
          .where((e) => e.id.trim().isNotEmpty && e.title.trim().isNotEmpty)
          .toList();
    } catch (_) {
      return const <ReaderEntry>[];
    }
  }

  Future<Set<String>> loadFavorites(AppSectionId sectionId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list =
          prefs.getStringList('$_favPrefix${sectionId.name}') ?? const <String>[];
      return list.toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> saveFavorites(
    AppSectionId sectionId,
    Set<String> ids,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('$_favPrefix${sectionId.name}', ids.toList());
    } catch (_) {
      // في حال تعذر الحفظ يستمر التطبيق بالعمل.
    }
  }

  Future<double> loadFontScale() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getDouble(_fontScaleKey) ?? defaultFontScale;
      if (!raw.isFinite) {
        return defaultFontScale;
      }
      return raw.clamp(minFontScale, maxFontScale);
    } catch (_) {
      return defaultFontScale;
    }
  }

  Future<void> saveFontScale(double scale) async {
    try {
      final safeScale =
          scale.isFinite ? scale.clamp(minFontScale, maxFontScale) : defaultFontScale;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_fontScaleKey, safeScale);
    } catch (_) {
      // يستمر التطبيق بالعمل.
    }
  }

  Future<LastReadPosition?> loadLastRead(AppSectionId sectionId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final entryId = prefs.getString('$_lastEntryPrefix${sectionId.name}');
      if (entryId == null || entryId.isEmpty) {
        return null;
      }
      final offset =
          prefs.getDouble('$_lastOffsetPrefix${sectionId.name}') ?? 0.0;
      return LastReadPosition(
        entryId: entryId,
        scrollOffset: (!offset.isFinite || offset < 0) ? 0.0 : offset,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLastRead(
    AppSectionId sectionId,
    String entryId,
    double scrollOffset,
  ) async {
    try {
      final safeOffset =
          (!scrollOffset.isFinite || scrollOffset < 0) ? 0.0 : scrollOffset;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_lastEntryPrefix${sectionId.name}', entryId);
      await prefs.setDouble('$_lastOffsetPrefix${sectionId.name}', safeOffset);
    } catch (_) {
      // يستمر التطبيق بالعمل.
    }
  }
}
