import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../notifications/prayer_notification_service.dart';
import 'quran_models.dart';

/// وضع عرض القراءة داخل قسم القرآن.
enum QuranReadingMode {
  ayahByAyah,
  continuousPages,
}

/// لون خلفية القراءة داخل شاشة القرآن.
enum QuranReadingBackground {
  light,
  dark,
  sepia,
}

/// إجراءات قائمة الضغط المطول على الآية (قابلة للتوسعة والتخصيص).
enum QuranAyahMenuAction {
  copy,
  share,
  multiSelect,
  bookmark,
  folder,
  note,
}

/// تفضيلات قراءة القرآن (الوضع، لون الخلفية، تباعد الأسطر، وسرعة التمرير التلقائي).
class QuranReadingPreferences {
  const QuranReadingPreferences({
    this.mode = QuranReadingMode.ayahByAyah,
    this.background = QuranReadingBackground.light,
    this.lineHeightPercent = defaultLineHeightPercent,
    this.autoScrollSpeed = defaultAutoScrollSpeed,
  });

  static const int minLineHeightPercent = 160;
  static const int defaultLineHeightPercent = 205;
  static const int maxLineHeightPercent = 280;

  static const int minAutoScrollSpeed = 15;
  static const int defaultAutoScrollSpeed = 35;
  static const int maxAutoScrollSpeed = 120;

  static const QuranReadingPreferences defaults = QuranReadingPreferences();

  final QuranReadingMode mode;
  final QuranReadingBackground background;
  final int lineHeightPercent;
  final int autoScrollSpeed;

  double get lineHeight =>
      lineHeightPercent.clamp(minLineHeightPercent, maxLineHeightPercent) /
      100.0;

  QuranReadingPreferences copyWith({
    QuranReadingMode? mode,
    QuranReadingBackground? background,
    int? lineHeightPercent,
    int? autoScrollSpeed,
  }) {
    return QuranReadingPreferences(
      mode: mode ?? this.mode,
      background: background ?? this.background,
      lineHeightPercent: (lineHeightPercent ?? this.lineHeightPercent)
          .clamp(minLineHeightPercent, maxLineHeightPercent),
      autoScrollSpeed: (autoScrollSpeed ?? this.autoScrollSpeed)
          .clamp(minAutoScrollSpeed, maxAutoScrollSpeed),
    );
  }
}

/// إعدادات الورد اليومي وتذكيره الاختياري.
class QuranWirdSettings {
  const QuranWirdSettings({
    this.dailyGoalPages = defaultDailyGoalPages,
    this.reminderEnabled = false,
    this.reminderHour = defaultReminderHour,
    this.reminderMinute = 0,
  });

  static const int minDailyGoalPages = 1;
  static const int defaultDailyGoalPages = 2;
  static const int maxDailyGoalPages = 100;
  static const int defaultReminderHour = 20;

  static const QuranWirdSettings defaults = QuranWirdSettings();

  final int dailyGoalPages;
  final bool reminderEnabled;
  final int reminderHour;
  final int reminderMinute;

  QuranWirdSettings copyWith({
    int? dailyGoalPages,
    bool? reminderEnabled,
    int? reminderHour,
    int? reminderMinute,
  }) {
    return QuranWirdSettings(
      dailyGoalPages: (dailyGoalPages ?? this.dailyGoalPages)
          .clamp(minDailyGoalPages, maxDailyGoalPages),
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      reminderHour: (reminderHour ?? this.reminderHour).clamp(0, 23),
      reminderMinute: (reminderMinute ?? this.reminderMinute).clamp(0, 59),
    );
  }
}

/// إحصائيات القراءة المحلية (محفوظة لآخر 90 يوماً لمنع تضخم التخزين).
class QuranReadingStats {
  const QuranReadingStats({
    this.totalSeconds = 0,
    this.archivedPages = 0,
    this.archivedAyahs = 0,
    this.dailyPages = const <String, List<int>>{},
    this.dailySeconds = const <String, int>{},
    this.dailyAyahs = const <String, int>{},
    this.dailyAyahRanges = const <String, List<List<int>>>{},
    this.completedSurahs = const <int>{},
  });

  static const int retentionDays = 90;
  static const int _maxAyahPerSurah = 286;
  static const int _minEncodedAyah = 1001;
  static const int _maxEncodedAyah = 114286;
  static const QuranReadingStats empty = QuranReadingStats();

  final int totalSeconds;
  final int archivedPages;
  final int archivedAyahs;
  final Map<String, List<int>> dailyPages;
  final Map<String, int> dailySeconds;
  final Map<String, int> dailyAyahs;
  final Map<String, List<List<int>>> dailyAyahRanges;
  final Set<int> completedSurahs;

  static int? _encodeAyahRef(String refKey) {
    final parsed = QuranAyahRef.parse(refKey);
    if (parsed == null || parsed.ayahNumber > _maxAyahPerSurah) {
      return null;
    }
    return parsed.surahNumber * 1000 + parsed.ayahNumber;
  }

  static bool _isValidEncodedAyah(int code) {
    final surah = code ~/ 1000;
    final ayah = code % 1000;
    return surah >= 1 && surah <= 114 && ayah >= 1 && ayah <= _maxAyahPerSurah;
  }

  static List<List<int>> _compressCodes(Set<int> codes) {
    if (codes.isEmpty) {
      return const <List<int>>[];
    }
    final sorted = codes.toList()..sort();
    final ranges = <List<int>>[];
    int start = sorted.first;
    int end = start;
    for (int i = 1; i < sorted.length; i++) {
      final code = sorted[i];
      if (code == end + 1) {
        end = code;
      } else {
        ranges.add(<int>[start, end]);
        start = code;
        end = code;
      }
    }
    ranges.add(<int>[start, end]);
    return ranges;
  }

  static Set<int> _expandRanges(List<List<int>> ranges) {
    final codes = <int>{};
    for (final range in ranges) {
      if (range.length != 2) {
        continue;
      }
      final start = range[0];
      final end = range[1];
      if (start < _minEncodedAyah ||
          end > _maxEncodedAyah ||
          start > end ||
          (end - start) > _maxAyahPerSurah) {
        continue;
      }
      for (int code = start; code <= end; code++) {
        if (_isValidEncodedAyah(code)) {
          codes.add(code);
        }
      }
    }
    return codes;
  }

  static int _countRanges(List<List<int>> ranges) {
    int total = 0;
    for (final range in ranges) {
      if (range.length == 2 && range[0] <= range[1]) {
        total += (range[1] - range[0]) + 1;
      }
    }
    return total;
  }

  static String dateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  int pagesReadOn(DateTime date) =>
      dailyPages[dateKey(date)]?.length ?? 0;

  int secondsReadOn(DateTime date) => dailySeconds[dateKey(date)] ?? 0;

  int ayahsReadOn(DateTime date) => dailyAyahs[dateKey(date)] ?? 0;

  int get totalPagesRead {
    int sum = archivedPages;
    for (final list in dailyPages.values) {
      sum += list.length;
    }
    return sum;
  }

  int get totalAyahsRead {
    int sum = archivedAyahs;
    for (final count in dailyAyahs.values) {
      sum += count;
    }
    return sum;
  }

  int get activeDaysCount {
    final days = <String>{
      ...dailyPages.entries.where((e) => e.value.isNotEmpty).map((e) => e.key),
      ...dailySeconds.entries.where((e) => e.value >= 10).map((e) => e.key),
    };
    return days.length;
  }

  /// ملخص القراءة لفترة محددة بالأيام (مثلاً: 7 للأسبوعي، 30 للشهري).
  ({int pages, int seconds, int ayahs, int activeDays}) windowSummary(
    DateTime now,
    int days,
  ) {
    final safeDays = days < 1 ? 1 : days;
    int pages = 0;
    int seconds = 0;
    int ayahs = 0;
    int activeDays = 0;
    for (int i = 0; i < safeDays; i++) {
      final day = DateTime(now.year, now.month, now.day - i);
      final key = dateKey(day);
      final dayPages = dailyPages[key]?.length ?? 0;
      final daySeconds = dailySeconds[key] ?? 0;
      final dayAyahs = dailyAyahs[key] ?? 0;
      pages += dayPages;
      seconds += daySeconds;
      ayahs += dayAyahs;
      if (dayPages > 0 || daySeconds >= 10) {
        activeDays += 1;
      }
    }
    return (
      pages: pages,
      seconds: seconds,
      ayahs: ayahs,
      activeDays: activeDays,
    );
  }

  /// يستخرج السور التي اكتملت قراءة جميع آياتها ضمن نطاقات الآيات المسجلة.
  static Set<int> completedSurahsFromRanges(
    Map<String, List<List<int>>> rangesByDay,
    Map<int, int> surahAyahCounts,
  ) {
    if (rangesByDay.isEmpty || surahAyahCounts.isEmpty) {
      return const <int>{};
    }
    final readBySurah = <int, Set<int>>{};
    for (final dayRanges in rangesByDay.values) {
      for (final code in _expandRanges(dayRanges)) {
        final surah = code ~/ 1000;
        final ayah = code % 1000;
        readBySurah.putIfAbsent(surah, () => <int>{}).add(ayah);
      }
    }
    final done = <int>{};
    for (final entry in readBySurah.entries) {
      final required = surahAyahCounts[entry.key];
      if (required != null && required > 0 && entry.value.length >= required) {
        done.add(entry.key);
      }
    }
    return done;
  }

  /// يحسب عدد الأيام المتتالية التي قرأ فيها المستخدم (بدءاً من اليوم أو أمس).
  int streakDays(DateTime now) {
    bool hasActivity(DateTime d) {
      final k = dateKey(d);
      final pages = dailyPages[k]?.length ?? 0;
      final secs = dailySeconds[k] ?? 0;
      return pages > 0 || secs >= 10;
    }

    var cursor = DateTime(now.year, now.month, now.day);
    if (!hasActivity(cursor)) {
      cursor = cursor.subtract(const Duration(days: 1));
      if (!hasActivity(cursor)) {
        return 0;
      }
    }
    int streak = 0;
    for (int i = 0; i < retentionDays; i++) {
      if (!hasActivity(cursor)) {
        break;
      }
      streak += 1;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  double goalProgressFor(DateTime now, int goalPages) {
    if (goalPages <= 0) {
      return 0.0;
    }
    return (pagesReadOn(now) / goalPages).clamp(0.0, 1.0);
  }

  QuranReadingStats recordSession({
    required DateTime now,
    int elapsedSeconds = 0,
    Iterable<int> pages = const <int>[],
    int ayahsCount = 0,
    Iterable<String> ayahRefs = const <String>[],
    Iterable<int> completedSurahs = const <int>[],
    Map<int, int>? surahAyahCounts,
  }) {
    final safeElapsed = elapsedSeconds < 0 ? 0 : elapsedSeconds;
    final safeAyahs = ayahsCount < 0 ? 0 : ayahsCount;
    final key = dateKey(now);

    final nextPages = <String, List<int>>{
      for (final e in dailyPages.entries) e.key: List<int>.from(e.value),
    };
    final todayPages = (nextPages[key] ?? <int>[]).toSet();
    for (final p in pages) {
      if (p >= 1 && p <= 604) {
        todayPages.add(p);
      }
    }
    if (todayPages.isNotEmpty) {
      nextPages[key] = todayPages.toList()..sort();
    }

    final nextSeconds = Map<String, int>.from(dailySeconds);
    if (safeElapsed > 0) {
      nextSeconds[key] = (nextSeconds[key] ?? 0) + safeElapsed;
    }

    final nextAyahs = Map<String, int>.from(dailyAyahs);
    final nextAyahRanges = <String, List<List<int>>>{
      for (final e in dailyAyahRanges.entries)
        e.key: e.value.map((r) => List<int>.from(r)).toList(),
    };
    final validIncomingCodes = <int>{};
    for (final ref in ayahRefs) {
      final code = _encodeAyahRef(ref);
      if (code != null) {
        validIncomingCodes.add(code);
      }
    }
    if (validIncomingCodes.isNotEmpty) {
      final mergedCodes =
          _expandRanges(nextAyahRanges[key] ?? const <List<int>>[])
            ..addAll(validIncomingCodes);
      final compressed = _compressCodes(mergedCodes);
      if (compressed.isNotEmpty) {
        nextAyahRanges[key] = compressed;
        nextAyahs[key] = _countRanges(compressed);
      }
    } else if (safeAyahs > 0) {
      nextAyahs[key] = (nextAyahs[key] ?? 0) + safeAyahs;
    }

    final nextCompleted = Set<int>.from(this.completedSurahs);
    for (final s in completedSurahs) {
      if (s >= 1 && s <= 114) {
        nextCompleted.add(s);
      }
    }
    if (surahAyahCounts != null && surahAyahCounts.isNotEmpty) {
      nextCompleted.addAll(
        completedSurahsFromRanges(nextAyahRanges, surahAyahCounts),
      );
    }

    final cutoff = DateTime(now.year, now.month, now.day)
        .subtract(const Duration(days: retentionDays - 1));
    final cutoffKey = dateKey(cutoff);

    int nextArchivedPages = archivedPages;
    int nextArchivedAyahs = archivedAyahs;
    nextPages.removeWhere((k, v) {
      if (k.compareTo(cutoffKey) < 0) {
        nextArchivedPages += v.length;
        return true;
      }
      return false;
    });
    nextSeconds.removeWhere((k, _) => k.compareTo(cutoffKey) < 0);
    nextAyahs.removeWhere((k, v) {
      if (k.compareTo(cutoffKey) < 0) {
        nextArchivedAyahs += v;
        return true;
      }
      return false;
    });
    nextAyahRanges.removeWhere((k, _) => k.compareTo(cutoffKey) < 0);

    return QuranReadingStats(
      totalSeconds: totalSeconds + safeElapsed,
      archivedPages: nextArchivedPages,
      archivedAyahs: nextArchivedAyahs,
      dailyPages: nextPages,
      dailySeconds: nextSeconds,
      dailyAyahs: nextAyahs,
      dailyAyahRanges: nextAyahRanges,
      completedSurahs: nextCompleted,
    );
  }

  Map<String, dynamic> toJson() {
    final sortedCompleted = completedSurahs.toList()..sort();
    return <String, dynamic>{
      'totalSeconds': totalSeconds,
      if (archivedPages > 0) 'archivedPages': archivedPages,
      if (archivedAyahs > 0) 'archivedAyahs': archivedAyahs,
      'dailyPages': dailyPages,
      'dailySeconds': dailySeconds,
      'dailyAyahs': dailyAyahs,
      if (dailyAyahRanges.isNotEmpty) 'dailyAyahRanges': dailyAyahRanges,
      if (sortedCompleted.isNotEmpty) 'completedSurahs': sortedCompleted,
    };
  }

  static QuranReadingStats fromJson(String raw) {
    if (raw.trim().isEmpty) {
      return empty;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return empty;
      }
      final totalSeconds = decoded['totalSeconds'] is int
          ? (decoded['totalSeconds'] as int).clamp(0, 1 << 30)
          : 0;

      final pagesMap = <String, List<int>>{};
      final rawPages = decoded['dailyPages'];
      if (rawPages is Map<String, dynamic>) {
        for (final entry in rawPages.entries) {
          if (entry.value is List) {
            final clean = (entry.value as List)
                .whereType<int>()
                .where((p) => p >= 1 && p <= 604)
                .toSet()
                .toList()
              ..sort();
            if (clean.isNotEmpty) {
              pagesMap[entry.key] = clean;
            }
          }
        }
      }

      Map<String, int> readIntMap(Object? rawMap) {
        final out = <String, int>{};
        if (rawMap is Map<String, dynamic>) {
          for (final entry in rawMap.entries) {
            if (entry.value is int && (entry.value as int) > 0) {
              out[entry.key] = entry.value as int;
            }
          }
        }
        return out;
      }

      final ayahRangesMap = <String, List<List<int>>>{};
      final dailyAyahsMap = readIntMap(decoded['dailyAyahs']);
      final rawAyahRanges = decoded['dailyAyahRanges'];
      if (rawAyahRanges is Map<String, dynamic>) {
        for (final entry in rawAyahRanges.entries) {
          if (entry.value is List) {
            final parsedRanges = <List<int>>[];
            for (final item in entry.value as List) {
              if (item is List &&
                  item.length == 2 &&
                  item[0] is int &&
                  item[1] is int) {
                parsedRanges.add(<int>[item[0] as int, item[1] as int]);
              }
            }
            final clean = _compressCodes(_expandRanges(parsedRanges));
            if (clean.isNotEmpty) {
              ayahRangesMap[entry.key] = clean;
              dailyAyahsMap[entry.key] = _countRanges(clean);
            }
          }
        }
      }

      final archivedPages = decoded['archivedPages'] is int
          ? (decoded['archivedPages'] as int).clamp(0, 1 << 30)
          : 0;
      final archivedAyahs = decoded['archivedAyahs'] is int
          ? (decoded['archivedAyahs'] as int).clamp(0, 1 << 30)
          : 0;
      final completedSurahs = <int>{};
      final rawCompleted = decoded['completedSurahs'];
      if (rawCompleted is List) {
        for (final item in rawCompleted) {
          if (item is int && item >= 1 && item <= 114) {
            completedSurahs.add(item);
          }
        }
      }

      return QuranReadingStats(
        totalSeconds: totalSeconds,
        archivedPages: archivedPages,
        archivedAyahs: archivedAyahs,
        dailyPages: pagesMap,
        dailySeconds: readIntMap(decoded['dailySeconds']),
        dailyAyahs: dailyAyahsMap,
        dailyAyahRanges: ayahRangesMap,
        completedSurahs: completedSurahs,
      );
    } catch (_) {
      return empty;
    }
  }
}

/// خدمة حفظ تفضيلات القراءة والملاحظات الشخصية والورد اليومي وإحصائيات القراءة.
/// تستخدم جميع المفاتيح بادئة `reader_quran_` لتكون مشمولة تلقائياً في النسخ الاحتياطي.
class QuranReadingService {
  const QuranReadingService();

  static const String _modeKey = 'reader_quran_reading_mode';
  static const String _bgKey = 'reader_quran_bg';
  static const String _lineHeightKey = 'reader_quran_line_height';
  static const String _scrollSpeedKey = 'reader_quran_scroll_speed';
  static const String _notesKey = 'reader_quran_ayah_notes';
  static const String _wirdGoalKey = 'reader_quran_wird_goal_pages';
  static const String _wirdReminderOnKey = 'reader_quran_wird_reminder_on';
  static const String _wirdReminderHourKey = 'reader_quran_wird_reminder_hour';
  static const String _wirdReminderMinKey = 'reader_quran_wird_reminder_min';
  static const String _statsKey = 'reader_quran_stats_json';
  static const String _ayahMenuActionsKey = 'reader_quran_ayah_menu_actions';

  static const int wirdNotificationId = 5000;
  static const String _wirdChannelId = 'dawhat_quran_wird';
  static const String _wirdChannelName = 'تذكير الورد اليومي';
  static const String _wirdChannelDescription =
      'تذكير محلي يومي بقراءة الورد القرآني';
  static const String _defaultReminderTitle = 'تذكير الورد اليومي';
  static const String _defaultReminderBody = 'حان موعد وردك اليومي من القرآن الكريم';

  Future<QuranReadingPreferences> loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawMode = prefs.getString(_modeKey);
      final mode = rawMode == QuranReadingMode.continuousPages.name
          ? QuranReadingMode.continuousPages
          : QuranReadingMode.ayahByAyah;

      final rawBg = prefs.getString(_bgKey);
      final bg = switch (rawBg) {
        'dark' => QuranReadingBackground.dark,
        'sepia' => QuranReadingBackground.sepia,
        _ => QuranReadingBackground.light,
      };

      final lineHeight = (prefs.getInt(_lineHeightKey) ??
              QuranReadingPreferences.defaultLineHeightPercent)
          .clamp(
        QuranReadingPreferences.minLineHeightPercent,
        QuranReadingPreferences.maxLineHeightPercent,
      );
      final speed = (prefs.getInt(_scrollSpeedKey) ??
              QuranReadingPreferences.defaultAutoScrollSpeed)
          .clamp(
        QuranReadingPreferences.minAutoScrollSpeed,
        QuranReadingPreferences.maxAutoScrollSpeed,
      );

      return QuranReadingPreferences(
        mode: mode,
        background: bg,
        lineHeightPercent: lineHeight,
        autoScrollSpeed: speed,
      );
    } catch (_) {
      return QuranReadingPreferences.defaults;
    }
  }

  Future<void> savePreferences(QuranReadingPreferences value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_modeKey, value.mode.name);
      await prefs.setString(_bgKey, value.background.name);
      await prefs.setInt(_lineHeightKey, value.lineHeightPercent);
      await prefs.setInt(_scrollSpeedKey, value.autoScrollSpeed);
    } catch (_) {
      // يستمر التطبيق بدون توقف.
    }
  }

  Future<Map<String, String>> loadNotes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_notesKey);
      if (raw == null || raw.trim().isEmpty) {
        return <String, String>{};
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return <String, String>{};
      }
      final out = <String, String>{};
      for (final entry in decoded.entries) {
        if (QuranAyahRef.parse(entry.key) != null &&
            entry.value is String &&
            (entry.value as String).trim().isNotEmpty) {
          out[entry.key] = (entry.value as String).trim();
        }
      }
      return out;
    } catch (_) {
      return <String, String>{};
    }
  }

  Future<Map<String, String>> saveNote(String refKey, String text) async {
    if (QuranAyahRef.parse(refKey) == null) {
      return loadNotes();
    }
    final notes = await loadNotes();
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      notes.remove(refKey);
    } else {
      notes[refKey] = trimmed;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_notesKey, jsonEncode(notes));
    } catch (_) {
      // يستمر التطبيق بدون توقف.
    }
    return notes;
  }

  Future<QuranWirdSettings> loadWirdSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return QuranWirdSettings(
        dailyGoalPages: (prefs.getInt(_wirdGoalKey) ??
                QuranWirdSettings.defaultDailyGoalPages)
            .clamp(
          QuranWirdSettings.minDailyGoalPages,
          QuranWirdSettings.maxDailyGoalPages,
        ),
        reminderEnabled: prefs.getBool(_wirdReminderOnKey) ?? false,
        reminderHour: (prefs.getInt(_wirdReminderHourKey) ??
                QuranWirdSettings.defaultReminderHour)
            .clamp(0, 23),
        reminderMinute: (prefs.getInt(_wirdReminderMinKey) ?? 0).clamp(0, 59),
      );
    } catch (_) {
      return QuranWirdSettings.defaults;
    }
  }

  Future<void> saveWirdSettings(
    QuranWirdSettings settings, {
    String? reminderTitle,
    String? reminderBody,
    bool rescheduleNotification = true,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_wirdGoalKey, settings.dailyGoalPages);
      await prefs.setBool(_wirdReminderOnKey, settings.reminderEnabled);
      await prefs.setInt(_wirdReminderHourKey, settings.reminderHour);
      await prefs.setInt(_wirdReminderMinKey, settings.reminderMinute);
    } catch (_) {
      // يستمر التطبيق بدون توقف.
    }
    if (rescheduleNotification) {
      await applyWirdReminder(
        settings,
        title: reminderTitle ?? _defaultReminderTitle,
        body: reminderBody ?? _defaultReminderBody,
      );
    }
  }

  static Future<void> applyWirdReminder(
    QuranWirdSettings settings, {
    String title = _defaultReminderTitle,
    String body = _defaultReminderBody,
  }) async {
    if (!settings.reminderEnabled) {
      await PrayerNotificationService.cancelById(wirdNotificationId);
      return;
    }
    await PrayerNotificationService.scheduleDailyReminder(
      id: wirdNotificationId,
      channelId: _wirdChannelId,
      channelName: _wirdChannelName,
      channelDescription: _wirdChannelDescription,
      hour: settings.reminderHour,
      minute: settings.reminderMinute,
      title: title,
      body: body,
    );
  }

  static Future<void> rescheduleWirdReminderFromStorage() async {
    const service = QuranReadingService();
    final settings = await service.loadWirdSettings();
    if (!settings.reminderEnabled) {
      return;
    }
    await applyWirdReminder(settings);
  }

  Future<QuranReadingStats> loadStats() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_statsKey) ?? '';
      return QuranReadingStats.fromJson(raw);
    } catch (_) {
      return QuranReadingStats.empty;
    }
  }

  Future<QuranReadingStats> recordSession({
    DateTime? now,
    int elapsedSeconds = 0,
    Iterable<int> pages = const <int>[],
    int ayahsCount = 0,
    Iterable<String> ayahRefs = const <String>[],
    Iterable<int> completedSurahs = const <int>[],
    Map<int, int>? surahAyahCounts,
  }) async {
    final current = await loadStats();
    final updated = current.recordSession(
      now: now ?? DateTime.now(),
      elapsedSeconds: elapsedSeconds,
      pages: pages,
      ayahsCount: ayahsCount,
      ayahRefs: ayahRefs,
      completedSurahs: completedSurahs,
      surahAyahCounts: surahAyahCounts,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_statsKey, jsonEncode(updated.toJson()));
    } catch (_) {
      // يستمر التطبيق بدون توقف.
    }
    return updated;
  }

  /// يحمّل الإجراءات الظاهرة في قائمة الآية؛ عند غيابها أو تلفها يُظهر جميع الإجراءات.
  Future<Set<QuranAyahMenuAction>> loadVisibleAyahMenuActions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_ayahMenuActionsKey);
      if (raw == null || raw.isEmpty) {
        return Set<QuranAyahMenuAction>.from(QuranAyahMenuAction.values);
      }
      final valid = <QuranAyahMenuAction>{};
      for (final name in raw) {
        for (final action in QuranAyahMenuAction.values) {
          if (action.name == name) {
            valid.add(action);
            break;
          }
        }
      }
      if (valid.isEmpty) {
        return Set<QuranAyahMenuAction>.from(QuranAyahMenuAction.values);
      }
      return valid;
    } catch (_) {
      return Set<QuranAyahMenuAction>.from(QuranAyahMenuAction.values);
    }
  }

  /// يحفظ اختيار المستخدم للإجراءات الظاهرة في قائمة الآية (مع منع القائمة الفارغة).
  Future<void> saveVisibleAyahMenuActions(
    Set<QuranAyahMenuAction> actions,
  ) async {
    if (actions.isEmpty) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final ordered = QuranAyahMenuAction.values
          .where(actions.contains)
          .map((a) => a.name)
          .toList(growable: false);
      await prefs.setStringList(_ayahMenuActionsKey, ordered);
    } catch (_) {
      // يستمر التطبيق بدون توقف.
    }
  }
}
