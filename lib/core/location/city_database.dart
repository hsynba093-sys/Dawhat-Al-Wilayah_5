import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';

import '../../models/city_location.dart';
import '../text/arabic_normalizer.dart';

/// سجل مدينة خفيف من قاعدة بيانات GeoNames المضغوطة.
class GeoCityRecord {
  const GeoCityRecord({
    required this.nameAr,
    required this.nameEn,
    required this.countryAr,
    required this.countryEn,
    required this.latitude,
    required this.longitude,
    required this.timeZoneId,
    required this.searchNameAr,
    required this.searchNameEn,
    required this.searchCountryAr,
    required this.searchCountryEn,
  });

  final String nameAr;
  final String nameEn;
  final String countryAr;
  final String countryEn;
  final double latitude;
  final double longitude;
  final String? timeZoneId;

  // نصوص مطبّعة مسبقاً لتسريع البحث بالعربي والإنكليزي داخل الـ isolate.
  final String searchNameAr;
  final String searchNameEn;
  final String searchCountryAr;
  final String searchCountryEn;

  String get displayName => nameAr.isNotEmpty ? nameAr : nameEn;
  String get displayCountry => countryAr.isNotEmpty ? countryAr : countryEn;

  CityLocation toCityLocation() {
    final fallbackOffset = DateTime.now().timeZoneOffset.inMinutes / 60.0;
    return CityLocation(
      id: 'gn_${(latitude * 10000).round()}_${(longitude * 10000).round()}',
      name: displayName,
      nameEn: nameEn,
      country: displayCountry,
      countryEn: countryEn,
      latitude: latitude,
      longitude: longitude,
      timezoneOffsetHours: fallbackOffset,
      timeZoneId: timeZoneId,
      isGps: false,
      isManualCoords: false,
    );
  }
}

/// فهرس قاعدة المدن المحمّل في الذاكرة بعد فك الضغط والتحليل خارج الواجهة.
class CityDatabaseIndex {
  const CityDatabaseIndex({
    required this.records,
    required this.hasError,
  });

  static const CityDatabaseIndex empty = CityDatabaseIndex(
    records: <GeoCityRecord>[],
    hasError: false,
  );

  static const CityDatabaseIndex error = CityDatabaseIndex(
    records: <GeoCityRecord>[],
    hasError: true,
  );

  final List<GeoCityRecord> records;
  final bool hasError;

  bool get isEmpty => records.isEmpty;
}

/// خدمة قراءة وبحث قاعدة مدن العالم المضغوطة (GeoNames) باستخدام Isolates
/// لضمان عدم تجميد الواجهة حتى مع عشرات الآلاف من المدن.
class CityDatabase {
  CityDatabase._();

  static const String assetPath = 'assets/data/cities.tsv.gz';
  static const String expectedHeader = '#GEONAMES_CITIES_V1';
  static const int _isolateSearchThreshold = 500;

  static CityDatabaseIndex? _cachedIndex;
  static Future<CityDatabaseIndex>? _pendingLoad;

  /// تحميل القاعدة مرة واحدة في Isolate وتخزينها في الذاكرة.
  static Future<CityDatabaseIndex> load() {
    final cached = _cachedIndex;
    if (cached != null) {
      return Future<CityDatabaseIndex>.value(cached);
    }
    final pending = _pendingLoad;
    if (pending != null) {
      return pending;
    }
    final future = _loadInternal();
    _pendingLoad = future;
    return future;
  }

  static Future<CityDatabaseIndex> _loadInternal() async {
    try {
      final byteData = await rootBundle.load(assetPath);
      final rawBytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );
      final index = await Isolate.run(() => parseGzipBytes(rawBytes));
      _cachedIndex = index;
      return index;
    } catch (_) {
      return CityDatabaseIndex.error;
    } finally {
      _pendingLoad = null;
    }
  }

  /// مسح الذاكرة المؤقتة (مفيد للاختبارات أو إعادة المحاولة).
  static void clearCache() {
    _cachedIndex = null;
    _pendingLoad = null;
  }

  /// إنشاء جلسة بحث دائمة في Isolate واحد لتجنّب نسخ قاعدة المدن عند كل حرف.
  static Future<CitySearchSession> openSearchSession(
    CityDatabaseIndex index,
  ) {
    return CitySearchSession.open(index, threshold: _isolateSearchThreshold);
  }

  /// بحث سريع بالعربي والإنكليزي داخل Isolate عند كبر القاعدة.
  static Future<List<GeoCityRecord>> search(
    CityDatabaseIndex index,
    String query, {
    int limit = 60,
  }) async {
    if (index.records.isEmpty) {
      return const <GeoCityRecord>[];
    }
    if (index.records.length < _isolateSearchThreshold) {
      return searchRecords(index.records, query, limit: limit);
    }
    final records = index.records;
    return Isolate.run(() => searchRecords(records, query, limit: limit));
  }

  /// دالة نقية لفك الضغط والتحليل بأمان بدون انهيار عند أي تلف في الملف.
  static CityDatabaseIndex parseGzipBytes(Uint8List gzipBytes) {
    try {
      final decodedBytes = gzip.decode(gzipBytes);
      final text = utf8.decode(decodedBytes, allowMalformed: true);
      return parseTsvText(text);
    } catch (_) {
      return CityDatabaseIndex.error;
    }
  }

  /// دالة نقية لتحليل صيغة TSV المضغوطة الناتجة من `tool/build_geonames_cities.py`.
  static CityDatabaseIndex parseTsvText(String text) {
    if (text.trim().isEmpty) {
      return CityDatabaseIndex.empty;
    }
    final lines = const LineSplitter().convert(text);
    if (lines.isEmpty || lines.first.trim() != expectedHeader) {
      return CityDatabaseIndex.error;
    }

    final countries = <(String en, String ar)>[];
    final timezones = <String>[];
    final records = <GeoCityRecord>[];
    bool inData = false;

    for (int i = 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.isEmpty) {
        continue;
      }
      if (!inData) {
        if (line == '@D') {
          inData = true;
          continue;
        }
        if (line.startsWith('@C\t')) {
          final parts = line.split('\t');
          final en = parts.length > 1 ? parts[1].trim() : '';
          final ar = parts.length > 2 ? parts[2].trim() : '';
          countries.add((en, ar));
          continue;
        }
        if (line.startsWith('@Z\t')) {
          final parts = line.split('\t');
          timezones.add(parts.length > 1 ? parts[1].trim() : '');
          continue;
        }
        continue;
      }

      final cols = line.split('\t');
      if (cols.length < 6) {
        continue;
      }
      final nameAr = cols[0].trim();
      final nameEn = cols[1].trim();
      if (nameAr.isEmpty && nameEn.isEmpty) {
        continue;
      }
      final cIdx = int.tryParse(cols[2]) ?? -1;
      final latInt = int.tryParse(cols[3]);
      final lonInt = int.tryParse(cols[4]);
      final tzIdx = int.tryParse(cols[5]) ?? -1;
      if (latInt == null || lonInt == null) {
        continue;
      }
      final lat = latInt / 10000.0;
      final lon = lonInt / 10000.0;
      if (!lat.isFinite ||
          !lon.isFinite ||
          lat < -90.0 ||
          lat > 90.0 ||
          lon < -180.0 ||
          lon > 180.0) {
        continue;
      }

      final countryPair = (cIdx >= 0 && cIdx < countries.length)
          ? countries[cIdx]
          : ('', '');
      final tzRaw =
          (tzIdx >= 0 && tzIdx < timezones.length) ? timezones[tzIdx] : '';

      records.add(
        GeoCityRecord(
          nameAr: nameAr,
          nameEn: nameEn,
          countryAr: countryPair.$2,
          countryEn: countryPair.$1,
          latitude: lat,
          longitude: lon,
          timeZoneId: tzRaw.isEmpty ? null : tzRaw,
          searchNameAr: ArabicNormalizer.normalize(nameAr),
          searchNameEn: nameEn.toLowerCase(),
          searchCountryAr: ArabicNormalizer.normalize(countryPair.$2),
          searchCountryEn: countryPair.$1.toLowerCase(),
        ),
      );
    }

    return CityDatabaseIndex(
      records: List<GeoCityRecord>.unmodifiable(records),
      hasError: false,
    );
  }

  /// دالة بحث نقية مرتّبة: المطابقة التامة أو بداية الاسم أولاً ثم ترتيب السكان.
  static List<GeoCityRecord> searchRecords(
    List<GeoCityRecord> records,
    String query, {
    int limit = 60,
  }) {
    final normalized = ArabicNormalizer.normalize(query);
    if (normalized.isEmpty) {
      return records.take(limit).toList(growable: false);
    }

    final exactOrPrefix = <GeoCityRecord>[];
    final containsMatches = <GeoCityRecord>[];
    final tokens = normalized.split(' ').where((t) => t.isNotEmpty).toList();

    for (final rec in records) {
      final isPrefix = rec.searchNameAr.startsWith(normalized) ||
          rec.searchNameEn.startsWith(normalized);
      if (isPrefix) {
        exactOrPrefix.add(rec);
        if (exactOrPrefix.length >= limit) {
          return exactOrPrefix;
        }
        continue;
      }

      if (containsMatches.length >= limit) {
        continue;
      }

      bool allMatch = true;
      for (final token in tokens) {
        final matched = rec.searchNameAr.contains(token) ||
            rec.searchNameEn.contains(token) ||
            rec.searchCountryAr.contains(token) ||
            rec.searchCountryEn.contains(token);
        if (!matched) {
          allMatch = false;
          break;
        }
      }
      if (allMatch) {
        containsMatches.add(rec);
      }
    }

    if (exactOrPrefix.length >= limit) {
      return exactOrPrefix.take(limit).toList(growable: false);
    }
    final remaining = limit - exactOrPrefix.length;
    return <GeoCityRecord>[
      ...exactOrPrefix,
      ...containsMatches.take(remaining),
    ];
  }
}

/// جلسة بحث خفيفة تحتفظ بقائمة المدن داخل Isolate عامل واحد طوال فترة فتح نافذة البحث
/// وتُغلق فور إغلاق النافذة لمنع تسرب الذاكرة وتفادي نسخ آلاف السجلات عند كل حرف.
class CitySearchSession {
  CitySearchSession._({
    required CityDatabaseIndex index,
    Isolate? isolate,
    SendPort? workerSendPort,
    ReceivePort? responsePort,
  })  : _index = index,
        _isolate = isolate,
        _workerSendPort = workerSendPort,
        _responsePort = responsePort {
    final port = _responsePort;
    if (port != null) {
      _sub = port.listen(_onWorkerMessage);
    }
  }

  final CityDatabaseIndex _index;
  final Isolate? _isolate;
  final SendPort? _workerSendPort;
  final ReceivePort? _responsePort;
  StreamSubscription<dynamic>? _sub;
  final Map<int, Completer<List<GeoCityRecord>>> _pending =
      <int, Completer<List<GeoCityRecord>>>{};
  int _nextId = 0;
  bool _disposed = false;

  static Future<CitySearchSession> open(
    CityDatabaseIndex index, {
    int threshold = 500,
  }) async {
    if (index.records.length < threshold) {
      return CitySearchSession._(index: index);
    }
    final readyPort = ReceivePort();
    Isolate? isolate;
    try {
      isolate = await Isolate.spawn<_WorkerInit>(
        _workerMain,
        _WorkerInit(readyPort.sendPort, index.records),
      );
      final workerPort =
          await readyPort.first.timeout(const Duration(seconds: 5)) as SendPort;
      final responsePort = ReceivePort();
      return CitySearchSession._(
        index: index,
        isolate: isolate,
        workerSendPort: workerPort,
        responsePort: responsePort,
      );
    } catch (_) {
      isolate?.kill(priority: Isolate.immediate);
      return CitySearchSession._(index: index);
    } finally {
      readyPort.close();
    }
  }

  static void _workerMain(_WorkerInit init) {
    final commands = ReceivePort();
    init.readyPort.send(commands.sendPort);
    final records = init.records;
    commands.listen((message) {
      if (message is _SearchRequest) {
        final results = CityDatabase.searchRecords(
          records,
          message.query,
          limit: message.limit,
        );
        message.replyPort.send((message.id, results));
      } else if (message == null) {
        commands.close();
      }
    });
  }

  void _onWorkerMessage(dynamic message) {
    if (message is (int, List<GeoCityRecord>)) {
      final completer = _pending.remove(message.$1);
      completer?.complete(message.$2);
    }
  }

  Future<List<GeoCityRecord>> search(String query, {int limit = 60}) {
    if (_disposed || _index.records.isEmpty) {
      return Future<List<GeoCityRecord>>.value(const <GeoCityRecord>[]);
    }
    final port = _workerSendPort;
    final reply = _responsePort;
    if (port == null || reply == null) {
      return Future<List<GeoCityRecord>>.value(
        CityDatabase.searchRecords(_index.records, query, limit: limit),
      );
    }
    final id = ++_nextId;
    final completer = Completer<List<GeoCityRecord>>();
    _pending[id] = completer;
    port.send(_SearchRequest(id, query, limit, reply.sendPort));
    return completer.future;
  }

  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.complete(const <GeoCityRecord>[]);
      }
    }
    _pending.clear();
    _workerSendPort?.send(null);
    _sub?.cancel();
    _responsePort?.close();
    _isolate?.kill(priority: Isolate.immediate);
  }
}

class _WorkerInit {
  const _WorkerInit(this.readyPort, this.records);
  final SendPort readyPort;
  final List<GeoCityRecord> records;
}

class _SearchRequest {
  const _SearchRequest(this.id, this.query, this.limit, this.replyPort);
  final int id;
  final String query;
  final int limit;
  final SendPort replyPort;
}
