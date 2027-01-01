import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/text/arabic_normalizer.dart';
import '../../models/section_item.dart';
import '../reader/reader_service.dart';
import 'quran_metadata.dart';
import 'quran_models.dart';

/// خدمة تحميل وتحليل ملف tanzil.net (سورة|آية|نص) مرة واحدة في Isolate دون تعديل أي حرف من النص.
class QuranService {
  const QuranService({
    this.readerService = const ReaderService(),
  });

  static const String assetPath = 'assets/data/quran-uthmani.txt';
  static const String metadataAssetPath = QuranMetadata.assetPath;
  static const String tanzilUrl = 'https://tanzil.net';
  static const String quranFontFamily = 'AmiriQuran';
  static const String surahNamesFontFamily = 'SurahNames';
  static const String basmalaText = 'بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ';
  static const String basmalaWithShaddaText =
      'بِّسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ';
  static const int _isolateThresholdChars = 50000;

  // بادئة reader_ تضمن شمولها تلقائياً في النسخ الاحتياطي والاستعادة.
  static const String _ayahBookmarksKey = 'reader_quran_ayah_bookmarks';
  static const String _lastReadAyahKey = 'reader_quran_last_ayah';
  static const String _perSurahPositionsKey = 'reader_quran_surah_positions';
  static const String _favoriteFoldersKey = 'reader_quran_fav_folders';
  static const int maxFolderCount = 20;
  static const int maxFolderNameLength = 40;

  static QuranDocument? _cachedDocument;
  static Future<QuranDocument>? _inFlightLoad;
  static Future<void> _positionWriteQueue = Future<void>.value();
  static Future<void> _folderWriteQueue = Future<void>.value();

  /// يحوّل الأرقام العربية/الفارسية/اللاتينية إلى عدد صحيح آمن أو يعيد null.
  static int? parseArabicOrAsciiInt(String raw) {
    const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
    const extendedIndic = '۰۱۲۳۴۵۶۷۸۹';
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final buffer = StringBuffer();
    for (final rune in trimmed.runes) {
      final ch = String.fromCharCode(rune);
      final idx1 = arabicIndic.indexOf(ch);
      if (idx1 >= 0) {
        buffer.write(idx1);
        continue;
      }
      final idx2 = extendedIndic.indexOf(ch);
      if (idx2 >= 0) {
        buffer.write(idx2);
        continue;
      }
      buffer.write(ch);
    }
    return int.tryParse(buffer.toString());
  }

  static bool _isValidFavoriteItemKey(String key) {
    if (QuranAyahRef.parse(key) != null) {
      return true;
    }
    const prefix = 'quran_surah_';
    if (key.startsWith(prefix)) {
      final n = int.tryParse(key.substring(prefix.length));
      return n != null && n >= 1 && n <= 114;
    }
    return false;
  }

  /// يختار آية اليوم بشكل حتمي بدون إنترنت مباشرة من ملف القرآن نفسه.
  static QuranAyahMatch? pickDailyAyah(QuranDocument document, DateTime date) {
    if (!document.isAvailable || document.totalAyahs <= 0) {
      return null;
    }
    final anchor = DateTime.utc(2025, 1, 1);
    final dayUtc = DateTime.utc(date.year, date.month, date.day);
    final dayOffset = dayUtc.difference(anchor).inDays.abs();
    int remaining = dayOffset % document.totalAyahs;
    for (final surah in document.surahs) {
      if (remaining < surah.ayahCount) {
        return QuranAyahMatch(surah: surah, ayah: surah.ayahs[remaining]);
      }
      remaining -= surah.ayahCount;
    }
    return null;
  }

  /// يحوّل الرقم الصحيح إلى أرقام عربية مشرقية (٠١٢٣٤٥٦٧٨٩).
  static String toArabicDigits(int value) {
    const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
    final raw = value.toString();
    final buffer = StringBuffer();
    for (final code in raw.codeUnits) {
      if (code >= 0x30 && code <= 0x39) {
        buffer.write(arabicIndic[code - 0x30]);
      } else {
        buffer.writeCharCode(code);
      }
    }
    return buffer.toString();
  }

  /// يصحّح عرض أسماء السور الأربعة ذات الهمزة الناقصة أو المكسورة في quran-data.xml
  /// (إبراهيم، سبأ، الإنسان، النبأ) في طبقة العرض فقط دون تعديل ملف البيانات أو الخط.
  static String normalizeDisplaySurahName(int surahNumber, String name) {
    return switch (surahNumber) {
      14 => 'إبراهيم',
      34 => 'سبأ',
      76 => 'الإنسان',
      78 => 'النبأ',
      _ => name,
    };
  }

  /// يعيد اسم السورة المناسب للعرض بخط SurahNames فقط دون تغيير البيانات أو البحث.
  static String displaySurahNameForFont(int surahNumber, String name) {
    return switch (surahNumber) {
      82 => 'الإنفطار',
      84 => 'الإنشقاق',
      _ => normalizeDisplaySurahName(surahNumber, name),
    };
  }

  /// ينسق عنوان السورة للعرض بخط SurahNames: "سورة <الاسم>" مع مراعاة رسم 82 و84.
  static String formatSurahHeadingForFont(int surahNumber, String name) {
    return 'سورة ${displaySurahNameForFont(surahNumber, name)}';
  }

  /// يفصل البسملة المدمجة مع بداية الآية الأولى للعرض والنسخ فقط دون المساس بملفي القرآن.
  /// - الفاتحة (1): تبقى بسملتها آية 1.
  /// - التوبة (9): بلا بسملة.
  /// - السورتان (95 و97): يراعي الشدة على الباء في رسم الملف.
  static ({String? basmala, String text}) splitLeadingBasmala(
    int surahNumber,
    int ayahNumber,
    String ayahText,
  ) {
    if (ayahNumber != 1 || surahNumber == 1 || surahNumber == 9) {
      return (basmala: null, text: ayahText);
    }
    for (final prefix in const <String>[basmalaText, basmalaWithShaddaText]) {
      final withSpace = '$prefix ';
      if (ayahText.startsWith(withSpace) && ayahText.length > withSpace.length) {
        return (
          basmala: prefix,
          text: ayahText.substring(withSpace.length),
        );
      }
    }
    return (basmala: null, text: ayahText);
  }

  /// ينسق الآية للنسخ والمشاركة: نص الآية مع رقمها بين ﴿ ﴾ بالأرقام العربية ثم اسم السورة،
  /// مع فصل البسملة المدمجة من الآية الأولى لغير الفاتحة والتوبة.
  static String formatAyahForShare(QuranSurah surah, QuranAyah ayah) {
    final body = splitLeadingBasmala(
      ayah.surahNumber,
      ayah.ayahNumber,
      ayah.text,
    ).text;
    return '$body ﴿${toArabicDigits(ayah.ayahNumber)}﴾\n${surah.name}';
  }

  /// ينسق السورة كاملة للنسخ: اسم السورة أولاً، ثم البسملة بسطر وحدها (لغير الفاتحة والتوبة)،
  /// ثم الآيات بأرقامها بين ﴿ ﴾ بالأرقام العربية.
  static String formatSurahForShare(QuranSurah surah) {
    final buffer = StringBuffer(surah.name);
    for (int i = 0; i < surah.ayahs.length; i++) {
      final ayah = surah.ayahs[i];
      final split = splitLeadingBasmala(
        ayah.surahNumber,
        ayah.ayahNumber,
        ayah.text,
      );
      if (i == 0 && split.basmala != null) {
        buffer.write('\n${split.basmala}');
      }
      buffer.write('\n${split.text} ﴿${toArabicDigits(ayah.ayahNumber)}﴾');
    }
    return buffer.toString();
  }

  /// ينسق مجموعة آيات محددة بترتيب المصحف للنسخ أو المشاركة،
  /// مع فصل البسملة المدمجة من الآية الأولى لغير الفاتحة والتوبة واستخدام الأرقام العربية.
  static String formatMultipleAyahsForShare(
    Iterable<QuranAyah> ayahs,
    String Function(int surahNumber) surahNameFor,
  ) {
    final sorted = ayahs.toList()
      ..sort((a, b) {
        final bySurah = a.surahNumber.compareTo(b.surahNumber);
        if (bySurah != 0) {
          return bySurah;
        }
        return a.ayahNumber.compareTo(b.ayahNumber);
      });
    if (sorted.isEmpty) {
      return '';
    }
    final buffer = StringBuffer();
    int? currentSurah;
    for (final ayah in sorted) {
      if (currentSurah != null && currentSurah != ayah.surahNumber) {
        buffer.write('\n${surahNameFor(currentSurah)}\n\n');
      } else if (currentSurah != null) {
        buffer.write('\n');
      }
      currentSurah = ayah.surahNumber;
      final body = splitLeadingBasmala(
        ayah.surahNumber,
        ayah.ayahNumber,
        ayah.text,
      ).text;
      buffer.write('$body ﴿${toArabicDigits(ayah.ayahNumber)}﴾');
    }
    if (currentSurah != null) {
      buffer.write('\n${surahNameFor(currentSurah)}');
    }
    return buffer.toString();
  }

  final ReaderService readerService;

  /// دالة نقية لتحليل ملف Tanzil Uthmani:
  /// - تتجاهل أسطر التعليقات (#) في العرض وتستخرجها كما هي لعرض إشعار الحقوق.
  /// - تقسم على أول فاصلين (|) فقط وتحفظ نص الآية حرفياً كما ورد دون trim أو تعديل.
  /// - تبني فهرسَي بحث (هيكلي وإملائي عثماني) لتسهيل البحث بدون تشكيل.
  static QuranDocument parseTanzilText(
    String raw, {
    QuranMetadata metadata = QuranMetadata.empty,
  }) {
    if (raw.isEmpty) {
      return QuranDocument.empty;
    }
    final content = raw.startsWith('\uFEFF') ? raw.substring(1) : raw;
    final lines = content.split('\n');

    final noticeLines = <String>[];
    final bySurah = <int, List<QuranAyah>>{};

    for (final rawLine in lines) {
      final line = rawLine.endsWith('\r')
          ? rawLine.substring(0, rawLine.length - 1)
          : rawLine;
      if (line.isEmpty) {
        continue;
      }

      final trimmedLeft = line.trimLeft();
      if (trimmedLeft.isEmpty) {
        continue;
      }
      if (trimmedLeft.startsWith('#')) {
        final comment = trimmedLeft.substring(1).trim();
        if (comment.isNotEmpty) {
          noticeLines.add(comment);
        }
        continue;
      }

      final firstPipe = line.indexOf('|');
      if (firstPipe <= 0) {
        continue;
      }
      final secondPipe = line.indexOf('|', firstPipe + 1);
      if (secondPipe <= firstPipe + 1) {
        continue;
      }

      final surahNumber = int.tryParse(line.substring(0, firstPipe).trim());
      final ayahNumber =
          int.tryParse(line.substring(firstPipe + 1, secondPipe).trim());
      if (surahNumber == null ||
          ayahNumber == null ||
          surahNumber < 1 ||
          surahNumber > 114 ||
          ayahNumber < 1) {
        continue;
      }

      // يُحفظ نص الآية كما هو حرفياً بدون trim أو أي تغيير.
      final ayahText = line.substring(secondPipe + 1);
      if (ayahText.isEmpty) {
        continue;
      }

      bySurah
          .putIfAbsent(surahNumber, () => <QuranAyah>[])
          .add(
            QuranAyah(
              surahNumber: surahNumber,
              ayahNumber: ayahNumber,
              text: ayahText,
            ),
          );
    }

    if (bySurah.isEmpty) {
      return QuranDocument(
        surahs: const <QuranSurah>[],
        totalAyahs: 0,
        noticeLines: List<String>.unmodifiable(noticeLines),
        metadata: metadata,
      );
    }

    final surahNumbers = bySurah.keys.toList()..sort();
    final surahs = <QuranSurah>[];
    int totalAyahs = 0;

    for (final surahNumber in surahNumbers) {
      final ayahs = bySurah[surahNumber]!
        ..sort((a, b) => a.ayahNumber.compareTo(b.ayahNumber));
      final normalized =
          ayahs.map((a) => ArabicNormalizer.normalizeQuranSkeleton(a.text)).toList(
                growable: false,
              );
      final imlaei =
          ayahs.map((a) => ArabicNormalizer.normalizeQuranImlaei(a.text)).toList(
                growable: false,
              );
      totalAyahs += ayahs.length;
      surahs.add(
        QuranSurah(
          number: surahNumber,
          name: normalizeDisplaySurahName(
            surahNumber,
            metadata.surahNameFor(surahNumber) ??
                QuranSurahNames.nameFor(surahNumber),
          ),
          ayahs: List<QuranAyah>.unmodifiable(ayahs),
          normalizedAyahs: List<String>.unmodifiable(normalized),
          imlaeiAyahs: List<String>.unmodifiable(imlaei),
        ),
      );
    }

    return QuranDocument(
      surahs: List<QuranSurah>.unmodifiable(surahs),
      totalAyahs: totalAyahs,
      noticeLines: List<String>.unmodifiable(noticeLines),
      metadata: metadata,
    );
  }

  Future<String?> _loadOptionalMetadataXml() async {
    try {
      return await rootBundle.loadString(metadataAssetPath);
    } catch (_) {
      return null;
    }
  }

  static QuranDocument _parseRawBundle(String raw, String? xml) {
    final metadata = (xml != null && xml.isNotEmpty)
        ? QuranMetadata.parseTanzilXml(xml)
        : QuranMetadata.empty;
    return parseTanzilText(raw, metadata: metadata);
  }

  Future<QuranDocument> _loadFromBundle({required bool useCache}) async {
    try {
      final results = await Future.wait<String?>(<Future<String?>>[
        rootBundle.loadString(assetPath),
        _loadOptionalMetadataXml(),
      ]);
      final raw = results[0] ?? '';
      final xml = results[1];
      final parsed = raw.length > _isolateThresholdChars
          ? await Isolate.run(() => _parseRawBundle(raw, xml))
          : _parseRawBundle(raw, xml);
      if (useCache && parsed.isAvailable) {
        _cachedDocument = parsed;
      }
      return parsed;
    } catch (_) {
      return QuranDocument.empty;
    } finally {
      if (useCache) {
        _inFlightLoad = null;
      }
    }
  }

  /// يحمّل ملف القرآن مرة واحدة فقط مع دمج الطلبات المتزامنة وتخزينه في الذاكرة.
  Future<QuranDocument> loadDocument({bool useCache = true}) {
    if (useCache) {
      final cached = _cachedDocument;
      if (cached != null && cached.isAvailable) {
        return Future<QuranDocument>.value(cached);
      }
      final pending = _inFlightLoad;
      if (pending != null) {
        return pending;
      }
      final started = _loadFromBundle(useCache: true);
      _inFlightLoad = started;
      return started;
    }
    return _loadFromBundle(useCache: false);
  }

  static void clearCache() {
    _cachedDocument = null;
    _inFlightLoad = null;
    _positionWriteQueue = Future<void>.value();
    _folderWriteQueue = Future<void>.value();
  }

  Future<Set<String>> loadFavorites() {
    return readerService.loadFavorites(AppSectionId.quran);
  }

  Future<void> saveFavorites(Set<String> ids) {
    return readerService.saveFavorites(AppSectionId.quran, ids);
  }

  Future<Set<String>> loadAyahBookmarks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_ayahBookmarksKey) ?? const <String>[];
      return list.where((e) => QuranAyahRef.parse(e) != null).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> saveAyahBookmarks(Set<String> refs) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final sorted = refs.where((e) => QuranAyahRef.parse(e) != null).toList()
        ..sort((a, b) {
          final pa = QuranAyahRef.parse(a)!;
          final pb = QuranAyahRef.parse(b)!;
          final sCmp = pa.surahNumber.compareTo(pb.surahNumber);
          return sCmp != 0 ? sCmp : pa.ayahNumber.compareTo(pb.ayahNumber);
        });
      await prefs.setStringList(_ayahBookmarksKey, sorted);
    } catch (_) {
      // يستمر التطبيق بدون توقف.
    }
  }

  Future<bool> toggleAyahBookmark(int surahNumber, int ayahNumber) async {
    final key = QuranAyahRef.key(surahNumber, ayahNumber);
    final bookmarks = await loadAyahBookmarks();
    final added = bookmarks.add(key);
    if (!added) {
      bookmarks.remove(key);
    }
    await saveAyahBookmarks(bookmarks);
    return added;
  }

  Future<double> loadFontScale() {
    return readerService.loadFontScale();
  }

  Future<void> saveFontScale(double scale) {
    return readerService.saveFontScale(scale);
  }

  Future<LastReadPosition?> loadLastRead() {
    return readerService.loadLastRead(AppSectionId.quran);
  }

  Future<void> saveLastRead(String surahId, double scrollOffset) {
    return readerService.saveLastRead(AppSectionId.quran, surahId, scrollOffset);
  }

  Future<({int surahNumber, int ayahNumber})?> loadLastReadAyah() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_lastReadAyahKey);
      if (raw == null || raw.isEmpty) {
        return null;
      }
      return QuranAyahRef.parse(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLastReadAyah(int surahNumber, int ayahNumber) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _lastReadAyahKey,
        QuranAyahRef.key(surahNumber, ayahNumber),
      );
    } catch (_) {
      // يستمر التطبيق بدون توقف.
    }
  }

  /// يحمّل مواضع القراءة المحفوظة لكل سورة مع فحص صارم للحدود وتجاهل البيانات التالفة.
  Future<Map<int, QuranSurahPosition>> loadSurahPositions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_perSurahPositionsKey);
      if (raw == null || raw.isEmpty) {
        return <int, QuranSurahPosition>{};
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return <int, QuranSurahPosition>{};
      }
      final result = <int, QuranSurahPosition>{};
      for (final entry in decoded.entries) {
        final surahNum = int.tryParse(entry.key);
        if (surahNum == null || surahNum < 1 || surahNum > 114) {
          continue;
        }
        final val = entry.value;
        if (val is! Map<String, dynamic>) {
          continue;
        }
        final ayahRaw = val['a'];
        if (ayahRaw is! int || ayahRaw < 1 || ayahRaw > 286) {
          continue;
        }
        final offsetRaw = val['o'];
        double scrollOffset = 0.0;
        if (offsetRaw is num) {
          final asDouble = offsetRaw.toDouble();
          if (asDouble.isFinite && asDouble >= 0) {
            scrollOffset = asDouble;
          }
        }
        result[surahNum] = QuranSurahPosition(
          ayahNumber: ayahRaw,
          scrollOffset: scrollOffset,
        );
      }
      return result;
    } catch (_) {
      return <int, QuranSurahPosition>{};
    }
  }

  Future<QuranSurahPosition?> loadSurahPosition(int surahNumber) async {
    if (surahNumber < 1 || surahNumber > 114) {
      return null;
    }
    final all = await loadSurahPositions();
    return all[surahNumber];
  }

  /// يحفظ موضع القراءة الخاص بسورة معينة بصيغة JSON مدمجة (~2-3 كيلوبايت كحد أقصى لكل السور)
  /// مع تسلسل عمليات الكتابة لمنع فقدان أي تحديث عند التنقل السريع بين السور.
  Future<void> saveSurahPosition(
    int surahNumber,
    int ayahNumber,
    double scrollOffset,
  ) {
    if (surahNumber < 1 ||
        surahNumber > 114 ||
        ayahNumber < 1 ||
        ayahNumber > 286 ||
        !scrollOffset.isFinite ||
        scrollOffset < 0) {
      return Future<void>.value();
    }
    final nextWrite = _positionWriteQueue.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final current = await loadSurahPositions();
        final roundedOffset = (scrollOffset * 10).round() / 10.0;
        current[surahNumber] = QuranSurahPosition(
          ayahNumber: ayahNumber,
          scrollOffset: roundedOffset,
        );
        final encoded = <String, Map<String, num>>{};
        final keys = current.keys.toList()..sort();
        for (final k in keys) {
          final pos = current[k]!;
          encoded['$k'] = <String, num>{
            'a': pos.ayahNumber,
            'o': pos.scrollOffset,
          };
        }
        await prefs.setString(_perSurahPositionsKey, jsonEncode(encoded));
      } catch (_) {
        // يستمر التطبيق بدون توقف.
      }
    });
    _positionWriteQueue = nextWrite.catchError((_) {});
    return nextWrite;
  }

  /// يحمّل مجلدات المفضلة دون التأثير على المفضلة القديمة (التي تظل ظاهرة في "الكل").
  Future<Map<String, Set<String>>> loadFavoriteFolders() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_favoriteFoldersKey);
      if (raw == null || raw.isEmpty) {
        return <String, Set<String>>{};
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return <String, Set<String>>{};
      }
      final result = <String, Set<String>>{};
      for (final entry in decoded.entries) {
        if (result.length >= maxFolderCount) {
          break;
        }
        final name = entry.key.trim();
        if (name.isEmpty || name.length > maxFolderNameLength) {
          continue;
        }
        final rawItems = entry.value;
        if (rawItems is! List<dynamic>) {
          continue;
        }
        final items = <String>{};
        for (final item in rawItems) {
          if (item is String && _isValidFavoriteItemKey(item)) {
            items.add(item);
          }
        }
        result[name] = items;
      }
      return result;
    } catch (_) {
      return <String, Set<String>>{};
    }
  }

  Future<void> _mutateFavoriteFolders(
    void Function(Map<String, Set<String>> folders) mutator,
  ) {
    final nextWrite = _folderWriteQueue.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final current = await loadFavoriteFolders();
        mutator(current);
        final encoded = <String, List<String>>{};
        final names = current.keys.toList()..sort();
        for (final name in names) {
          final sortedItems = current[name]!
              .where(_isValidFavoriteItemKey)
              .toList()
            ..sort();
          encoded[name] = sortedItems;
        }
        await prefs.setString(_favoriteFoldersKey, jsonEncode(encoded));
      } catch (_) {
        // يستمر التطبيق بدون توقف.
      }
    });
    _folderWriteQueue = nextWrite.catchError((_) {});
    return nextWrite;
  }

  Future<void> createFavoriteFolder(String rawName) async {
    final name = rawName.trim();
    if (name.isEmpty || name.length > maxFolderNameLength) {
      return;
    }
    await _mutateFavoriteFolders((folders) {
      if (folders.length >= maxFolderCount && !folders.containsKey(name)) {
        return;
      }
      folders.putIfAbsent(name, () => <String>{});
    });
  }

  /// يحذف المجلد فقط دون حذف السور أو الآيات المحفوظة في المفضلة.
  Future<void> deleteFavoriteFolder(String name) async {
    await _mutateFavoriteFolders((folders) {
      folders.remove(name.trim());
    });
  }

  Future<void> toggleItemInFolder(String folderName, String itemKey) async {
    final name = folderName.trim();
    if (name.isEmpty || !_isValidFavoriteItemKey(itemKey)) {
      return;
    }
    await _mutateFavoriteFolders((folders) {
      if (folders.length >= maxFolderCount && !folders.containsKey(name)) {
        return;
      }
      final items = folders.putIfAbsent(name, () => <String>{});
      if (!items.remove(itemKey)) {
        items.add(itemKey);
      }
    });
  }
}

/// موضع القراءة المحفوظ لسورة واحدة (رقم الآية وموضع التمرير).
class QuranSurahPosition {
  const QuranSurahPosition({
    required this.ayahNumber,
    this.scrollOffset = 0.0,
  });

  final int ayahNumber;
  final double scrollOffset;
}
