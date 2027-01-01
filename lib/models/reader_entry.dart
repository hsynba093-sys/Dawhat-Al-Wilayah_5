import '../core/text/arabic_normalizer.dart';

/// عنصر واحد داخل أقسام القارئ الموحد (القرآن، الأدعية، الزيارات، الأذكار، إلخ).
class ReaderEntry {
  ReaderEntry({
    required this.id,
    required this.title,
    required this.text,
    required this.source,
    String reviewStatus = '',
  })  : reviewStatus = normalizeReviewStatus(reviewStatus),
        normalizedTitle = ArabicNormalizer.normalize(title),
        normalizedText = ArabicNormalizer.normalize(text),
        normalizedSource = ArabicNormalizer.normalize(source);

  final String id;
  final String title;
  final String text;
  final String source;
  final String reviewStatus;

  // نصوص مطبّعة مسبقاً لتسريع البحث حتى مع مئات العناصر الطويلة.
  final String normalizedTitle;
  final String normalizedText;
  final String normalizedSource;

  static const Set<String> validReviewStatuses = <String>{
    'draft',
    'pending',
    'verified',
  };

  static String normalizeReviewStatus(String? raw) {
    final value = raw?.trim().toLowerCase() ?? '';
    return validReviewStatuses.contains(value) ? value : '';
  }

  factory ReaderEntry.fromJson(Map<String, dynamic> json) {
    return ReaderEntry(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      text: (json['text'] as String?) ?? '',
      source: (json['source'] as String?) ?? '',
      reviewStatus: (json['review_status'] as String?) ?? '',
    );
  }

  bool matchesNormalizedQuery(String normalizedQuery) {
    if (normalizedQuery.isEmpty) {
      return true;
    }
    return normalizedTitle.contains(normalizedQuery) ||
        normalizedText.contains(normalizedQuery) ||
        normalizedSource.contains(normalizedQuery);
  }

  String toCopyText() {
    final parts = <String>[
      if (title.trim().isNotEmpty) title.trim(),
      text.trim(),
      if (source.trim().isNotEmpty) '(${source.trim()})',
    ];
    return parts.join('\n\n');
  }
}
