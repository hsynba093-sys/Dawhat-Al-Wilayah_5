import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/calendar/hijri_calendar.dart';

/// مناسبة واحدة تُقرأ من ملف JSON محلي (`assets/data/hijri_events.json`).
class HijriEvent {
  const HijriEvent({
    required this.id,
    required this.month,
    required this.day,
    required this.title,
    required this.note,
  });

  final String id;
  final int month;
  final int day;
  final String title;
  final String note;

  static HijriEvent? tryFromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String?)?.trim() ?? '';
    final title = (json['title'] as String?)?.trim() ?? '';
    final rawMonth = json['month'];
    final rawDay = json['day'];
    if (id.isEmpty || title.isEmpty || rawMonth is! int || rawDay is! int) {
      return null;
    }
    if (rawMonth < 1 || rawMonth > 12 || rawDay < 1 || rawDay > 30) {
      return null;
    }
    return HijriEvent(
      id: id,
      month: rawMonth,
      day: rawDay,
      title: title,
      note: (json['note'] as String?)?.trim() ?? '',
    );
  }
}

/// خدمة تحميل المناسبات التجريبية وحفظ تعديل التاريخ الهجري (-2 إلى +2).
class HijriCalendarService {
  const HijriCalendarService();

  static const String assetPath = 'assets/data/hijri_events.json';
  static const String adjustmentKey = 'hijri_adjustment_days';

  Future<List<HijriEvent>> loadEvents() async {
    try {
      final raw = await rootBundle.loadString(assetPath);
      return parseEventsJson(raw);
    } catch (_) {
      return const <HijriEvent>[];
    }
  }

  static List<HijriEvent> parseEventsJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) {
        return const <HijriEvent>[];
      }
      final result = <HijriEvent>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          final event = HijriEvent.tryFromJson(item);
          if (event != null) {
            result.add(event);
          }
        }
      }
      result.sort((a, b) {
        final mc = a.month.compareTo(b.month);
        return mc != 0 ? mc : a.day.compareTo(b.day);
      });
      return result;
    } catch (_) {
      return const <HijriEvent>[];
    }
  }

  Future<int> loadAdjustmentDays() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getInt(adjustmentKey) ?? 0).clamp(
        HijriCalendar.minAdjustmentDays,
        HijriCalendar.maxAdjustmentDays,
      );
    } catch (_) {
      return 0;
    }
  }

  Future<void> saveAdjustmentDays(int days) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
        adjustmentKey,
        days.clamp(
          HijriCalendar.minAdjustmentDays,
          HijriCalendar.maxAdjustmentDays,
        ),
      );
    } catch (_) {
      // يستمر التطبيق بالعمل.
    }
  }
}
