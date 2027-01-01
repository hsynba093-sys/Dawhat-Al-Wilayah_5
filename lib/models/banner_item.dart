import 'reader_entry.dart';

/// عنصر واحد في بنر البطاقة يُقرأ من ملف JSON محلي.
class BannerItem {
  const BannerItem({
    required this.id,
    required this.text,
    required this.author,
    required this.source,
    this.reviewStatus = '',
  });

  final String id;
  final String text;
  final String author;
  final String source;
  final String reviewStatus;

  factory BannerItem.fromJson(Map<String, dynamic> json) {
    return BannerItem(
      id: (json['id'] as String?) ?? '',
      text: (json['text'] as String?) ?? '',
      author: (json['author'] as String?) ?? '',
      source: (json['source'] as String?) ?? '',
      reviewStatus: ReaderEntry.normalizeReviewStatus(
        json['review_status'] as String?,
      ),
    );
  }

  String toCopyText() {
    final parts = <String>[text];
    if (author.isNotEmpty) {
      parts.add('— $author');
    }
    if (source.isNotEmpty) {
      parts.add('($source)');
    }
    return parts.join('\n');
  }

  static const BannerItem fallback = BannerItem(
    id: 'sample_1',
    text: 'نص تجريبي',
    author: 'قائل تجريبي 1',
    source: 'مصدر تجريبي 1',
  );
}
