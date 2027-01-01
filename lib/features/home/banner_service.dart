import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/banner_item.dart';

/// خدمة قراءة بطاقات البنر من ملف JSON محلي وحفظ المفضلة محلياً.
class BannerService {
  const BannerService();

  static const String assetPath = 'assets/data/banner_items.json';
  static const String _savedIdsKey = 'banner_saved_ids';
  static const int _isolateThresholdChars = 50000;

  Future<List<BannerItem>> loadItems() async {
    try {
      final raw = await rootBundle.loadString(assetPath);
      if (raw.length > _isolateThresholdChars) {
        return await Isolate.run(() => parseJson(raw));
      }
      return parseJson(raw);
    } catch (_) {
      return const <BannerItem>[BannerItem.fallback];
    }
  }

  /// دالة مساعدة نقية لتحليل JSON يسهل اختبارها مباشرة.
  static List<BannerItem> parseJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) {
        return const <BannerItem>[BannerItem.fallback];
      }
      final items = decoded
          .whereType<Map<String, dynamic>>()
          .map(BannerItem.fromJson)
          .where((item) => item.text.trim().isNotEmpty)
          .toList();
      if (items.isEmpty) {
        return const <BannerItem>[BannerItem.fallback];
      }
      return items;
    } catch (_) {
      return const <BannerItem>[BannerItem.fallback];
    }
  }

  Future<Set<String>> loadSavedIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_savedIdsKey) ?? const <String>[];
      return list.toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> saveSavedIds(Set<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_savedIdsKey, ids.toList());
    } catch (_) {
      // في حال تعذر الحفظ يستمر التطبيق بالعمل.
    }
  }
}
