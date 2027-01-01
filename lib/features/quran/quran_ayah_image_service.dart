import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:share_plus/share_plus.dart';

import 'quran_models.dart';
import 'quran_service.dart';

/// خدمة تصدير ومشاركة الآية كصورة PNG باستخدام خط AmiriQuran نفسه بدون قص للآيات الطويلة.
class QuranAyahImageService {
  const QuranAyahImageService._();

  static const double canvasWidth = 1080.0;
  static const double outerMargin = 56.0;
  static const double innerPadX = 56.0;
  static const double innerPadTop = 88.0;
  static const double innerPadBottom = 80.0;
  static const double gapBetweenTextAndRef = 52.0;
  static const double minCanvasHeight = 620.0;
  static const double maxCanvasHeight = 8192.0;
  static const double defaultAyahFontSize = 44.0;
  static const double minAyahFontSize = 16.0;
  static const double ayahLineHeight = 2.15;
  static const double refFontSize = 30.0;

  static String fileNameFor(QuranSurah surah, QuranAyah ayah) {
    return 'ayah_${surah.number}_${ayah.ayahNumber}.png';
  }

  /// يرسم الآية مع اسم السورة ورقمها كصورة PNG كاملة الارتفاع دون تعديل أي حرف من النص.
  static Future<Uint8List> renderAyahPng({
    required QuranSurah surah,
    required QuranAyah ayah,
    bool isDark = false,
    bool isSepia = false,
  }) async {
    final referenceText = '(${surah.name}: ${ayah.ayahNumber})';
    const maxTextWidth = canvasWidth - (outerMargin + innerPadX) * 2;
    const double accentWidth = 140.0;

    final Color outerBg;
    final Color cardBg;
    final Color borderColor;
    final Color ayahColor;
    final Color refColor;

    if (isDark) {
      outerBg = const Color(0xFF121715);
      cardBg = const Color(0xFF1B2320);
      borderColor = const Color(0xFF2F3D37);
      ayahColor = const Color(0xFFF1ECE3);
      refColor = const Color(0xFF7DC3A8);
    } else if (isSepia) {
      outerBg = const Color(0xFFF4ECD8);
      cardBg = const Color(0xFFFAF3E3);
      borderColor = const Color(0xFFD5C5A3);
      ayahColor = const Color(0xFF332719);
      refColor = const Color(0xFF1D5B47);
    } else {
      outerBg = const Color(0xFFF7F5F0);
      cardBg = const Color(0xFFFFFFFF);
      borderColor = const Color(0xFFDDD5C7);
      ayahColor = const Color(0xFF1F1D1A);
      refColor = const Color(0xFF1D5B47);
    }

    final refPainter = TextPainter(
      text: TextSpan(
        text: referenceText,
        style: TextStyle(
          color: refColor,
          fontSize: refFontSize,
          fontWeight: FontWeight.w600,
          height: 1.4,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
    );

    TextPainter? ayahPainter;
    ui.Image? image;
    try {
      refPainter.layout(maxWidth: maxTextWidth);

      double fontSize = defaultAyahFontSize;
      double totalHeight = minCanvasHeight;
      while (true) {
        ayahPainter?.dispose();
        ayahPainter = TextPainter(
          text: TextSpan(
            text: ayah.text,
            style: TextStyle(
              fontFamily: QuranService.quranFontFamily,
              color: ayahColor,
              fontSize: fontSize,
              height: ayahLineHeight,
            ),
          ),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.center,
        );
        ayahPainter.layout(maxWidth: maxTextWidth);
        totalHeight = outerMargin * 2 +
            innerPadTop +
            ayahPainter.height +
            gapBetweenTextAndRef +
            refPainter.height +
            innerPadBottom;
        if (totalHeight <= maxCanvasHeight || fontSize <= minAyahFontSize) {
          break;
        }
        fontSize = (fontSize - 2.0).clamp(minAyahFontSize, defaultAyahFontSize);
      }

      final int widthPx = canvasWidth.round();
      final int heightPx = totalHeight
          .ceil()
          .clamp(minCanvasHeight.round(), maxCanvasHeight.round());
      final double drawHeight = heightPx.toDouble();

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(
        recorder,
        Rect.fromLTWH(0, 0, canvasWidth, drawHeight),
      );

      // خلفية الإطار الخارجي
      canvas.drawRect(
        Rect.fromLTWH(0, 0, canvasWidth, drawHeight),
        Paint()..color = outerBg,
      );

      // البطاقة الداخلية
      final cardRect = Rect.fromLTWH(
        outerMargin,
        outerMargin,
        canvasWidth - outerMargin * 2,
        drawHeight - outerMargin * 2,
      );
      final cardRRect = RRect.fromRectAndRadius(
        cardRect,
        const Radius.circular(32),
      );
      canvas.drawRRect(cardRRect, Paint()..color = cardBg);
      canvas.drawRRect(
        cardRRect,
        Paint()
          ..color = borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0,
      );

      // خط زخرفي علوي بسيط
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(
            (canvasWidth - accentWidth) / 2,
            outerMargin + 40,
            accentWidth,
            6,
          ),
          const Radius.circular(3),
        ),
        Paint()..color = refColor,
      );

      final contentHeight =
          ayahPainter.height + gapBetweenTextAndRef + refPainter.height;
      final availableInner = cardRect.height - innerPadTop - innerPadBottom;
      final extraTop = availableInner > contentHeight
          ? (availableInner - contentHeight) / 2
          : 0.0;
      final ayahTop = cardRect.top + innerPadTop + extraTop;
      final ayahLeft =
          cardRect.left + innerPadX + (maxTextWidth - ayahPainter.width) / 2;
      ayahPainter.paint(canvas, Offset(ayahLeft, ayahTop));

      final refTop = ayahTop + ayahPainter.height + gapBetweenTextAndRef;
      final refLeft =
          cardRect.left + innerPadX + (maxTextWidth - refPainter.width) / 2;
      refPainter.paint(canvas, Offset(refLeft, refTop));

      final picture = recorder.endRecording();
      try {
        image = await picture.toImage(widthPx, heightPx);
      } finally {
        picture.dispose();
      }
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('Failed to encode ayah image as PNG.');
      }
      return byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );
    } finally {
      ayahPainter?.dispose();
      refPainter.dispose();
      image?.dispose();
    }
  }

  /// يصدر الآية كصورة PNG ثم يفتح نافذة المشاركة الأصلية.
  static Future<void> shareAyahImage({
    required QuranSurah surah,
    required QuranAyah ayah,
    bool isDark = false,
    bool isSepia = false,
  }) async {
    final bytes = await renderAyahPng(
      surah: surah,
      ayah: ayah,
      isDark: isDark,
      isSepia: isSepia,
    );
    final fileName = fileNameFor(surah, ayah);
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[
          XFile.fromData(
            bytes,
            mimeType: 'image/png',
            name: fileName,
          ),
        ],
      ),
    );
  }
}
