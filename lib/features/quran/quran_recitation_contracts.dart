import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/text/arabic_normalizer.dart';

/// حالات تشغيل التلاوة الصوتية عبر الإنترنت.
enum RecitationPlaybackStatus {
  idle,
  loading,
  playing,
  paused,
  error,
}

/// تصفية قائمة القرّاء حسب توفّر تتبّع الآيات.
enum ReciterTimingFilter {
  all(id: 'all', label: 'الكل'),
  withTimings(id: 'with_timings', label: 'مع تتبع'),
  withoutTimings(id: 'without_timings', label: 'بدون تتبع');

  const ReciterTimingFilter({
    required this.id,
    required this.label,
  });

  final String id;
  final String label;

  static const ReciterTimingFilter defaultFilter = ReciterTimingFilter.all;

  /// تحويل آمن بقائمة سماح صارمة؛ يعيد [all] عند أي قيمة غير معروفة.
  static ReciterTimingFilter fromId(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final filter in ReciterTimingFilter.values) {
      if (filter.id == normalized) {
        return filter;
      }
    }
    return defaultFilter;
  }

  bool matchesHasTimings(bool hasTimings) => switch (this) {
        ReciterTimingFilter.all => true,
        ReciterTimingFilter.withTimings => hasTimings,
        ReciterTimingFilter.withoutTimings => !hasTimings,
      };

  bool matches(RecitationReciter reciter) =>
      matchesHasTimings(reciter.hasTimings);
}

/// القرّاء المدعومون في مشغّل التلاوة (المصدر الوحيد للقائمة).
/// لإضافة قارئ جديد لاحقاً: أضف عنصراً واحداً هنا فقط مع تحديد [hasTimings].
enum RecitationReciter {
  abdulbasit(
    id: 'abdulbasit',
    shortName: 'عبد الباسط عبد الصمد (مرتل)',
    sourceName: QuranFoundationRecitationSource.sourceName,
    hasTimings: true,
  ),
  abdulbasitMujawwad(
    id: 'abdulbasit_mujawwad',
    shortName: 'عبد الباسط عبد الصمد (مجوّد)',
    sourceName: QuranFoundationRecitationSource.sourceName,
    hasTimings: true,
  ),
  minshawi(
    id: 'minshawi',
    shortName: 'محمد صديق المنشاوي (مرتل)',
    sourceName: QuranFoundationRecitationSource.sourceName,
    hasTimings: true,
  ),
  mustafaIsmail(
    id: 'mustafa_ismail',
    shortName: 'مصطفى إسماعيل',
    sourceName: QuranFoundationRecitationSource.mp3QuranSourceName,
    hasTimings: true,
  ),
  parhizgar(
    id: 'parhizgar',
    shortName: 'شهريار برهيزكار',
    sourceName: QuranFoundationRecitationSource.everyAyahSourceName,
    hasTimings: true,
    everyAyahFolder: 'Parhizgar_48kbps',
    // تم التحقق من ملفات Parhizgar_48kbps على everyayah.com:
    // ملفات SSS000.mp3 غير موجودة (404)، وبداية السور SSS001.mp3 أطول لتضمّن البسملة فلا تُضاف 001001.mp3.
    hasSeparateBasmalaFile: false,
  ),
  karimMansoori(
    id: 'karim_mansoori',
    shortName: 'كريم منصوري',
    sourceName: QuranFoundationRecitationSource.everyAyahSourceName,
    hasTimings: true,
    everyAyahFolder: 'Karim_Mansoori_40kbps',
    // تم التحقق من ملفات Karim_Mansoori_40kbps على everyayah.com:
    // ملفات SSS000.mp3 متوفرة (200) لجميع السور 2..114 عدا التوبة (9) والفاتحة (1).
    hasSeparateBasmalaFile: true,
  ),
  amerAlkazemi(
    id: 'amer_alkazemi',
    shortName: 'عامر الكاظمي',
    sourceName: QuranFoundationRecitationSource.archiveOrgSourceName,
    hasTimings: false,
    archiveItemId: '20231228_20231228_1305',
  ),
  sadatFatemi(
    id: 'sadat_fatemi',
    shortName: 'مرتضى سادات فاطمي',
    sourceName: QuranFoundationRecitationSource.archiveOrgSourceName,
    hasTimings: false,
    archiveItemId: 'faERYITUOTIYRYTTUIUYEREtimi002',
  ),
  abbasEmamJomeh(
    id: 'abbas_emam_jomeh',
    shortName: 'عباس إمام جمعة',
    sourceName: QuranFoundationRecitationSource.archiveOrgSourceName,
    hasTimings: false,
    archiveItemId: 'Abbas-Jum3a',
  ),
  maythamAltammar(
    id: 'maytham_altammar',
    shortName: 'ميثم التمار',
    sourceName: QuranFoundationRecitationSource.archiveOrgSourceName,
    hasTimings: false,
    archiveItemId: 'Quran_maythamAlTammar',
  ),
  moatazAghaei(
    id: 'moataz_aghaei',
    shortName: 'معتز آقايي',
    sourceName: QuranFoundationRecitationSource.archiveOrgSourceName,
    hasTimings: false,
    archiveItemId: '3425687980967656789855623554657688',
  );

  const RecitationReciter({
    required this.id,
    required this.shortName,
    required this.sourceName,
    required this.hasTimings,
    this.everyAyahFolder,
    this.hasSeparateBasmalaFile = false,
    this.archiveItemId,
  });

  final String id;
  final String shortName;
  final String sourceName;
  final bool hasTimings;
  final String? everyAyahFolder;
  final bool hasSeparateBasmalaFile;
  final String? archiveItemId;

  bool get isAyahByAyah => everyAyahFolder != null;
  bool get isDirectSurah => archiveItemId != null;

  static const RecitationReciter defaultReciter = RecitationReciter.abdulbasit;

  /// تحويل آمن بقائمة سماح صارمة؛ يعيد القارئ الافتراضي عند أي قيمة غير معروفة.
  static RecitationReciter fromId(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final reciter in RecitationReciter.values) {
      if (reciter.id == normalized) {
        return reciter;
      }
    }
    return defaultReciter;
  }
}

/// يصفّي قائمة القرّاء حسب خيار التتبع ونص البحث المطبَّع بالعربية.
List<RecitationReciter> filterReciters({
  Iterable<RecitationReciter> reciters = RecitationReciter.values,
  ReciterTimingFilter filter = ReciterTimingFilter.all,
  String query = '',
}) {
  final normalizedQuery = ArabicNormalizer.normalize(query);
  return <RecitationReciter>[
    for (final reciter in reciters)
      if (filter.matches(reciter) &&
          (normalizedQuery.isEmpty ||
              ArabicNormalizer.normalize(reciter.shortName)
                  .contains(normalizedQuery) ||
              ArabicNormalizer.normalize(reciter.sourceName)
                  .contains(normalizedQuery)))
        reciter,
  ];
}

final RegExp _remoteReciterIdPattern = RegExp(r'^[a-z0-9_-]{1,64}$');
final RegExp _controlCharsPattern = RegExp(r'[\x00-\x1F\x7F]');
const int _maxRemoteReciters = 200;
const int _maxReciterNameLength = 100;
const int _maxUrlTemplateLength = 512;

/// يتحقق من معرّف القارئ بقائمة سماح صارمة.
String? sanitizeReciterId(Object? raw) {
  if (raw is! String) {
    return null;
  }
  final normalized = raw.trim().toLowerCase();
  if (!_remoteReciterIdPattern.hasMatch(normalized)) {
    return null;
  }
  return normalized;
}

/// يتحقق من قالب رابط السورة: HTTPS فقط، يحتوي `{sss}`، بدون فراغات أو محارف تحكم.
/// يعيد القالب المنظّف أو `null` إذا كان غير صالح.
String? validateHttpsUrlTemplate(Object? raw) {
  if (raw is! String) {
    return null;
  }
  final trimmed = raw.trim();
  if (trimmed.isEmpty ||
      trimmed.length > _maxUrlTemplateLength ||
      RegExp(r'\s').hasMatch(trimmed) ||
      _controlCharsPattern.hasMatch(trimmed) ||
      !trimmed.contains('{sss}')) {
    return null;
  }
  final sampleFirst = validateHttpsAudioUrl(trimmed.replaceAll('{sss}', '001'));
  final sampleLast = validateHttpsAudioUrl(trimmed.replaceAll('{sss}', '114'));
  if (sampleFirst == null || sampleLast == null) {
    return null;
  }
  return trimmed;
}

/// يبني رابط HTTPS مباشر لسورة محددة من قالب يحتوي `{sss}`.
String? buildUrlTemplateSurahUrl(String template, int surahNumber) {
  if (surahNumber < 1 || surahNumber > 114) {
    return null;
  }
  final validTemplate = validateHttpsUrlTemplate(template);
  if (validTemplate == null) {
    return null;
  }
  final sss = surahNumber.toString().padLeft(3, '0');
  return validateHttpsAudioUrl(validTemplate.replaceAll('{sss}', sss));
}

/// عنصر موحّد في قائمة القرّاء (يدعم القرّاء المدمجين والقادمين من الخادم).
class ReciterCatalogEntry {
  const ReciterCatalogEntry({
    required this.id,
    required this.shortName,
    required this.sourceName,
    required this.hasTimings,
    this.urlTemplate,
    this.builtIn,
  });

  factory ReciterCatalogEntry.fromBuiltIn(RecitationReciter reciter) {
    return ReciterCatalogEntry(
      id: reciter.id,
      shortName: reciter.shortName,
      sourceName: reciter.sourceName,
      hasTimings: reciter.hasTimings,
      builtIn: reciter,
    );
  }

  final String id;
  final String shortName;
  final String sourceName;
  final bool hasTimings;
  final String? urlTemplate;
  final RecitationReciter? builtIn;

  bool get isRemote => builtIn == null;
  bool get hasUrlTemplate => urlTemplate != null;
  bool get isAyahByAyah => builtIn?.isAyahByAyah ?? false;
  bool get isDirectSurah => (builtIn?.isDirectSurah ?? false) || hasUrlTemplate;

  String? buildDirectSurahUrl(int surahNumber) {
    final local = builtIn;
    if (local != null && local.isDirectSurah) {
      return buildArchiveOrgSurahUrl(local, surahNumber);
    }
    final template = urlTemplate;
    if (template != null) {
      return buildUrlTemplateSurahUrl(template, surahNumber);
    }
    return null;
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': shortName,
        'source': sourceName,
        'hasTimings': hasTimings,
        'urlTemplate': urlTemplate,
      };
}

/// يحلّل رد `swift-api` لطلب `{"list": true}` بأمان صارم (HTTPS فقط، حدود للحجم، منع التكرار).
List<ReciterCatalogEntry> parseRemoteReciters(Object? raw) {
  if (raw is! Map<Object?, Object?>) {
    return const <ReciterCatalogEntry>[];
  }
  final list = raw['reciters'];
  if (list is! List<Object?>) {
    return const <ReciterCatalogEntry>[];
  }
  final result = <ReciterCatalogEntry>[];
  final seen = <String>{};
  for (final item in list) {
    if (result.length >= _maxRemoteReciters) {
      break;
    }
    if (item is! Map<Object?, Object?>) {
      continue;
    }
    final id = sanitizeReciterId(item['id']);
    if (id == null || seen.contains(id)) {
      continue;
    }
    final rawName = item['name'];
    if (rawName is! String) {
      continue;
    }
    final name = rawName.trim();
    if (name.isEmpty ||
        name.length > _maxReciterNameLength ||
        _controlCharsPattern.hasMatch(name)) {
      continue;
    }
    final source = sanitizeRecitationSource(
      item['source'],
      fallback: QuranFoundationRecitationSource.sourceName,
    );
    final rawHasTimings = item['hasTimings'];
    final hasTimings = rawHasTimings is bool ? rawHasTimings : false;

    final rawTemplate = item['urlTemplate'];
    String? urlTemplate;
    if (rawTemplate != null) {
      if (rawTemplate is! String) {
        continue;
      }
      if (rawTemplate.trim().isNotEmpty) {
        urlTemplate = validateHttpsUrlTemplate(rawTemplate);
        if (urlTemplate == null) {
          // رفض القالب غير الآمن (مثل http:// أو الناقص {sss}) بدلاً من قبوله.
          continue;
        }
      }
    }

    seen.add(id);
    result.add(
      ReciterCatalogEntry(
        id: id,
        shortName: name,
        sourceName: source,
        hasTimings: hasTimings,
        urlTemplate: urlTemplate,
      ),
    );
  }
  return List<ReciterCatalogEntry>.unmodifiable(result);
}

/// يدمج قائمة القرّاء المدمجين مع القرّاء القادمين من الخادم دون تكرار.
/// عند تعارض المعرّف، يبقى القارئ المدمج للحفاظ على إعداداته المحلية الموثقة.
List<ReciterCatalogEntry> mergeReciterCatalog({
  Iterable<RecitationReciter> builtIn = RecitationReciter.values,
  Iterable<ReciterCatalogEntry> remote = const <ReciterCatalogEntry>[],
}) {
  final merged = <ReciterCatalogEntry>[];
  final seen = <String>{};
  for (final reciter in builtIn) {
    if (seen.add(reciter.id)) {
      merged.add(ReciterCatalogEntry.fromBuiltIn(reciter));
    }
  }
  for (final entry in remote) {
    final normalizedId = sanitizeReciterId(entry.id);
    if (normalizedId == null || !seen.add(normalizedId)) {
      continue;
    }
    if (entry.urlTemplate != null &&
        validateHttpsUrlTemplate(entry.urlTemplate) == null) {
      continue;
    }
    merged.add(
      ReciterCatalogEntry(
        id: normalizedId,
        shortName: entry.shortName,
        sourceName: entry.sourceName,
        hasTimings: entry.hasTimings,
        urlTemplate: entry.urlTemplate,
        builtIn: entry.builtIn,
      ),
    );
  }
  return List<ReciterCatalogEntry>.unmodifiable(merged);
}

/// تصنيف أخطاء التلاوة لعرض رسائل واضحة ومناسبة للمستخدم.
enum RecitationErrorKind {
  none,
  sourceUnavailable,
  networkUnavailable,
  invalidAudioUrl,
  unknown,
}

/// استثناء موحّد لطبقة التلاوة.
class RecitationException implements Exception {
  const RecitationException(this.kind, [this.message = '']);

  final RecitationErrorKind kind;
  final String message;

  @override
  String toString() =>
      message.isEmpty ? 'RecitationException($kind)' : 'RecitationException($kind: $message)';
}

/// بيانات تعريف مصدر التلاوة ونسبته للمستخدم.
class RecitationSourceInfo {
  const RecitationSourceInfo({
    required this.id,
    required this.name,
    required this.isEnabled,
  });

  final String id;
  final String name;
  final bool isEnabled;
}

/// حالة مشغّل التلاوة الحالية لسورة كاملة.
class RecitationPlaybackState {
  const RecitationPlaybackState({
    required this.status,
    required this.position,
    required this.duration,
    required this.errorKind,
  });

  static const RecitationPlaybackState initial = RecitationPlaybackState(
    status: RecitationPlaybackStatus.idle,
    position: Duration.zero,
    duration: Duration.zero,
    errorKind: RecitationErrorKind.none,
  );

  final RecitationPlaybackStatus status;
  final Duration position;
  final Duration duration;
  final RecitationErrorKind errorKind;

  RecitationPlaybackState copyWith({
    RecitationPlaybackStatus? status,
    Duration? position,
    Duration? duration,
    RecitationErrorKind? errorKind,
  }) {
    return RecitationPlaybackState(
      status: status ?? this.status,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      errorKind: errorKind ?? this.errorKind,
    );
  }
}

/// يتحقق من أن رابط الصوت نص HTTPS صالح فقط (بدون http أو بيانات اعتماد أو فراغات).
String? validateHttpsAudioUrl(Object? raw) {
  if (raw is! String) {
    return null;
  }
  final trimmed = raw.trim();
  if (trimmed.isEmpty || RegExp(r'\s').hasMatch(trimmed)) {
    return null;
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      uri.scheme.toLowerCase() != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return uri.toString();
}

/// توقيت آية واحدة بالملي ثانية داخل ملف صوتي لسورة كاملة.
class AyahTimestamp {
  const AyahTimestamp({
    required this.surahNumber,
    required this.ayahNumber,
    required this.timestampFromMs,
    required this.timestampToMs,
  });

  final int surahNumber;
  final int ayahNumber;
  final int timestampFromMs;
  final int timestampToMs;

  String get refKey => '$surahNumber:$ayahNumber';
}

/// يتحقق من اسم المصدر القادم من `swift-api` ويعود للمصدر الافتراضي عند غيابه أو عدم صلاحيته.
String sanitizeRecitationSource(
  Object? raw, {
  required String fallback,
}) {
  if (raw is! String) {
    return fallback;
  }
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed.length > 64) {
    return fallback;
  }
  if (RegExp(r'[\x00-\x1F\x7F]').hasMatch(trimmed)) {
    return fallback;
  }
  final normalized = trimmed.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
  if (normalized == 'quranfoundation') {
    return QuranFoundationRecitationSource.sourceName;
  }
  if (normalized == 'mp3quran') {
    return QuranFoundationRecitationSource.mp3QuranSourceName;
  }
  return trimmed;
}

/// نتيجة طلب رابط التلاوة مع مصفوفة توقيتات الآيات الاختيارية (إن توفرت وصحّت) واسم المصدر.
class RecitationTrack {
  const RecitationTrack({
    required this.audioUrl,
    this.timestamps = const <AyahTimestamp>[],
    this.sourceName,
  });

  final String audioUrl;
  final List<AyahTimestamp> timestamps;
  final String? sourceName;

  bool get hasTimestamps => timestamps.isNotEmpty;
}

/// عنصر واحد في قائمة تشغيل آية بآية (`ayahNumber == 0` يعني بسملة مستقلة بدون تظليل آية).
class RecitationQueueItem {
  const RecitationQueueItem({
    required this.surahNumber,
    required this.ayahNumber,
    required this.audioUrl,
  });

  final int surahNumber;
  final int ayahNumber;
  final String audioUrl;

  bool get isBasmala => ayahNumber == 0;
  String? get refKey => ayahNumber >= 1 ? '$surahNumber:$ayahNumber' : null;
}

/// يبني رابط ملف صوتي من EveryAyah.com بصيغة `https://everyayah.com/data/<folder>/SSSAAA.mp3`.
String? buildEveryAyahUrl({
  required String folder,
  required int surahNumber,
  required int ayahNumber,
}) {
  final trimmedFolder = folder.trim();
  if (trimmedFolder.isEmpty ||
      !RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(trimmedFolder) ||
      surahNumber < 1 ||
      surahNumber > 114 ||
      ayahNumber < 0 ||
      ayahNumber > 999) {
    return null;
  }
  final sss = surahNumber.toString().padLeft(3, '0');
  final aaa = ayahNumber.toString().padLeft(3, '0');
  return validateHttpsAudioUrl(
    'https://everyayah.com/data/$trimmedFolder/$sss$aaa.mp3',
  );
}

/// يبني قائمة تشغيل آيات سورة كاملة من EveryAyah.com دون تكرار البسملة أو حذفها.
/// - الفاتحة (1): الآية الأولى `001001.mp3` هي البسملة نفسها.
/// - التوبة (9): لا توجد بسملة.
/// - بقية السور: يُضاف `SSS000.mp3` فقط إذا كان للقارئ ملف بسملة مستقل.
List<RecitationQueueItem> buildEveryAyahQueue({
  required RecitationReciter reciter,
  required int surahNumber,
  required int ayahCount,
}) {
  final folder = reciter.everyAyahFolder;
  if (folder == null || surahNumber < 1 || surahNumber > 114 || ayahCount < 1) {
    return const <RecitationQueueItem>[];
  }
  final items = <RecitationQueueItem>[];
  final shouldPrependBasmala = reciter.hasSeparateBasmalaFile &&
      surahNumber != 1 &&
      surahNumber != 9;
  if (shouldPrependBasmala) {
    final basmalaUrl = buildEveryAyahUrl(
      folder: folder,
      surahNumber: surahNumber,
      ayahNumber: 0,
    );
    if (basmalaUrl != null) {
      items.add(
        RecitationQueueItem(
          surahNumber: surahNumber,
          ayahNumber: 0,
          audioUrl: basmalaUrl,
        ),
      );
    }
  }
  for (var ayah = 1; ayah <= ayahCount; ayah++) {
    final url = buildEveryAyahUrl(
      folder: folder,
      surahNumber: surahNumber,
      ayahNumber: ayah,
    );
    if (url != null) {
      items.add(
        RecitationQueueItem(
          surahNumber: surahNumber,
          ayahNumber: ayah,
          audioUrl: url,
        ),
      );
    }
  }
  return List<RecitationQueueItem>.unmodifiable(items);
}

const List<String> _moatazAghaeiStdTokens = <String>[
  'الحمد', 'البقرة', 'ال عمران', 'النساء', 'المائدة', 'الأنعام', 'الاعراف', 'الأنفال', 'التوبة', 'يونس',
  'هود', 'يوسف', 'الرعد', '', 'الحجر', 'النحل', 'الإسراء', '', 'مريم', 'طه',
  'الأنبياء', 'الحج', 'المؤمنون', 'النور', 'الفرقان', 'الشعراء', 'النمل', 'القصص', '', '',
  'لقمان', 'السجدة', '', 'سبإ', 'فاطر', '', 'الصافات', 'ص', 'الزمر', 'غافر',
  'فصلت', 'الشورى', 'الزخرف', '', 'الجاثية', 'الأحقاف', '', 'الفتح', 'الحجرات', 'ق',
  'الذاريات', 'الطور', 'النجم', 'القمر', '', 'الواقعة', 'الحديد', 'المجادلة', 'الحشر', 'الممتحنة',
  'الصف', '', 'المنافقون', 'التغابن', 'الطلاق', 'التحريم', 'الملك', '', 'الحاقة', 'المعارج',
  '', 'الجن', 'المزمل', 'المدثر', 'القيامة', 'الإنسان', 'المرسلات', 'النبإ', 'النازعات', 'عبس',
  'التكوير', 'الانفطار', 'المطففين', 'الانشقاق', 'البروج', 'الطارق', 'الأعلى', 'الغاشية', 'الفجر', 'البلد',
  'الشمس', 'الليل', 'الضحى', 'الأنشراح', 'التين', '', 'القدر', 'البينة', 'الزلزلة', 'العاديات',
  'القارعة', 'التكاثر', 'العصر', 'الهمزة', 'الفيل', 'قريش', 'الماعون', 'الكوثر', 'الكافرون', 'النصر',
  'المسد', 'الإخلاص', 'الفلق', 'الناس',
];

const Map<int, String> _moatazAghaeiOverrides = <int, String>{
  14: ' سورة إبراهيم مع الآيات للقارئ معتز آقائي.mp3',
  18: ' سورة الكهف مع الآيات للقارئ معتز آقائي.mp3',
  29: ' سورة العنكبوت مع الآيات للقارئ معتز آقائي.mp3',
  30: ' سورة الروم مع الآيات للقارئ معتز آقائي.mp3',
  33: ' سورة الاحزاب مع الآيات للقارئ معتز آقائي.mp3',
  36: ' سورة يس كاملة القارئ معتز آقائي.mp3',
  44: ' سورة الدخان مع الآيات للقارئ معتز آقائي.mp3',
  47: ' سورة محمد ( صلى الله عليه وآله وسلم ) مع الآيات للقارئ معتز آقائي.mp3',
  55: ' سورة الرحمن مع الآيات للقارئ معتز آقائي.mp3',
  62: ' سورة الجمعة مع الآيات للقارئ معتز آقائي.mp3',
  68: ' سورة القلم مع الآيات  للقارئ معتز آقائي.mp3',
  71: ' سورة نوح مع صور الآيات للقارئ معتز آقائي.mp3',
  96: ' سورة العلق مع الايات وسجدة الشكر للقارئ معتز آقائي.mp3',
};

/// يبني رابط HTTPS مباشر لملف السورة على Archive.org بناءً على الروابط الـ114 المفحوصة فعلياً.
String? buildArchiveOrgSurahUrl(
  RecitationReciter reciter,
  int surahNumber,
) {
  final itemId = reciter.archiveItemId;
  if (itemId == null || surahNumber < 1 || surahNumber > 114) {
    return null;
  }
  final sss = surahNumber.toString().padLeft(3, '0');
  final String fileName;
  switch (reciter) {
    case RecitationReciter.amerAlkazemi:
      fileName = '$sss.mp3';
    case RecitationReciter.sadatFatemi:
      fileName = 'fatimi$sss.mp3';
    case RecitationReciter.abbasEmamJomeh:
      fileName = surahNumber == 41
          ? '0041.mp3'
          : (surahNumber == 42 ? '0042.mp3' : '$sss.mp3');
    case RecitationReciter.maythamAltammar:
      fileName = 'Quran$surahNumber.mp3';
    case RecitationReciter.moatazAghaei:
      final override = _moatazAghaeiOverrides[surahNumber];
      if (override != null) {
        fileName = override;
      } else {
        final token = _moatazAghaeiStdTokens[surahNumber - 1];
        if (token.isEmpty) {
          return null;
        }
        fileName = ' سورة $token مع الايات للقارئ معتز آقائي.mp3';
      }
    default:
      return null;
  }
  final uri = Uri.https('archive.org', '/download/$itemId/$fileName');
  return validateHttpsAudioUrl(uri.toString());
}

final RegExp _verseKeyPattern = RegExp(r'^(\d{1,3}):(\d{1,3})$');

/// يحلل مصفوفة `timestamps` القادمة من `swift-api` بأمان:
/// - يقبل فقط العناصر الصالحة للسورة المطلوبة وبـ `ayah >= 1` (لتجاهل البسملة `S:0`).
/// - يتحقق من أن القيم الرقمية محدودة وغير سالبة وأن `timestamp_to > timestamp_from`.
/// - يرتّب العناصر تصاعدياً ويعالج أي تداخل بسيط لضمان دقة البحث الثنائي O(log n).
List<AyahTimestamp> parseAyahTimestamps(
  Object? raw, {
  required int expectedSurahNumber,
  int maxItems = 300,
}) {
  if (raw is! List<Object?> || raw.isEmpty || expectedSurahNumber < 1 || expectedSurahNumber > 114) {
    return const <AyahTimestamp>[];
  }

  final limit = raw.length < maxItems ? raw.length : maxItems;
  final collected = <AyahTimestamp>[];

  for (var i = 0; i < limit; i++) {
    final entry = raw[i];
    if (entry is! Map<Object?, Object?>) {
      continue;
    }
    final rawKey = entry['verse_key'];
    final rawFrom = entry['timestamp_from'];
    final rawTo = entry['timestamp_to'];
    if (rawKey is! String || rawFrom is! num || rawTo is! num) {
      continue;
    }
    if (!rawFrom.isFinite || !rawTo.isFinite) {
      continue;
    }
    final match = _verseKeyPattern.firstMatch(rawKey.trim());
    if (match == null) {
      continue;
    }
    final surah = int.tryParse(match.group(1)!);
    final ayah = int.tryParse(match.group(2)!);
    if (surah != expectedSurahNumber || ayah == null || ayah < 1) {
      continue;
    }
    final fromMs = rawFrom.round();
    final toMs = rawTo.round();
    if (fromMs < 0 || toMs <= fromMs) {
      continue;
    }
    collected.add(
      AyahTimestamp(
        surahNumber: expectedSurahNumber,
        ayahNumber: ayah,
        timestampFromMs: fromMs,
        timestampToMs: toMs,
      ),
    );
  }

  if (collected.isEmpty) {
    return const <AyahTimestamp>[];
  }

  collected.sort((a, b) {
    final cmp = a.timestampFromMs.compareTo(b.timestampFromMs);
    if (cmp != 0) {
      return cmp;
    }
    final endCmp = a.timestampToMs.compareTo(b.timestampToMs);
    if (endCmp != 0) {
      return endCmp;
    }
    return a.ayahNumber.compareTo(b.ayahNumber);
  });

  // إزالة أي تداخل لضمان فترات تصاعدية صارمة متوافقة مع البحث الثنائي [from, to).
  final normalized = <AyahTimestamp>[];
  for (final item in collected) {
    if (normalized.isEmpty) {
      normalized.add(item);
      continue;
    }
    final prev = normalized.last;
    if (item.timestampFromMs < prev.timestampToMs) {
      if (item.timestampFromMs <= prev.timestampFromMs) {
        continue;
      }
      normalized[normalized.length - 1] = AyahTimestamp(
        surahNumber: prev.surahNumber,
        ayahNumber: prev.ayahNumber,
        timestampFromMs: prev.timestampFromMs,
        timestampToMs: item.timestampFromMs,
      );
    }
    normalized.add(item);
  }

  return List<AyahTimestamp>.unmodifiable(normalized);
}

/// بحث ثنائي O(log n) لإيجاد توقيت الآية الموافق للموضع الحالي بالملي ثانية.
/// يعيد `null` أثناء البسملة/السكون أو خارج النطاق.
AyahTimestamp? findTimestampAtPositionMs(
  List<AyahTimestamp> sortedTimestamps,
  int positionMs,
) {
  if (sortedTimestamps.isEmpty || positionMs < 0) {
    return null;
  }
  var low = 0;
  var high = sortedTimestamps.length - 1;
  while (low <= high) {
    final mid = low + ((high - low) >> 1);
    final item = sortedTimestamps[mid];
    if (positionMs < item.timestampFromMs) {
      high = mid - 1;
    } else if (positionMs >= item.timestampToMs) {
      low = mid + 1;
    } else {
      return item;
    }
  }
  return null;
}

/// يعيد توقيت بداية آية محددة داخل مصفوفة التوقيتات أو `null` إذا لم تتوفر.
AyahTimestamp? findTimestampForAyah(
  List<AyahTimestamp> timestamps,
  int ayahNumber,
) {
  if (timestamps.isEmpty || ayahNumber < 1) {
    return null;
  }
  for (final item in timestamps) {
    if (item.ayahNumber == ayahNumber) {
      return item;
    }
  }
  return null;
}

/// واجهة مصدر التلاوة الذي يجلب رابط الصوت (HTTPS) لسورة كاملة.
abstract class QuranRecitationSource {
  RecitationSourceInfo get info;

  Future<String> resolveAudioUrl(int surahNumber);

  Future<List<ReciterCatalogEntry>> fetchRecitersList();

  Future<RecitationTrack> resolveTrackForReciterId(
    int surahNumber, {
    required String reciterId,
    String fallbackSourceName = QuranFoundationRecitationSource.sourceName,
  });
}

/// واجهة اختيارية لمصادر التلاوة التي تعيد رابط الصوت والتوقيتات في طلب واحد.
abstract class QuranRecitationTrackSource implements QuranRecitationSource {
  Future<RecitationTrack> resolveTrack(int surahNumber);
}

/// واجهة اختيارية لمصادر التلاوة التي تدعم اختيار القارئ مع التوقيتات في طلب واحد.
abstract class QuranRecitationReciterSource
    implements QuranRecitationTrackSource {
  Future<RecitationTrack> resolveTrackForReciter(
    int surahNumber, {
    required RecitationReciter reciter,
  });
}

/// واجهة اختيارية لجلب قائمة القرّاء الديناميكية وحلّ مسارات القرّاء بالمعرّف النصي.
abstract class QuranRecitationCatalogSource implements QuranRecitationSource {
  @override
  Future<List<ReciterCatalogEntry>> fetchRecitersList();

  @override
  Future<RecitationTrack> resolveTrackForReciterId(
    int surahNumber, {
    required String reciterId,
    String fallbackSourceName = QuranFoundationRecitationSource.sourceName,
  });
}

/// مصدر التلاوة الافتراضي عبر واجهة Quran Foundation (عبد الباسط / المنشاوي - مرتل).
class QuranFoundationRecitationSource
    implements QuranRecitationReciterSource, QuranRecitationCatalogSource {
  const QuranFoundationRecitationSource({
    this.endpoint = defaultEndpoint,
    this.apiKey = defaultApiKey,
    this.reciter = RecitationReciter.abdulbasit,
    this.connectionTimeout = const Duration(seconds: 12),
    this.requestTimeout = const Duration(seconds: 15),
    this.httpClientFactory,
  });

  static const String defaultEndpoint =
      'https://eywdfcxvjutsxrdihrqo.supabase.co/functions/v1/swift-api';
  static const String defaultApiKey =
      'sb_publishable_TfjAsT-moK9K0Eo-hdG0uQ_8tTrUmKq';
  static const String sourceName = 'Quran Foundation';
  static const String mp3QuranSourceName = 'MP3Quran';
  static const String everyAyahSourceName = 'EveryAyah.com';
  static const String archiveOrgSourceName = 'Archive.org';
  static const String archiveOrgTermsNote =
      'شروط استخدام Archive.org: عامر الكاظمي (Public Domain Mark 1.0)، '
      'ميثم التمار (CC0 1.0)، ومرتضى سادات فاطمي وعباس إمام جمعة ومعتز آقايي '
      '(بلا رخصة صريحة؛ وفق شروط استخدام archive.org).';
  static const String reciterShortName = 'عبد الباسط عبد الصمد (مرتل)';
  static const String attributionText =
      'عبد الباسط عبد الصمد (مرتل) - المصدر: Quran Foundation';
  static const int maxResponseBytes = 128 * 1024;

  static String attributionFor(
    RecitationReciter reciter, {
    String? sourceName,
  }) {
    final resolvedSource = sanitizeRecitationSource(
      sourceName,
      fallback: reciter.sourceName,
    );
    return '${reciter.shortName} - المصدر: $resolvedSource';
  }

  static String attributionForEntry(
    ReciterCatalogEntry entry, {
    String? sourceName,
  }) {
    final resolvedSource = sanitizeRecitationSource(
      sourceName,
      fallback: entry.sourceName,
    );
    return '${entry.shortName} - المصدر: $resolvedSource';
  }

  /// قائمة جميع القرّاء المفعّلين مجمّعةً حسب المصدر، مشتقة من [RecitationReciter.values].
  static String get allRecitersAttribution {
    final bySource = <String, List<String>>{};
    for (final reciter in RecitationReciter.values) {
      bySource.putIfAbsent(reciter.sourceName, () => <String>[]);
    }
    for (final reciter in RecitationReciter.values.reversed) {
      bySource[reciter.sourceName]!.add(reciter.shortName);
    }
    final lines = <String>[
      for (final entry in bySource.entries)
        '${entry.value.join('، ')} - المصدر: ${entry.key}',
      archiveOrgTermsNote,
    ];
    return 'التلاوة: ${lines.join('\n')}';
  }

  final String endpoint;
  final String apiKey;
  final RecitationReciter reciter;
  final Duration connectionTimeout;
  final Duration requestTimeout;
  final HttpClient Function()? httpClientFactory;

  @override
  RecitationSourceInfo get info => RecitationSourceInfo(
        id: 'quran_foundation_${reciter.id}_murattal',
        name: attributionFor(reciter),
        isEnabled: true,
      );

  @override
  Future<String> resolveAudioUrl(int surahNumber) async {
    final track = await resolveTrack(surahNumber);
    return track.audioUrl;
  }

  @override
  Future<RecitationTrack> resolveTrack(int surahNumber) {
    return resolveTrackForReciter(surahNumber, reciter: reciter);
  }

  @override
  Future<List<ReciterCatalogEntry>> fetchRecitersList() async {
    final validEndpoint = validateHttpsAudioUrl(endpoint);
    if (validEndpoint == null) {
      throw const RecitationException(
        RecitationErrorKind.invalidAudioUrl,
        'Invalid recitation endpoint URL',
      );
    }

    final client = (httpClientFactory ?? HttpClient.new)();
    client.connectionTimeout = connectionTimeout;

    try {
      final request =
          await client.postUrl(Uri.parse(validEndpoint)).timeout(requestTimeout);
      request.headers.set('apikey', apiKey);
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      final bodyBytes = utf8.encode(
        jsonEncode(const <String, Object>{'list': true}),
      );
      request.contentLength = bodyBytes.length;
      request.add(bodyBytes);

      final response = await request.close().timeout(requestTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>().timeout(requestTimeout);
        throw RecitationException(
          RecitationErrorKind.sourceUnavailable,
          'HTTP ${response.statusCode}',
        );
      }

      final bytes = await _readBoundedBytes(response, maxResponseBytes)
          .timeout(requestTimeout);
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<Object?, Object?> ||
          decoded['reciters'] is! List<Object?>) {
        throw const RecitationException(
          RecitationErrorKind.sourceUnavailable,
          'Unexpected reciters list payload',
        );
      }
      return parseRemoteReciters(decoded);
    } on RecitationException {
      rethrow;
    } on SocketException catch (e) {
      throw RecitationException(
        RecitationErrorKind.networkUnavailable,
        e.message,
      );
    } on HandshakeException catch (e) {
      throw RecitationException(
        RecitationErrorKind.networkUnavailable,
        e.message,
      );
    } on HttpException catch (e) {
      throw RecitationException(
        RecitationErrorKind.networkUnavailable,
        e.message,
      );
    } on TimeoutException catch (e) {
      throw RecitationException(
        RecitationErrorKind.networkUnavailable,
        e.message ?? 'Request timed out',
      );
    } on FormatException catch (e) {
      throw RecitationException(
        RecitationErrorKind.sourceUnavailable,
        e.message,
      );
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<RecitationTrack> resolveTrackForReciter(
    int surahNumber, {
    required RecitationReciter reciter,
  }) {
    return resolveTrackForReciterId(
      surahNumber,
      reciterId: reciter.id,
      fallbackSourceName: reciter.sourceName,
    );
  }

  @override
  Future<RecitationTrack> resolveTrackForReciterId(
    int surahNumber, {
    required String reciterId,
    String fallbackSourceName = sourceName,
  }) async {
    if (surahNumber < 1 || surahNumber > 114) {
      throw const RecitationException(
        RecitationErrorKind.sourceUnavailable,
        'Surah number out of range',
      );
    }
    final validReciterId = sanitizeReciterId(reciterId);
    if (validReciterId == null) {
      throw const RecitationException(
        RecitationErrorKind.sourceUnavailable,
        'Invalid reciter identifier',
      );
    }

    final validEndpoint = validateHttpsAudioUrl(endpoint);
    if (validEndpoint == null) {
      throw const RecitationException(
        RecitationErrorKind.invalidAudioUrl,
        'Invalid recitation endpoint URL',
      );
    }

    final client = (httpClientFactory ?? HttpClient.new)();
    client.connectionTimeout = connectionTimeout;

    try {
      final request =
          await client.postUrl(Uri.parse(validEndpoint)).timeout(requestTimeout);
      request.headers.set('apikey', apiKey);
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      final bodyBytes = utf8.encode(jsonEncode(<String, Object>{
        'chapter': surahNumber,
        'reciter': validReciterId,
      }));
      request.contentLength = bodyBytes.length;
      request.add(bodyBytes);

      final response = await request.close().timeout(requestTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>().timeout(requestTimeout);
        throw RecitationException(
          RecitationErrorKind.sourceUnavailable,
          'HTTP ${response.statusCode}',
        );
      }

      final bytes = await _readBoundedBytes(response, maxResponseBytes)
          .timeout(requestTimeout);
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<Object?, Object?>) {
        throw const RecitationException(
          RecitationErrorKind.sourceUnavailable,
          'Unexpected response payload',
        );
      }

      final rawUrl = decoded['audio_url'];
      if (rawUrl == null || (rawUrl is String && rawUrl.trim().isEmpty)) {
        throw const RecitationException(
          RecitationErrorKind.sourceUnavailable,
          'Missing audio_url',
        );
      }

      final validated = validateHttpsAudioUrl(rawUrl);
      if (validated == null) {
        throw const RecitationException(
          RecitationErrorKind.invalidAudioUrl,
          'Non-HTTPS or invalid audio_url',
        );
      }
      final resolvedSource = sanitizeRecitationSource(
        decoded['source'],
        fallback: fallbackSourceName,
      );
      final timestamps = parseAyahTimestamps(
        decoded['timestamps'],
        expectedSurahNumber: surahNumber,
      );
      return RecitationTrack(
        audioUrl: validated,
        timestamps: timestamps,
        sourceName: resolvedSource,
      );
    } on RecitationException {
      rethrow;
    } on SocketException catch (e) {
      throw RecitationException(
        RecitationErrorKind.networkUnavailable,
        e.message,
      );
    } on HandshakeException catch (e) {
      throw RecitationException(
        RecitationErrorKind.networkUnavailable,
        e.message,
      );
    } on HttpException catch (e) {
      throw RecitationException(
        RecitationErrorKind.networkUnavailable,
        e.message,
      );
    } on TimeoutException catch (e) {
      throw RecitationException(
        RecitationErrorKind.networkUnavailable,
        e.message ?? 'Request timed out',
      );
    } on FormatException catch (e) {
      throw RecitationException(
        RecitationErrorKind.sourceUnavailable,
        e.message,
      );
    } finally {
      client.close(force: true);
    }
  }

  static Future<List<int>> _readBoundedBytes(
    Stream<List<int>> stream,
    int maxBytes,
  ) async {
    final buffer = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      if (buffer.length + chunk.length > maxBytes) {
        throw const RecitationException(
          RecitationErrorKind.sourceUnavailable,
          'Response too large',
        );
      }
      buffer.add(chunk);
    }
    return buffer.takeBytes();
  }
}

/// مصدر معطّل (مفيد للاختبارات أو عند تعطيل الخدمة).
class DisabledRecitationSource implements QuranRecitationSource {
  const DisabledRecitationSource();

  @override
  RecitationSourceInfo get info => const RecitationSourceInfo(
        id: 'none',
        name: '',
        isEnabled: false,
      );

  @override
  Future<String> resolveAudioUrl(int surahNumber) async {
    throw const RecitationException(RecitationErrorKind.sourceUnavailable);
  }

  @override
  Future<List<ReciterCatalogEntry>> fetchRecitersList() async =>
      const <ReciterCatalogEntry>[];

  @override
  Future<RecitationTrack> resolveTrackForReciterId(
    int surahNumber, {
    required String reciterId,
    String fallbackSourceName = QuranFoundationRecitationSource.sourceName,
  }) async {
    throw const RecitationException(RecitationErrorKind.sourceUnavailable);
  }
}

/// واجهة محرّك تشغيل الصوت (قابلة للاستبدال في الاختبارات).
abstract class QuranAudioEngine {
  Future<void> playUrl(String httpsUrl);
  Future<void> resume();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setVolume(double volume);
  Stream<Duration> get onPositionChanged;
  Stream<Duration> get onDurationChanged;
  Stream<void> get onComplete;
  Future<void> dispose();
}

/// واجهة اختيارية لمحركات الصوت التي تدعم تجهيز الملف التالي مسبقاً لتقليل الفجوة بين الآيات.
abstract class PreloadableQuranAudioEngine implements QuranAudioEngine {
  Future<void> preloadUrl(String httpsUrl);
}

/// محرّك صامت افتراضي للاستخدام في الاختبارات عند عدم تمرير محرّك فعلي.
class NoOpAudioEngine implements QuranAudioEngine {
  const NoOpAudioEngine();

  @override
  Future<void> playUrl(String httpsUrl) async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Stream<Duration> get onPositionChanged => const Stream<Duration>.empty();

  @override
  Stream<Duration> get onDurationChanged => const Stream<Duration>.empty();

  @override
  Stream<void> get onComplete => const Stream<void>.empty();

  @override
  Future<void> dispose() async {}
}
