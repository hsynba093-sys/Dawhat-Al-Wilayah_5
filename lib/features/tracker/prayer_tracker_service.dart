import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// الصلوات الخمس اليومية المتابَعَة في قسم المتابعة والقضاء.
enum TrackedPrayer {
  fajr,
  dhuhr,
  asr,
  maghrib,
  isha,
}

/// إحصائية بسيطة لنسبة أداء الصلوات خلال مدة محددة.
class PrayerStatsSummary {
  const PrayerStatsSummary({
    required this.completed,
    required this.possible,
  });

  final int completed;
  final int possible;

  double get ratio => possible <= 0 ? 0.0 : (completed / possible).clamp(0.0, 1.0);
  int get percent => (ratio * 100).round();
}

/// حالة متابعة الصلوات اليومية وعدادات القضاء.
class PrayerTrackerState {
  const PrayerTrackerState({
    required this.dailyLog,
    required this.qadaCounts,
  });

  final Map<String, Set<TrackedPrayer>> dailyLog;
  final Map<TrackedPrayer, int> qadaCounts;

  static const PrayerTrackerState empty = PrayerTrackerState(
    dailyLog: <String, Set<TrackedPrayer>>{},
    qadaCounts: <TrackedPrayer, int>{
      TrackedPrayer.fajr: 0,
      TrackedPrayer.dhuhr: 0,
      TrackedPrayer.asr: 0,
      TrackedPrayer.maghrib: 0,
      TrackedPrayer.isha: 0,
    },
  );

  static String dateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  bool isCompleted(DateTime date, TrackedPrayer prayer) {
    return dailyLog[dateKey(date)]?.contains(prayer) ?? false;
  }

  int completedOnDate(DateTime date) => dailyLog[dateKey(date)]?.length ?? 0;

  int qadaFor(TrackedPrayer prayer) => qadaCounts[prayer] ?? 0;

  int get totalQada => qadaCounts.values.fold<int>(0, (sum, v) => sum + v);

  PrayerStatsSummary summaryForDays(DateTime endDate, int days) {
    final safeDays = days < 1 ? 1 : days;
    int done = 0;
    for (int i = 0; i < safeDays; i++) {
      final d = DateTime(endDate.year, endDate.month, endDate.day - i);
      done += completedOnDate(d);
    }
    return PrayerStatsSummary(
      completed: done,
      possible: safeDays * TrackedPrayer.values.length,
    );
  }
}

/// حفظ واسترجاع سجل الصلوات اليومية والقضاء محلياً بصيغة JSON خفيفة.
class PrayerTrackerService {
  const PrayerTrackerService();

  static const String dailyLogKey = 'tracker_daily_log';
  static const String qadaKey = 'tracker_qada_counts';
  static const int maxStoredDays = 120;

  Future<PrayerTrackerState> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final log = parseDailyLog(prefs.getString(dailyLogKey));
      final qada = parseQadaCounts(prefs.getString(qadaKey));
      return PrayerTrackerState(dailyLog: log, qadaCounts: qada);
    } catch (_) {
      return PrayerTrackerState.empty;
    }
  }

  static Map<String, Set<TrackedPrayer>> parseDailyLog(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return <String, Set<TrackedPrayer>>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return <String, Set<TrackedPrayer>>{};
      }
      final result = <String, Set<TrackedPrayer>>{};
      for (final entry in decoded.entries) {
        if (entry.value is! List<dynamic>) {
          continue;
        }
        final set = <TrackedPrayer>{};
        for (final name in entry.value as List<dynamic>) {
          for (final p in TrackedPrayer.values) {
            if (p.name == name) {
              set.add(p);
              break;
            }
          }
        }
        if (set.isNotEmpty) {
          result[entry.key] = set;
        }
      }
      return result;
    } catch (_) {
      return <String, Set<TrackedPrayer>>{};
    }
  }

  static Map<TrackedPrayer, int> parseQadaCounts(String? raw) {
    final result = <TrackedPrayer, int>{
      for (final p in TrackedPrayer.values) p: 0,
    };
    if (raw == null || raw.trim().isEmpty) {
      return result;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return result;
      }
      for (final p in TrackedPrayer.values) {
        final v = decoded[p.name];
        if (v is int && v >= 0) {
          result[p] = v.clamp(0, 100000);
        }
      }
      return result;
    } catch (_) {
      return result;
    }
  }

  Future<void> save(PrayerTrackerState state) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final sortedKeys = state.dailyLog.keys.toList()..sort();
      final trimmedKeys = sortedKeys.length > maxStoredDays
          ? sortedKeys.sublist(sortedKeys.length - maxStoredDays)
          : sortedKeys;
      final encodedLog = <String, List<String>>{
        for (final k in trimmedKeys)
          k: state.dailyLog[k]!.map((p) => p.name).toList(),
      };
      final encodedQada = <String, int>{
        for (final p in TrackedPrayer.values) p.name: state.qadaFor(p),
      };
      await prefs.setString(dailyLogKey, jsonEncode(encodedLog));
      await prefs.setString(qadaKey, jsonEncode(encodedQada));
    } catch (_) {
      // يستمر التطبيق بالعمل.
    }
  }
}
