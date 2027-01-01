/// أدوات نصية نقية لتطبيع البحث العربي وتقسيم النصوص الطويلة للقراءة السلسة.
abstract final class ArabicNormalizer {
  // التشكيل وعلامات الوقف والتطويل والمحارف الخفية في النصوص المنسوخة.
  static final RegExp _diacriticsAndTatweel = RegExp(
    r'[\u064B-\u065F\u0670\u06D6-\u06ED\u0640\u200B-\u200F\uFEFF]',
  );

  // التشكيل وعلامات الوقف والتطويل والمحارف الخفية في النصوص المنسوخة (دون الألف الخنجرية).
  static final RegExp _diacriticsWithoutSuperscriptAlef = RegExp(
    r'[\u064B-\u065F\u06D6-\u06ED\u0640\u200B-\u200F\uFEFF]',
  );

  // توحيد أشكال الألف (أ إ آ ٱ) إلى (ا).
  static final RegExp _alefVariants = RegExp(r'[\u0622\u0623\u0625\u0671]');

  // مسافات متتالية.
  static final RegExp _multiWhitespace = RegExp(r'\s+');

  static String _unifyBaseLetters(String input) {
    return input
        .replaceAll(_alefVariants, '\u0627') // ا
        .replaceAll('\u0624', '\u0648') // ؤ -> و
        .replaceAll('\u0626', '\u064A') // ئ -> ي
        .replaceAll('\u0649', '\u064A') // ى -> ي
        .replaceAll('\u0629', '\u0647'); // ة -> ه
  }

  /// يطبّع النص العربي للبحث بتجاهل التشكيل والتطويل واختلاف الهمزات والألف.
  static String normalize(String input) {
    if (input.isEmpty) {
      return '';
    }
    final stripped = input.replaceAll(_diacriticsAndTatweel, '');
    final unified = _unifyBaseLetters(stripped);
    return unified.replaceAll(_multiWhitespace, ' ').trim().toLowerCase();
  }

  /// صيغة البحث الهيكلية للرسم العثماني (تحذف الألف الخنجرية، فتطابق كلمات مثل: الرحمن، ذلك، هذا).
  static String normalizeQuranSkeleton(String input) => normalize(input);

  /// صيغة البحث الإملائية للرسم العثماني (تحوّل الألف الخنجرية والحروف الصغيرة إلى الرسم الحديث
  /// مثل: ٱلصَّلَوٰةَ -> الصلاه، ٱلْعَـٰلَمِينَ -> العالمين، إِبْرَٰهِـۧمَ -> ابراهيم).
  static String normalizeQuranImlaei(String input) {
    if (input.isEmpty) {
      return '';
    }
    // تحويل الياء والواو الصغيرتين قبل حذف نطاق 06D6..06ED.
    var result = input
        .replaceAll('\u06E7', '\u064A') // ۧ -> ي (إبراهيم)
        .replaceAll('\u06E6', '\u064A') // ۦ -> ي
        .replaceAll('\u06E5', '\u0648'); // ۥ -> و
    result = result.replaceAll(_diacriticsWithoutSuperscriptAlef, '');
    // معالجة الألف الخنجرية (U+0670) وفق القواعد العثمانية الشائعة.
    result = result
        .replaceAll('\u0649\u0670', '\u0649') // ىٰ -> ى (موسى، عيسى)
        .replaceAll('\u0648\u0670\u0629', '\u0627\u0629') // الصلوٰة -> الصلاه
        .replaceAll('\u0648\u0670\u062A', '\u0648\u0627\u062A') // السمـٰوٰت -> السماوات
        .replaceAll('\u0648\u0670', '\u0648\u0627')
        .replaceAll('\u0670', '\u0627') // العـٰلمين -> العالمين
        .replaceAll('\u0621\u0627', '\u0627'); // ءاتوا -> اتوا
    result = _unifyBaseLetters(result);
    return result.replaceAll(_multiWhitespace, ' ').trim().toLowerCase();
  }

  /// يقسم النص الطويل جداً إلى فقرات صغيرة حتى يعرضه `ListView.builder` بسلاسة بدون تقطيع.
  static List<String> splitIntoChunks(
    String text, {
    int maxChunkLength = 600,
  }) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return const <String>[];
    }

    final lines = trimmed.split('\n');
    final chunks = <String>[];

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        continue;
      }
      if (line.length <= maxChunkLength) {
        chunks.add(line);
        continue;
      }

      // تقسيم الفقرة الطويلة جداً عند حدود الكلمات.
      int start = 0;
      while (start < line.length) {
        final remaining = line.length - start;
        if (remaining <= maxChunkLength) {
          chunks.add(line.substring(start).trim());
          break;
        }
        int end = start + maxChunkLength;
        final lastSpace = line.lastIndexOf(' ', end);
        if (lastSpace > start + (maxChunkLength ~/ 2)) {
          end = lastSpace;
        }
        final piece = line.substring(start, end).trim();
        if (piece.isNotEmpty) {
          chunks.add(piece);
        }
        start = end;
        while (start < line.length && line[start] == ' ') {
          start += 1;
        }
      }
    }

    return chunks;
  }

  static bool _isSkippableMark(int codeUnit, {required bool keepDaggerAlef}) {
    if (codeUnit == 0x0670) {
      return !keepDaggerAlef;
    }
    return (codeUnit >= 0x064B && codeUnit <= 0x065F) ||
        (codeUnit >= 0x06D6 && codeUnit <= 0x06ED) ||
        codeUnit == 0x0640 ||
        (codeUnit >= 0x200B && codeUnit <= 0x200F) ||
        codeUnit == 0xFEFF;
  }

  static String _mapBaseUnit(int codeUnit) {
    return switch (codeUnit) {
      0x0622 || 0x0623 || 0x0625 || 0x0671 => '\u0627', // أ إ آ ٱ -> ا
      0x0624 => '\u0648', // ؤ -> و
      0x0626 || 0x0649 => '\u064A', // ئ ى -> ي
      0x0629 => '\u0647', // ة -> ه
      _ => String.fromCharCode(codeUnit).toLowerCase(),
    };
  }

  static ({String text, List<int> starts, List<int> ends}) _buildMappedForm(
    String original, {
    required bool imlaei,
  }) {
    final buf = StringBuffer();
    final starts = <int>[];
    final ends = <int>[];
    final len = original.length;

    void appendChar(String ch, int start, int end) {
      if (ch == ' ' && (buf.isEmpty || starts.isEmpty)) {
        return;
      }
      if (ch == ' ' && starts.isNotEmpty) {
        final str = buf.toString();
        if (str.endsWith(' ')) {
          ends[ends.length - 1] = end;
          return;
        }
      }
      buf.write(ch);
      starts.add(start);
      ends.add(end);
    }

    int i = 0;
    while (i < len) {
      final cu = original.codeUnitAt(i);
      if (cu <= 0x20 || cu == 0x00A0) {
        final start = i;
        while (i < len) {
          final next = original.codeUnitAt(i);
          if (next <= 0x20 || next == 0x00A0) {
            i += 1;
          } else {
            break;
          }
        }
        appendChar(' ', start, i);
        continue;
      }

      if (imlaei && (cu == 0x06E7 || cu == 0x06E6)) {
        appendChar('\u064A', i, i + 1);
        i += 1;
        continue;
      }
      if (imlaei && cu == 0x06E5) {
        appendChar('\u0648', i, i + 1);
        i += 1;
        continue;
      }

      if (_isSkippableMark(cu, keepDaggerAlef: imlaei)) {
        if (ends.isNotEmpty) {
          ends[ends.length - 1] = i + 1;
        }
        i += 1;
        continue;
      }

      final start = i;
      int end = i + 1;
      // ضمّ الحركات التابعة للحرف الأساسي دون ابتلاع الألف الخنجرية في الوضع الإملائي.
      while (end < len &&
          _isSkippableMark(
            original.codeUnitAt(end),
            keepDaggerAlef: imlaei,
          )) {
        end += 1;
      }

      if (imlaei) {
        // اكتشاف أنماط الألف الخنجرية الشائعة في الرسم العثماني (مع تجاوز التشكيل/التطويل بينهما).
        if (cu == 0x0649 &&
            end < len &&
            original.codeUnitAt(end) == 0x0670) {
          int afterDagger = end + 1;
          while (afterDagger < len &&
              _isSkippableMark(
                original.codeUnitAt(afterDagger),
                keepDaggerAlef: false,
              )) {
            afterDagger += 1;
          }
          appendChar('\u064A', start, afterDagger);
          i = afterDagger;
          continue;
        }
        if (cu == 0x0648 &&
            end < len &&
            original.codeUnitAt(end) == 0x0670) {
          int afterDagger = end + 1;
          while (afterDagger < len &&
              _isSkippableMark(
                original.codeUnitAt(afterDagger),
                keepDaggerAlef: false,
              )) {
            afterDagger += 1;
          }
          final nextBase =
              afterDagger < len ? original.codeUnitAt(afterDagger) : -1;
          if (nextBase == 0x0629) {
            // الصلوٰة -> الصلاه
            appendChar('\u0627', start, afterDagger);
            i = afterDagger;
            continue;
          }
          // السمـٰوٰت / وٰ -> وا
          appendChar('\u0648', start, end);
          appendChar('\u0627', end, afterDagger);
          i = afterDagger;
          continue;
        }
        if (cu == 0x0621 &&
            end < len &&
            original.codeUnitAt(end) == 0x0627) {
          int afterAlef = end + 1;
          while (afterAlef < len &&
              _isSkippableMark(
                original.codeUnitAt(afterAlef),
                keepDaggerAlef: false,
              )) {
            afterAlef += 1;
          }
          appendChar('\u0627', start, afterAlef);
          i = afterAlef;
          continue;
        }
        if (cu == 0x0670) {
          int afterDagger = i + 1;
          while (afterDagger < len &&
              _isSkippableMark(
                original.codeUnitAt(afterDagger),
                keepDaggerAlef: false,
              )) {
            afterDagger += 1;
          }
          appendChar('\u0627', start, afterDagger);
          i = afterDagger;
          continue;
        }
      }

      appendChar(_mapBaseUnit(cu), start, end);
      i = end;
    }

    var text = buf.toString();
    while (text.endsWith(' ') && starts.isNotEmpty) {
      text = text.substring(0, text.length - 1);
      starts.removeLast();
      ends.removeLast();
    }
    return (text: text, starts: starts, ends: ends);
  }

  /// يعيد نطاقات تمييز الكلمة المطابقة داخل النص الأصلي دون تعديل حرف واحد منه.
  /// يدعم تجاهل التشكيل وفروق الهمزات والألف والرسم العثماني (الهيكلي والإملائي).
  static List<({int start, int end})> findHighlightRanges(
    String original,
    String rawQuery,
  ) {
    final qSk = normalizeQuranSkeleton(rawQuery);
    if (original.isEmpty || qSk.isEmpty) {
      return const <({int start, int end})>[];
    }
    final qIm = normalizeQuranImlaei(rawQuery);
    final rawRanges = <({int start, int end})>[];

    void collectMatches(
      ({String text, List<int> starts, List<int> ends}) form,
      String needle,
    ) {
      if (needle.isEmpty || form.text.isEmpty) {
        return;
      }
      int pos = 0;
      while (pos <= form.text.length - needle.length) {
        final found = form.text.indexOf(needle, pos);
        if (found < 0) {
          break;
        }
        final endIdx = found + needle.length - 1;
        if (found < form.starts.length && endIdx < form.ends.length) {
          final s = form.starts[found].clamp(0, original.length);
          final e = form.ends[endIdx].clamp(0, original.length);
          if (s < e) {
            rawRanges.add((start: s, end: e));
          }
        }
        pos = found + needle.length;
      }
    }

    final skForm = _buildMappedForm(original, imlaei: false);
    collectMatches(skForm, qSk);

    final imForm = _buildMappedForm(original, imlaei: true);
    if (rawRanges.isEmpty) {
      collectMatches(imForm, qSk);
    }
    if (rawRanges.isEmpty && qIm != qSk) {
      collectMatches(imForm, qIm);
    }

    // عند البحث بأكثر من كلمة دون تطابق متجاور حرفي، نميّز كل كلمة مطابقة على حدة.
    if (rawRanges.isEmpty && qSk.contains(' ')) {
      final tokens = qSk.split(' ').where((t) => t.isNotEmpty).toSet();
      final imTokens = qIm.split(' ').where((t) => t.isNotEmpty).toSet();
      for (final token in tokens) {
        collectMatches(skForm, token);
        collectMatches(imForm, token);
      }
      for (final token in imTokens) {
        if (!tokens.contains(token)) {
          collectMatches(imForm, token);
        }
      }
    }

    if (rawRanges.isEmpty) {
      return const <({int start, int end})>[];
    }
    rawRanges.sort((a, b) {
      final cmp = a.start.compareTo(b.start);
      return cmp != 0 ? cmp : a.end.compareTo(b.end);
    });
    final merged = <({int start, int end})>[rawRanges.first];
    for (int i = 1; i < rawRanges.length; i++) {
      final cur = rawRanges[i];
      final prev = merged.last;
      if (cur.start <= prev.end) {
        merged[merged.length - 1] = (
          start: prev.start,
          end: cur.end > prev.end ? cur.end : prev.end,
        );
      } else {
        merged.add(cur);
      }
    }
    return merged;
  }
}
