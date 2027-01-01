/// نوع نزول السورة كما يرد في ملف quran-data.xml من مشروع تنزيل.
enum RevelationType {
  meccan,
  medinan,
}

/// نوع السجدة في القرآن الكريم كما يرد في ملف quran-data.xml.
enum SajdaType {
  obligatory,
  recommended,
}

/// موضع بداية تقسيم قرآني (جزء، ربع حزب، أو صفحة) من ملف quran-data.xml.
class QuranDivisionStart {
  const QuranDivisionStart({
    required this.number,
    required this.surahNumber,
    required this.ayahNumber,
  });

  final int number;
  final int surahNumber;
  final int ayahNumber;
}

/// بداية جزء قرآني واحدة كما ترد في ملف quran-data.xml (دون أي بيانات مكتوبة يدوياً).
typedef QuranJuzStart = QuranDivisionStart;

/// علامة سجدة قرآنية واحدة مستخرجة من ملف quran-data.xml.
class QuranSajda {
  const QuranSajda({
    required this.index,
    required this.surahNumber,
    required this.ayahNumber,
    required this.type,
  });

  final int index;
  final int surahNumber;
  final int ayahNumber;
  final SajdaType type;

  bool get isObligatory => type == SajdaType.obligatory;
  String get refKey => '$surahNumber:$ayahNumber';
}

/// بيانات السور والأجزاء والأحزاب والصفحات والسجدات المستخرجة حصراً من ملف
/// tanzil.net (`assets/data/quran-data.xml`) دون تعديل الملف.
class QuranMetadata {
  const QuranMetadata({
    required this.surahNames,
    this.surahTranslitNames = const <int, String>{},
    required this.revelationTypes,
    required this.juzStarts,
    required this.hizbQuarters,
    required this.pageStarts,
    required this.sajdas,
    required this.sajdasByKey,
    this.hizbStartsCached = const <QuranDivisionStart>[],
  });

  static const String assetPath = 'assets/data/quran-data.xml';

  static const QuranMetadata empty = QuranMetadata(
    surahNames: <int, String>{},
    surahTranslitNames: <int, String>{},
    revelationTypes: <int, RevelationType>{},
    juzStarts: <QuranJuzStart>[],
    hizbQuarters: <QuranDivisionStart>[],
    pageStarts: <QuranDivisionStart>[],
    sajdas: <QuranSajda>[],
    sajdasByKey: <String, QuranSajda>{},
  );

  final Map<int, String> surahNames;
  final Map<int, String> surahTranslitNames;
  final Map<int, RevelationType> revelationTypes;
  final List<QuranJuzStart> juzStarts;
  final List<QuranDivisionStart> hizbQuarters;
  final List<QuranDivisionStart> pageStarts;
  final List<QuranSajda> sajdas;
  final Map<String, QuranSajda> sajdasByKey;
  final List<QuranDivisionStart> hizbStartsCached;

  bool get hasSurahNames => surahNames.isNotEmpty;
  bool get hasSurahTranslitNames => surahTranslitNames.isNotEmpty;
  bool get hasRevelationTypes => revelationTypes.isNotEmpty;
  bool get hasJuz => juzStarts.isNotEmpty;
  bool get hasHizbs => hizbQuarters.isNotEmpty;
  bool get hasPages => pageStarts.isNotEmpty;
  bool get hasSajdas => sajdas.isNotEmpty;

  bool get isAvailable =>
      hasSurahNames ||
      hasSurahTranslitNames ||
      hasRevelationTypes ||
      hasJuz ||
      hasHizbs ||
      hasPages ||
      hasSajdas;

  /// السور التي تُعدّ كل اثنتين منها سورة واحدة في الصلاة الواجبة (الضحى والشرح، الفيل وقريش).
  static const Set<int> prayerPairSurahs = <int>{93, 94, 105, 106};

  String? surahNameFor(int surahNumber) => surahNames[surahNumber];

  String? surahTranslitNameFor(int surahNumber) =>
      surahTranslitNames[surahNumber];

  RevelationType? revelationTypeFor(int surahNumber) =>
      revelationTypes[surahNumber];

  List<QuranSajda> get obligatorySajdas =>
      sajdas.where((s) => s.isObligatory).toList(growable: false);

  List<QuranSajda> get recommendedSajdas =>
      sajdas.where((s) => !s.isObligatory).toList(growable: false);

  QuranSajda? sajdaForAyah(int surahNumber, int ayahNumber) =>
      sajdasByKey['$surahNumber:$ayahNumber'];

  static int? _findDivision(
    List<QuranDivisionStart> divisions,
    int surahNumber,
    int ayahNumber,
  ) {
    final len = divisions.length;
    if (len == 0) {
      return null;
    }
    int low = 0;
    int high = len - 1;
    int foundIdx = -1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      final div = divisions[mid];
      final afterOrEqual = surahNumber > div.surahNumber ||
          (surahNumber == div.surahNumber && ayahNumber >= div.ayahNumber);
      if (afterOrEqual) {
        foundIdx = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return foundIdx >= 0 ? divisions[foundIdx].number : divisions.first.number;
  }

  /// يحسب رقم الجزء الذي تقع فيه الآية اعتماداً على حدود الأجزاء المقروءة من quran-data.xml.
  int? juzForAyah(int surahNumber, int ayahNumber) =>
      _findDivision(juzStarts, surahNumber, ayahNumber);

  /// يحسب نطاق الأجزاء التي تمتد فيها السورة (مثلاً: جزء 1 فقط، أو من 1 إلى 3).
  ({int start, int end})? juzRangeForSurah(int surahNumber, int ayahCount) {
    if (juzStarts.isEmpty || ayahCount < 1) {
      return null;
    }
    final start = juzForAyah(surahNumber, 1);
    final end = juzForAyah(surahNumber, ayahCount);
    if (start == null || end == null) {
      return null;
    }
    return (start: start, end: end);
  }

  /// يحسب رقم الحزب (1..60) ورقم الربع داخل الحزب (1..4) من `<hizbs>` (240 ربعاً).
  ({int hizb, int quarter})? hizbForAyah(int surahNumber, int ayahNumber) {
    final quarterIndex = _findDivision(hizbQuarters, surahNumber, ayahNumber);
    if (quarterIndex == null) {
      return null;
    }
    final hizb = ((quarterIndex - 1) ~/ 4) + 1;
    final quarter = ((quarterIndex - 1) % 4) + 1;
    return (hizb: hizb, quarter: quarter);
  }

  /// بدايات الأحزاب الـ 60 المستخرجة من أرباع الأحزاب (240 ربعاً) في quran-data.xml.
  List<QuranDivisionStart> get hizbStarts {
    if (hizbStartsCached.isNotEmpty) {
      return hizbStartsCached;
    }
    if (hizbQuarters.isEmpty) {
      return const <QuranDivisionStart>[];
    }
    final list = <QuranDivisionStart>[];
    for (final q in hizbQuarters) {
      if ((q.number - 1) % 4 == 0) {
        list.add(
          QuranDivisionStart(
            number: ((q.number - 1) ~/ 4) + 1,
            surahNumber: q.surahNumber,
            ayahNumber: q.ayahNumber,
          ),
        );
      }
    }
    return List<QuranDivisionStart>.unmodifiable(list);
  }

  static QuranDivisionStart? _divisionStartFor(
    List<QuranDivisionStart> divisions,
    int number,
  ) {
    if (number < 1 || divisions.isEmpty) {
      return null;
    }
    if (number <= divisions.length && divisions[number - 1].number == number) {
      return divisions[number - 1];
    }
    for (final div in divisions) {
      if (div.number == number) {
        return div;
      }
    }
    return null;
  }

  /// يعيد موضع بداية جزء محدد (1..30) من `<juzs>`.
  QuranDivisionStart? juzStartFor(int juzNumber) =>
      _divisionStartFor(juzStarts, juzNumber);

  /// يعيد موضع بداية حزب محدد (1..60) من `<hizbs>`.
  QuranDivisionStart? hizbStartFor(int hizbNumber) =>
      _divisionStartFor(hizbStarts, hizbNumber);

  /// يعيد موضع بداية صفحة محددة (1..604) من `<pages>`.
  QuranDivisionStart? pageStartFor(int pageNumber) =>
      _divisionStartFor(pageStarts, pageNumber);

  /// يحسب رقم الصفحة (1..604) من `<pages>`.
  int? pageForAyah(int surahNumber, int ayahNumber) =>
      _findDivision(pageStarts, surahNumber, ayahNumber);

  /// يحسب نطاق الصفحات التي تمتد فيها السورة.
  ({int start, int end})? pageRangeForSurah(int surahNumber, int ayahCount) {
    if (pageStarts.isEmpty || ayahCount < 1) {
      return null;
    }
    final start = pageForAyah(surahNumber, 1);
    final end = pageForAyah(surahNumber, ayahCount);
    if (start == null || end == null) {
      return null;
    }
    return (start: start, end: end);
  }

  /// يعيد بداية الصفحة ونهايتها (بداية الصفحة التالية إن وجدت) لاستخراج آيات الصفحة بدقة من quran-data.xml.
  ({
    int startSurah,
    int startAyah,
    int? nextStartSurah,
    int? nextStartAyah,
  })? pageBoundsFor(int pageNumber) {
    final start = pageStartFor(pageNumber);
    if (start == null) {
      return null;
    }
    final next = pageStartFor(pageNumber + 1);
    return (
      startSurah: start.surahNumber,
      startAyah: start.ayahNumber,
      nextStartSurah: next?.surahNumber,
      nextStartAyah: next?.ayahNumber,
    );
  }

  static final RegExp _suraTagPattern = RegExp(
    r'<sura\b([^>]*?)/?>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _juzTagPattern = RegExp(
    r'<juz\b([^>]*?)/?>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _quarterTagPattern = RegExp(
    r'<quarter\b([^>]*?)/?>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _pageTagPattern = RegExp(
    r'<page\b([^>]*?)/?>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _sajdaTagPattern = RegExp(
    r'<sajda\b([^>]*?)/?>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _attrPattern = RegExp(
    r'([a-zA-Z_][\w-]*)\s*=\s*(?:"([^"]*)"|'
    r"'([^']*)')",
  );

  static Map<String, String> _parseAttributes(String rawAttrs) {
    final attrs = <String, String>{};
    for (final match in _attrPattern.allMatches(rawAttrs)) {
      final key = match.group(1)?.toLowerCase();
      final value = match.group(2) ?? match.group(3) ?? '';
      if (key != null && key.isNotEmpty) {
        attrs[key] = value.trim();
      }
    }
    return attrs;
  }

  static List<QuranDivisionStart> _parseDivisions(
    String content,
    RegExp pattern,
    int maxIndex,
  ) {
    final byNumber = <int, QuranDivisionStart>{};
    for (final match in pattern.allMatches(content)) {
      final attrs = _parseAttributes(match.group(1) ?? '');
      final index = int.tryParse(attrs['index'] ?? '');
      final sura = int.tryParse(attrs['sura'] ?? '');
      final aya = int.tryParse(attrs['aya'] ?? '');
      if (index == null ||
          sura == null ||
          aya == null ||
          index < 1 ||
          index > maxIndex ||
          sura < 1 ||
          sura > 114 ||
          aya < 1) {
        continue;
      }
      byNumber[index] = QuranDivisionStart(
        number: index,
        surahNumber: sura,
        ayahNumber: aya,
      );
    }
    return byNumber.values.toList()
      ..sort((a, b) => a.number.compareTo(b.number));
  }

  /// دالة نقية لتحليل ملف تنزيل `quran-data.xml` دون الاعتماد على حزم خارجية.
  /// - تعرض سجدة سورة فصلت (41) عند الآية 37 بدلاً من 38 دون تعديل الملف.
  static QuranMetadata parseTanzilXml(String xml) {
    if (xml.trim().isEmpty) {
      return empty;
    }
    final content = xml.startsWith('\uFEFF') ? xml.substring(1) : xml;

    final names = <int, String>{};
    final translitNames = <int, String>{};
    final revelation = <int, RevelationType>{};
    for (final match in _suraTagPattern.allMatches(content)) {
      final attrs = _parseAttributes(match.group(1) ?? '');
      final index = int.tryParse(attrs['index'] ?? '');
      if (index == null || index < 1 || index > 114) {
        continue;
      }
      final rawName = (attrs['name'] ?? '').trim();
      if (rawName.isNotEmpty) {
        names[index] = rawName;
      }
      final rawTname = (attrs['tname'] ?? '').trim();
      if (rawTname.isNotEmpty) {
        translitNames[index] = rawTname;
      }
      final rawType = (attrs['type'] ?? '').toLowerCase();
      if (rawType == 'meccan') {
        revelation[index] = RevelationType.meccan;
      } else if (rawType == 'medinan') {
        revelation[index] = RevelationType.medinan;
      }
    }

    final sortedJuz = _parseDivisions(content, _juzTagPattern, 30);
    final sortedQuarters = _parseDivisions(content, _quarterTagPattern, 240);
    final sortedPages = _parseDivisions(content, _pageTagPattern, 604);

    final sajdaList = <QuranSajda>[];
    final sajdaMap = <String, QuranSajda>{};
    for (final match in _sajdaTagPattern.allMatches(content)) {
      final attrs = _parseAttributes(match.group(1) ?? '');
      final index = int.tryParse(attrs['index'] ?? '');
      final sura = int.tryParse(attrs['sura'] ?? '');
      final rawAya = int.tryParse(attrs['aya'] ?? '');
      final rawType = (attrs['type'] ?? '').toLowerCase();
      if (index == null ||
          sura == null ||
          rawAya == null ||
          sura < 1 ||
          sura > 114 ||
          rawAya < 1) {
        continue;
      }
      final SajdaType? type = rawType == 'obligatory'
          ? SajdaType.obligatory
          : rawType == 'recommended'
              ? SajdaType.recommended
              : null;
      if (type == null) {
        continue;
      }
      // يعرض التطبيق سجدة سورة فصلت عند الآية 37 بدلاً من 38 دون تعديل ملف quran-data.xml.
      final displayAya =
          (sura == 41 && rawAya == 38 && type == SajdaType.obligatory)
              ? 37
              : rawAya;
      final sajda = QuranSajda(
        index: index,
        surahNumber: sura,
        ayahNumber: displayAya,
        type: type,
      );
      sajdaList.add(sajda);
      sajdaMap[sajda.refKey] = sajda;
    }
    sajdaList.sort((a, b) => a.index.compareTo(b.index));

    if (names.isEmpty &&
        translitNames.isEmpty &&
        revelation.isEmpty &&
        sortedJuz.isEmpty &&
        sortedQuarters.isEmpty &&
        sortedPages.isEmpty &&
        sajdaList.isEmpty) {
      return empty;
    }

    final precomputedHizbStarts = <QuranDivisionStart>[
      for (final q in sortedQuarters)
        if ((q.number - 1) % 4 == 0)
          QuranDivisionStart(
            number: ((q.number - 1) ~/ 4) + 1,
            surahNumber: q.surahNumber,
            ayahNumber: q.ayahNumber,
          ),
    ];

    return QuranMetadata(
      surahNames: Map<int, String>.unmodifiable(names),
      surahTranslitNames: Map<int, String>.unmodifiable(translitNames),
      revelationTypes: Map<int, RevelationType>.unmodifiable(revelation),
      juzStarts: List<QuranJuzStart>.unmodifiable(sortedJuz),
      hizbQuarters: List<QuranDivisionStart>.unmodifiable(sortedQuarters),
      pageStarts: List<QuranDivisionStart>.unmodifiable(sortedPages),
      sajdas: List<QuranSajda>.unmodifiable(sajdaList),
      sajdasByKey: Map<String, QuranSajda>.unmodifiable(sajdaMap),
      hizbStartsCached:
          List<QuranDivisionStart>.unmodifiable(precomputedHizbStarts),
    );
  }
}
