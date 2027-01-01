import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// حالة تقدم الختمة (30 جزءاً).
class KhatmahState {
  const KhatmahState({
    required this.completedParts,
    required this.targetDays,
  });

  static const int totalParts = 30;

  final Set<int> completedParts;
  final int targetDays;

  int get completedCount => completedParts.length;
  double get progress => (completedCount / totalParts).clamp(0.0, 1.0);
  int get percent => (progress * 100).round();
  bool get isCompleted => completedCount >= totalParts;

  static const KhatmahState defaults = KhatmahState(
    completedParts: <int>{},
    targetDays: 30,
  );
}

/// ختمة واحدة باسم وتقدم مستقلين.
class KhatmahEntry {
  const KhatmahEntry({
    required this.id,
    required this.name,
    required this.state,
  });

  final String id;
  final String name;
  final KhatmahState state;

  KhatmahEntry copyWith({
    String? id,
    String? name,
    KhatmahState? state,
  }) {
    return KhatmahEntry(
      id: id ?? this.id,
      name: name ?? this.name,
      state: state ?? this.state,
    );
  }
}

/// حفظ واسترجاع ختمة واحدة أو عدة ختمات متزامنة محلياً بدون إنترنت.
/// تستخدم جميع المفاتيح بادئة `khatmah_` لتُشمل تلقائياً في النسخ الاحتياطي.
class KhatmahService {
  const KhatmahService();

  static const String partsKey = 'khatmah_completed_parts';
  static const String targetDaysKey = 'khatmah_target_days';
  static const String multiKey = 'khatmah_list_json';
  static const String activeIdKey = 'khatmah_active_id';
  static const String defaultId = 'default';
  static const String defaultName = 'الختمة الأساسية';
  static const int maxKhatmahCount = 20;
  static const int maxNameLength = 40;

  static Future<void> _writeQueue = Future<void>.value();

  static void clearQueue() {
    _writeQueue = Future<void>.value();
  }

  static Set<int> _parseParts(Iterable<Object?> rawList) {
    final parts = <int>{};
    for (final item in rawList) {
      final v = item is int ? item : (item is String ? int.tryParse(item) : null);
      if (v != null && v >= 1 && v <= KhatmahState.totalParts) {
        parts.add(v);
      }
    }
    return parts;
  }

  static KhatmahState _loadLegacySync(SharedPreferences prefs) {
    final rawList = prefs.getStringList(partsKey) ?? const <String>[];
    final target = (prefs.getInt(targetDaysKey) ?? 30).clamp(1, 365);
    return KhatmahState(
      completedParts: _parseParts(rawList),
      targetDays: target,
    );
  }

  static Future<void> _writeLegacySync(
    SharedPreferences prefs,
    KhatmahState state,
  ) async {
    final sorted = state.completedParts.toList()..sort();
    await prefs.setStringList(
      partsKey,
      sorted.map((e) => e.toString()).toList(),
    );
    await prefs.setInt(targetDaysKey, state.targetDays.clamp(1, 365));
  }

  static List<KhatmahEntry> _parseMultiJson(String raw) {
    if (raw.trim().isEmpty) {
      return const <KhatmahEntry>[];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) {
        return const <KhatmahEntry>[];
      }
      final out = <KhatmahEntry>[];
      final seenIds = <String>{};
      for (final item in decoded) {
        if (out.length >= maxKhatmahCount) {
          break;
        }
        if (item is! Map<String, dynamic>) {
          continue;
        }
        final rawId = item['id'];
        final rawName = item['name'];
        if (rawId is! String || rawName is! String) {
          continue;
        }
        final id = rawId.trim();
        final name = rawName.trim();
        if (id.isEmpty ||
            id.length > 48 ||
            name.isEmpty ||
            name.length > maxNameLength ||
            !seenIds.add(id)) {
          continue;
        }
        final rawParts = item['parts'];
        final parts = rawParts is List<dynamic>
            ? _parseParts(rawParts)
            : <int>{};
        final rawDays = item['targetDays'];
        final targetDays = rawDays is int ? rawDays.clamp(1, 365) : 30;
        out.add(
          KhatmahEntry(
            id: id,
            name: name,
            state: KhatmahState(
              completedParts: parts,
              targetDays: targetDays,
            ),
          ),
        );
      }
      return out;
    } catch (_) {
      return const <KhatmahEntry>[];
    }
  }

  static String _encodeMultiJson(List<KhatmahEntry> entries) {
    final encoded = entries.map((entry) {
      final sorted = entry.state.completedParts.toList()..sort();
      return <String, dynamic>{
        'id': entry.id,
        'name': entry.name,
        'parts': sorted,
        'targetDays': entry.state.targetDays.clamp(1, 365),
      };
    }).toList();
    return jsonEncode(encoded);
  }

  static KhatmahEntry _findActive(
    List<KhatmahEntry> entries,
    String activeId,
  ) {
    for (final e in entries) {
      if (e.id == activeId) {
        return e;
      }
    }
    return entries.first;
  }

  /// يحمّل جميع الختمات الحالية، مع ترحيل تلقائي للختمة القديمة عند غياب القائمة الجديدة.
  Future<({List<KhatmahEntry> entries, String activeId})> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final multiRaw = prefs.getString(multiKey) ?? '';
      final parsed = _parseMultiJson(multiRaw);
      if (parsed.isNotEmpty) {
        final rawActive = prefs.getString(activeIdKey) ?? '';
        final active = _findActive(parsed, rawActive);
        return (entries: parsed, activeId: active.id);
      }
      final legacy = _loadLegacySync(prefs);
      return (
        entries: <KhatmahEntry>[
          KhatmahEntry(
            id: defaultId,
            name: defaultName,
            state: legacy,
          ),
        ],
        activeId: defaultId,
      );
    } catch (_) {
      return (
        entries: const <KhatmahEntry>[
          KhatmahEntry(
            id: defaultId,
            name: defaultName,
            state: KhatmahState.defaults,
          ),
        ],
        activeId: defaultId,
      );
    }
  }

  Future<({List<KhatmahEntry> entries, String activeId})> _mutate(
    String Function(List<KhatmahEntry> entries, String activeId) mutator,
  ) {
    ({List<KhatmahEntry> entries, String activeId})? snapshot;
    final nextWrite = _writeQueue.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final loaded = await loadAll();
        final entries = List<KhatmahEntry>.from(loaded.entries);
        final nextActiveId = mutator(entries, loaded.activeId);
        final active = _findActive(entries, nextActiveId);
        await prefs.setString(multiKey, _encodeMultiJson(entries));
        await prefs.setString(activeIdKey, active.id);
        await _writeLegacySync(prefs, active.state);
        snapshot = (entries: entries, activeId: active.id);
      } catch (_) {
        snapshot = await loadAll();
      }
    });
    _writeQueue = nextWrite.catchError((_) {});
    return nextWrite.then((_) async => snapshot ?? await loadAll());
  }

  /// يحمّل حالة الختمة النشطة (متوافق بالكامل مع الإصدارات السابقة).
  Future<KhatmahState> load() async {
    final all = await loadAll();
    return _findActive(all.entries, all.activeId).state;
  }

  /// يحفظ تقدم الختمة النشطة ويزامن المفاتيح القديمة للحفاظ على التوافق التام.
  Future<void> save(KhatmahState state) async {
    await _mutate((entries, activeId) {
      final idx = entries.indexWhere((e) => e.id == activeId);
      if (idx >= 0) {
        entries[idx] = entries[idx].copyWith(state: state);
        return entries[idx].id;
      }
      entries.add(
        KhatmahEntry(id: defaultId, name: defaultName, state: state),
      );
      return defaultId;
    });
  }

  Future<({List<KhatmahEntry> entries, String activeId})> createKhatmah(
    String rawName, {
    int targetDays = 30,
  }) async {
    final name = rawName.trim();
    if (name.isEmpty || name.length > maxNameLength) {
      return loadAll();
    }
    return _mutate((entries, activeId) {
      if (entries.length >= maxKhatmahCount) {
        return activeId;
      }
      final existingIds = entries.map((e) => e.id).toSet();
      var counter = DateTime.now().microsecondsSinceEpoch;
      var id = 'k_$counter';
      while (existingIds.contains(id)) {
        counter += 1;
        id = 'k_$counter';
      }
      entries.add(
        KhatmahEntry(
          id: id,
          name: name,
          state: KhatmahState(
            completedParts: const <int>{},
            targetDays: targetDays.clamp(1, 365),
          ),
        ),
      );
      return id;
    });
  }

  Future<({List<KhatmahEntry> entries, String activeId})> updateKhatmah(
    String id, {
    String? name,
    int? targetDays,
  }) {
    return _mutate((entries, activeId) {
      final idx = entries.indexWhere((e) => e.id == id);
      if (idx < 0) {
        return activeId;
      }
      final current = entries[idx];
      final trimmedName = name?.trim();
      final nextName = (trimmedName != null &&
              trimmedName.isNotEmpty &&
              trimmedName.length <= maxNameLength)
          ? trimmedName
          : current.name;
      final nextDays =
          targetDays != null ? targetDays.clamp(1, 365) : current.state.targetDays;
      entries[idx] = current.copyWith(
        name: nextName,
        state: KhatmahState(
          completedParts: current.state.completedParts,
          targetDays: nextDays,
        ),
      );
      return activeId;
    });
  }

  Future<({List<KhatmahEntry> entries, String activeId})> selectActive(
    String id,
  ) {
    return _mutate((entries, activeId) {
      if (entries.any((e) => e.id == id)) {
        return id;
      }
      return activeId;
    });
  }

  Future<({List<KhatmahEntry> entries, String activeId})> deleteKhatmah(
    String id,
  ) {
    return _mutate((entries, activeId) {
      if (entries.length <= 1) {
        return activeId;
      }
      entries.removeWhere((e) => e.id == id);
      if (entries.any((e) => e.id == activeId)) {
        return activeId;
      }
      return entries.first.id;
    });
  }

  Future<({List<KhatmahEntry> entries, String activeId})> saveEntry(
    KhatmahEntry entry,
  ) {
    return _mutate((entries, activeId) {
      final idx = entries.indexWhere((e) => e.id == entry.id);
      if (idx >= 0) {
        entries[idx] = entry;
      }
      return activeId;
    });
  }
}
