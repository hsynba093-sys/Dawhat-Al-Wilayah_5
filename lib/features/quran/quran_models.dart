import '../../core/text/arabic_normalizer.dart';
import 'quran_metadata.dart';

/// مرجع ثابت لآية واحدة (يُستخدم في المفضلة والانتقال المباشر).
abstract final class QuranAyahRef {
  static String key(int surahNumber, int ayahNumber) =>
      '$surahNumber:$ayahNumber';

  static ({int surahNumber, int ayahNumber})? parse(String raw) {
    final idx = raw.indexOf(':');
    if (idx <= 0 || idx >= raw.length - 1) {
      return null;
    }
    final s = int.tryParse(raw.substring(0, idx));
    final a = int.tryParse(raw.substring(idx + 1));
    if (s == null || a == null || s < 1 || s > 114 || a < 1) {
      return null;
    }
    return (surahNumber: s, ayahNumber: a);
  }
}

/// نتيجة بحث تشير إلى آية محددة بالضبط مع سورتها.
class QuranAyahMatch {
  const QuranAyahMatch({
    required this.surah,
    required this.ayah,
  });

  final QuranSurah surah;
  final QuranAyah ayah;
}

/// آية واحدة كما وردت حرفياً من ملف assets/data/quran-uthmani.txt دون أي تعديل.
class QuranAyah {
  const QuranAyah({
    required this.surahNumber,
    required this.ayahNumber,
    required this.text,
  });

  final int surahNumber;
  final int ayahNumber;
  final String text;

  String get refKey => QuranAyahRef.key(surahNumber, ayahNumber);
}

/// سورة كاملة مع فهرسَي بحث مطبّعين (هيكلي وإملائي عثماني) دون المساس بالنص الأصلي للآيات.
class QuranSurah {
  QuranSurah({
    required this.number,
    required this.name,
    required this.ayahs,
    required this.normalizedAyahs,
    List<String>? imlaeiAyahs,
  })  : normalizedName = ArabicNormalizer.normalize(name),
        imlaeiAyahs = imlaeiAyahs ??
            List<String>.unmodifiable(
              ayahs.map((a) => ArabicNormalizer.normalizeQuranImlaei(a.text)),
            );

  final int number;
  final String name;
  final List<QuranAyah> ayahs;
  final List<String> normalizedAyahs;
  final List<String> imlaeiAyahs;
  final String normalizedName;

  int get ayahCount => ayahs.length;

  String get id => 'quran_surah_$number';

  /// يُرجع الآية برقمها بمسار سريع O(1) مع تراجع خطي عند اختلاف الفهرسة.
  QuranAyah? ayahByNumber(int ayahNumber) {
    if (ayahNumber < 1) {
      return null;
    }
    final fastIndex = ayahNumber - 1;
    if (fastIndex >= 0 &&
        fastIndex < ayahs.length &&
        ayahs[fastIndex].ayahNumber == ayahNumber) {
      return ayahs[fastIndex];
    }
    for (final ayah in ayahs) {
      if (ayah.ayahNumber == ayahNumber) {
        return ayah;
      }
    }
    return null;
  }

  /// يتحقق من مطابقة آية واحدة بفهرسها للبحث بدون تشكيل مع مراعاة الرسم العثماني.
  bool matchesAyahAt(
    int index,
    String normalizedQuery, [
    String? imlaeiQuery,
  ]) {
    if (normalizedQuery.isEmpty) {
      return true;
    }
    if (ayahs[index].ayahNumber.toString() == normalizedQuery) {
      return true;
    }
    if (normalizedAyahs[index].contains(normalizedQuery)) {
      return true;
    }
    if (index < imlaeiAyahs.length) {
      if (imlaeiAyahs[index].contains(normalizedQuery)) {
        return true;
      }
      if (imlaeiQuery != null &&
          imlaeiQuery.isNotEmpty &&
          imlaeiQuery != normalizedQuery &&
          imlaeiAyahs[index].contains(imlaeiQuery)) {
        return true;
      }
    }
    return false;
  }

  /// يبحث داخل اسم السورة أو رقمها أو نصوص آياتها بدون تشكيل أو فروق همزات ورسم عثماني.
  ({int matchCount, QuranAyah? firstMatch}) search(String normalizedQuery) {
    final qSk = ArabicNormalizer.normalizeQuranSkeleton(normalizedQuery);
    if (qSk.isEmpty) {
      return (matchCount: 0, firstMatch: null);
    }
    if (number.toString() == qSk || normalizedName.contains(qSk)) {
      return (
        matchCount: ayahs.isNotEmpty ? 1 : 0,
        firstMatch: ayahs.isNotEmpty ? ayahs.first : null,
      );
    }
    final qIm = ArabicNormalizer.normalizeQuranImlaei(normalizedQuery);
    int count = 0;
    QuranAyah? first;
    for (int i = 0; i < ayahs.length; i++) {
      if (matchesAyahAt(i, qSk, qIm)) {
        first ??= ayahs[i];
        count += 1;
      }
    }
    return (matchCount: count, firstMatch: first);
  }

  /// يعيد جميع الآيات المطابقة للبحث في هذه السورة.
  List<QuranAyah> searchAyahs(String rawQuery) {
    final qSk = ArabicNormalizer.normalizeQuranSkeleton(rawQuery);
    if (qSk.isEmpty) {
      return ayahs;
    }
    final qIm = ArabicNormalizer.normalizeQuranImlaei(rawQuery);
    final matches = <QuranAyah>[];
    for (int i = 0; i < ayahs.length; i++) {
      if (matchesAyahAt(i, qSk, qIm)) {
        matches.add(ayahs[i]);
      }
    }
    return matches;
  }
}

/// نتيجة قراءة ملف tanzil.net متضمنة السور وإشعار الحقوق والبيانات الإضافية الاختيارية من quran-data.xml.
class QuranDocument {
  const QuranDocument({
    required this.surahs,
    required this.totalAyahs,
    required this.noticeLines,
    this.metadata = QuranMetadata.empty,
  });

  static const QuranDocument empty = QuranDocument(
    surahs: <QuranSurah>[],
    totalAyahs: 0,
    noticeLines: <String>[],
  );

  final List<QuranSurah> surahs;
  final int totalAyahs;
  final List<String> noticeLines;
  final QuranMetadata metadata;

  bool get isAvailable => surahs.isNotEmpty;

  QuranDocument withMetadata(QuranMetadata nextMetadata) {
    return QuranDocument(
      surahs: surahs,
      totalAyahs: totalAyahs,
      noticeLines: noticeLines,
      metadata: nextMetadata,
    );
  }

  QuranSurah? findById(String id) {
    for (final surah in surahs) {
      if (surah.id == id) {
        return surah;
      }
    }
    return null;
  }

  QuranSurah? findByNumber(int number) {
    if (number >= 1 &&
        number <= surahs.length &&
        surahs[number - 1].number == number) {
      return surahs[number - 1];
    }
    for (final surah in surahs) {
      if (surah.number == number) {
        return surah;
      }
    }
    return null;
  }

  QuranAyah? findAyah(int surahNumber, int ayahNumber) {
    final surah = findByNumber(surahNumber);
    if (surah == null) {
      return null;
    }
    if (ayahNumber >= 1 &&
        ayahNumber <= surah.ayahs.length &&
        surah.ayahs[ayahNumber - 1].ayahNumber == ayahNumber) {
      return surah.ayahs[ayahNumber - 1];
    }
    for (final ayah in surah.ayahs) {
      if (ayah.ayahNumber == ayahNumber) {
        return ayah;
      }
    }
    return null;
  }

  /// بحث شامل في جميع الآيات بدون تشكيل ومع مراعاة الرسم العثماني.
  List<QuranAyahMatch> searchAyahs(String rawQuery, {int? limit}) {
    final qSk = ArabicNormalizer.normalizeQuranSkeleton(rawQuery);
    if (qSk.isEmpty) {
      return const <QuranAyahMatch>[];
    }
    final qIm = ArabicNormalizer.normalizeQuranImlaei(rawQuery);
    final results = <QuranAyahMatch>[];
    for (final surah in surahs) {
      for (int i = 0; i < surah.ayahs.length; i++) {
        if (surah.matchesAyahAt(i, qSk, qIm)) {
          results.add(QuranAyahMatch(surah: surah, ayah: surah.ayahs[i]));
          if (limit != null && results.length >= limit) {
            return results;
          }
        }
      }
    }
    return results;
  }

  /// يعيد جميع الآيات الواقعة في صفحة محددة (1..604) بالترتيب وحرفياً كما وردت في quran-uthmani.txt.
  List<QuranAyah> ayahsOnPage(int pageNumber) {
    final bounds = metadata.pageBoundsFor(pageNumber);
    if (bounds == null || surahs.isEmpty) {
      return const <QuranAyah>[];
    }
    final endSurah = bounds.nextStartSurah ?? 114;
    final ayahs = <QuranAyah>[];
    int startIdx = 0;
    if (bounds.startSurah >= 1 &&
        bounds.startSurah <= surahs.length &&
        surahs[bounds.startSurah - 1].number == bounds.startSurah) {
      startIdx = bounds.startSurah - 1;
    }
    for (int si = startIdx; si < surahs.length; si++) {
      final surah = surahs[si];
      if (surah.number < bounds.startSurah) {
        continue;
      }
      if (surah.number > endSurah) {
        break;
      }
      final surahAyahs = surah.ayahs;
      int ai = 0;
      if (surah.number == bounds.startSurah &&
          bounds.startAyah >= 1 &&
          bounds.startAyah <= surahAyahs.length &&
          surahAyahs[bounds.startAyah - 1].ayahNumber == bounds.startAyah) {
        ai = bounds.startAyah - 1;
      }
      for (; ai < surahAyahs.length; ai++) {
        final ayah = surahAyahs[ai];
        if (surah.number == bounds.startSurah &&
            ayah.ayahNumber < bounds.startAyah) {
          continue;
        }
        if (bounds.nextStartSurah != null &&
            bounds.nextStartAyah != null &&
            surah.number == bounds.nextStartSurah &&
            ayah.ayahNumber >= bounds.nextStartAyah!) {
          return ayahs;
        }
        ayahs.add(ayah);
      }
    }
    return ayahs;
  }
}

/// أسماء السور الـ 114 بالترتيب الرسمي للمصحف.
abstract final class QuranSurahNames {
  static const List<String> arabic = <String>[
    'الفاتحة',
    'البقرة',
    'آل عمران',
    'النساء',
    'المائدة',
    'الأنعام',
    'الأعراف',
    'الأنفال',
    'التوبة',
    'يونس',
    'هود',
    'يوسف',
    'الرعد',
    'إبراهيم',
    'الحجر',
    'النحل',
    'الإسراء',
    'الكهف',
    'مريم',
    'طه',
    'الأنبياء',
    'الحج',
    'المؤمنون',
    'النور',
    'الفرقان',
    'الشعراء',
    'النمل',
    'القصص',
    'العنكبوت',
    'الروم',
    'لقمان',
    'السجدة',
    'الأحزاب',
    'سبأ',
    'فاطر',
    'يس',
    'الصافات',
    'ص',
    'الزمر',
    'غافر',
    'فصلت',
    'الشورى',
    'الزخرف',
    'الدخان',
    'الجاثية',
    'الأحقاف',
    'محمد',
    'الفتح',
    'الحجرات',
    'ق',
    'الذاريات',
    'الطور',
    'النجم',
    'القمر',
    'الرحمن',
    'الواقعة',
    'الحديد',
    'المجادلة',
    'الحشر',
    'الممتحنة',
    'الصف',
    'الجمعة',
    'المنافقون',
    'التغابن',
    'الطلاق',
    'التحريم',
    'الملك',
    'القلم',
    'الحاقة',
    'المعارج',
    'نوح',
    'الجن',
    'المزمل',
    'المدثر',
    'القيامة',
    'الإنسان',
    'المرسلات',
    'النبأ',
    'النازعات',
    'عبس',
    'التكوير',
    'الانفطار',
    'المطففين',
    'الانشقاق',
    'البروج',
    'الطارق',
    'الأعلى',
    'الغاشية',
    'الفجر',
    'البلد',
    'الشمس',
    'الليل',
    'الضحى',
    'الشرح',
    'التين',
    'العلق',
    'القدر',
    'البينة',
    'الزلزلة',
    'العاديات',
    'القارعة',
    'التكاثر',
    'العصر',
    'الهمزة',
    'الفيل',
    'قريش',
    'الماعون',
    'الكوثر',
    'الكافرون',
    'النصر',
    'المسد',
    'الإخلاص',
    'الفلق',
    'الناس',
  ];

  /// عدد آيات كل سورة (1..114) وفق رواية حفص عن عاصم (مطابق لـ quran-data.xml، المجموع 6236).
  static const List<int> ayahCounts = <int>[
    7, 286, 200, 176, 120, 165, 206, 75, 129, 109,
    123, 111, 43, 52, 99, 128, 111, 110, 98, 135,
    112, 78, 118, 64, 77, 227, 93, 88, 69, 60,
    34, 30, 73, 54, 45, 83, 182, 88, 75, 85,
    54, 53, 89, 59, 37, 35, 38, 29, 18, 45,
    60, 49, 62, 55, 78, 96, 29, 22, 24, 13,
    14, 11, 11, 18, 12, 12, 30, 52, 52, 44,
    28, 28, 20, 56, 40, 31, 50, 40, 46, 42,
    29, 19, 36, 25, 22, 17, 19, 26, 30, 20,
    15, 21, 11, 8, 8, 19, 5, 8, 8, 11,
    11, 8, 3, 9, 5, 4, 7, 3, 6, 3,
    5, 4, 5, 6,
  ];

  static String nameFor(int surahNumber) {
    if (surahNumber >= 1 && surahNumber <= arabic.length) {
      return arabic[surahNumber - 1];
    }
    return '$surahNumber';
  }

  static int ayahCountFor(int surahNumber) {
    if (surahNumber >= 1 && surahNumber <= ayahCounts.length) {
      return ayahCounts[surahNumber - 1];
    }
    return 0;
  }
}
