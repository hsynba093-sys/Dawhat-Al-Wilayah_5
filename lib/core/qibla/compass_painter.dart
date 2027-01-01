import 'dart:math' as math;

import 'package:flutter/material.dart';

/// رسّام خفيف للبوصلة بدون صور أو مؤثرات ثقيلة لضمان السلاسة على الأجهزة الضعيفة.
class CompassPainter extends CustomPainter {
  CompassPainter({
    required this.headingDeg,
    required this.targetBearingDeg,
    required this.isAligned,
    required this.dialColor,
    required this.borderColor,
    required this.tickColor,
    required this.primaryColor,
    required this.accentColor,
    required this.textColor,
  });

  final double headingDeg;
  final double targetBearingDeg;
  final bool isAligned;
  final Color dialColor;
  final Color borderColor;
  final Color tickColor;
  final Color primaryColor;
  final Color accentColor;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 6;

    // خلفية القرص والإطار الخارجي
    canvas.drawCircle(center, radius, Paint()..color = dialColor);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = isAligned ? primaryColor : borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = isAligned ? 4 : 2,
    );

    // تدوير علامات الاتجاهات وفقاً لدوران الهاتف
    final headingRad = -headingDeg * math.pi / 180.0;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(headingRad);

    for (int deg = 0; deg < 360; deg += 30) {
      final isCardinal = deg % 90 == 0;
      final angle = (deg - 90) * math.pi / 180.0;
      final inner = radius - (isCardinal ? 16 : 9);
      final p1 = Offset(math.cos(angle) * inner, math.sin(angle) * inner);
      final p2 = Offset(math.cos(angle) * radius, math.sin(angle) * radius);
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = deg == 0 ? accentColor : tickColor
          ..strokeWidth = isCardinal ? 2.5 : 1.2,
      );
    }

    const cardinals = <(int, String)>[
      (0, 'ش'),
      (90, 'ق'),
      (180, 'ج'),
      (270, 'غ'),
    ];
    for (final item in cardinals) {
      final angle = (item.$1 - 90) * math.pi / 180.0;
      final textRadius = radius - 30;
      final pos = Offset(
        math.cos(angle) * textRadius,
        math.sin(angle) * textRadius,
      );
      final painter = TextPainter(
        text: TextSpan(
          text: item.$2,
          style: TextStyle(
            color: item.$1 == 0 ? accentColor : textColor,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      painter.paint(
        canvas,
        pos - Offset(painter.width / 2, painter.height / 2),
      );
    }
    canvas.restore();

    // إبرة الاتجاه نحو الهدف (القبلة أو ضريح الإمام الحسين عليه السلام)
    final needleAngle = (targetBearingDeg - headingDeg) * math.pi / 180.0;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(needleAngle);

    final needleLength = radius - 46;
    final tipPath = Path()
      ..moveTo(0, -needleLength)
      ..lineTo(-10, 12)
      ..lineTo(0, 4)
      ..lineTo(10, 12)
      ..close();

    canvas.drawPath(
      tipPath,
      Paint()..color = isAligned ? primaryColor : accentColor,
    );

    final tailPath = Path()
      ..moveTo(0, needleLength * 0.42)
      ..lineTo(-7, 4)
      ..lineTo(7, 4)
      ..close();
    canvas.drawPath(tailPath, Paint()..color = borderColor);

    canvas.drawCircle(
      Offset.zero,
      7,
      Paint()..color = isAligned ? primaryColor : accentColor,
    );
    canvas.restore();

    // مؤشر ثابت أعلى البوصلة ليمثل مقدمة الهاتف
    final topMarker = Path()
      ..moveTo(center.dx, center.dy - radius - 2)
      ..lineTo(center.dx - 7, center.dy - radius + 10)
      ..lineTo(center.dx + 7, center.dy - radius + 10)
      ..close();
    canvas.drawPath(topMarker, Paint()..color = primaryColor);
  }

  @override
  bool shouldRepaint(covariant CompassPainter oldDelegate) {
    return (oldDelegate.headingDeg - headingDeg).abs() > 0.3 ||
        (oldDelegate.targetBearingDeg - targetBearingDeg).abs() > 0.1 ||
        oldDelegate.isAligned != isAligned ||
        oldDelegate.dialColor != dialColor ||
        oldDelegate.primaryColor != primaryColor;
  }
}
