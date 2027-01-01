import 'package:flutter/material.dart';

import '../../core/text/arabic_normalizer.dart';
import '../../core/theme/app_theme.dart';

/// يعرض نص الآية حرفياً كما ورد في ملف القرآن مع تمييز كلمات البحث المطابقة
/// دون تغيير حرف واحد من النص الأصلي (يدعم التشكيل والهمزات والرسم العثماني).
class HighlightedQuranText extends StatelessWidget {
  const HighlightedQuranText({
    super.key,
    required this.text,
    required this.query,
    this.style,
    this.maxLines,
    this.overflow,
    this.selectable = false,
  });

  final String text;
  final String query;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final ranges = ArabicNormalizer.findHighlightRanges(text, query);
    if (ranges.isEmpty) {
      if (selectable) {
        return SelectableText(text, style: style);
      }
      return Text(
        text,
        style: style,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    final highlightStyle = (style ?? const TextStyle()).copyWith(
      backgroundColor: palette.accentSoft,
      color: palette.primary,
      fontWeight: FontWeight.w700,
    );
    final spans = <TextSpan>[];
    int cursor = 0;
    for (final range in ranges) {
      if (range.start > cursor) {
        spans.add(
          TextSpan(text: text.substring(cursor, range.start)),
        );
      }
      spans.add(
        TextSpan(
          text: text.substring(range.start, range.end),
          style: highlightStyle,
        ),
      );
      cursor = range.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }

    final rootSpan = TextSpan(style: style, children: spans);
    if (selectable) {
      return SelectableText.rich(rootSpan);
    }
    return Text.rich(
      rootSpan,
      maxLines: maxLines,
      overflow: overflow ?? TextOverflow.clip,
    );
  }
}
