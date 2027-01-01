import 'dart:math' as math;

import 'package:geomag/geomag.dart';

/// الأهداف المدعومة في البوصلة.
enum CompassTarget {
  kaaba,
  imamHussainShrine,
}

/// تقدير دقة البوصلة اعتماداً على مقارنة شدة المجال المغناطيسي المقاسة بالنموذج العالمي WMM.
enum CompassAccuracy {
  unknown,
  low,
  medium,
  high,
}

/// بيانات المجال المغناطيسي المحسوبة بدون إنترنت من نموذج WMM.
class MagneticInfo {
  const MagneticInfo({
    required this.declinationDeg,
    required this.expectedIntensityUt,
  });

  static const MagneticInfo fallback = MagneticInfo(
    declinationDeg: 0.0,
    expectedIntensityUt: null,
  );

  final double declinationDeg;
  final double? expectedIntensityUt;
}

/// حسابات جغرافية ومغناطيسية نقية (بدون إنترنت) للقبلة وضريح الإمام الحسين عليه السلام.
abstract final class GeoBearing {
  // إحداثيات الكعبة المشرفة (مكة المكرمة)
  static const double kaabaLat = 21.4225;
  static const double kaabaLon = 39.8262;

  // إحداثيات ضريح الإمام الحسين عليه السلام (كربلاء المقدسة)
  static const double imamHussainShrineLat = 32.6164;
  static const double imamHussainShrineLon = 44.0324;

  static const double _earthRadiusKm = 6371.0;
  static final GeoMag _geoMag = GeoMag();

  static (double lat, double lon) coordinatesFor(CompassTarget target) {
    switch (target) {
      case CompassTarget.kaaba:
        return (kaabaLat, kaabaLon);
      case CompassTarget.imamHussainShrine:
        return (imamHussainShrineLat, imamHussainShrineLon);
    }
  }

  /// يحسب زاوية الاتجاه الابتدائية من موقع المستخدم إلى الهدف (0°–360° من الشمال الحقيقي).
  static double bearingDegrees({
    required double fromLat,
    required double fromLon,
    required double toLat,
    required double toLon,
  }) {
    final dLon = _degToRad(toLon - fromLon);
    final lat1 = _degToRad(fromLat);
    final lat2 = _degToRad(toLat);

    final y = math.sin(dLon) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);

    return normalize360(_radToDeg(math.atan2(y, x)));
  }

  /// يحسب المسافة التقريبية بالكيلومترات (معادلة هافرساين).
  static double distanceKm({
    required double fromLat,
    required double fromLon,
    required double toLat,
    required double toLon,
  }) {
    final dLat = _degToRad(toLat - fromLat);
    final dLon = _degToRad(toLon - fromLon);
    final lat1 = _degToRad(fromLat);
    final lat2 = _degToRad(toLat);

    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return _earthRadiusKm * c;
  }

  /// يعيد الزاوية ضمن المجال [0, 360).
  static double normalize360(double angle) => (angle % 360.0 + 360.0) % 360.0;

  /// يعيد أقصر فرق زاوي موجّه ضمن [-180, 180]
  /// (الموجب: نحو اليمين، السالب: نحو اليسار).
  static double shortestDelta({
    required double fromDeg,
    required double toDeg,
  }) {
    final diff = (toDeg - fromDeg + 540.0) % 360.0 - 180.0;
    return diff;
  }

  /// شدة المجال المغناطيسي بالميكروتسلا (الطبيعي عادةً بين 20 و 70).
  static double magneticFieldStrength(double mx, double my, double mz) {
    return math.sqrt(mx * mx + my * my + mz * mz);
  }

  /// يحسب الانحراف المغناطيسي وشدة المجال المتوقعة (نموذج WMM بدون إنترنت).
  static MagneticInfo magneticInfo({
    required double latitude,
    required double longitude,
    DateTime? date,
  }) {
    try {
      final result = _geoMag.calculate(latitude, longitude, 0.0, date);
      final dec = result.dec;
      final safeDec = (dec.isNaN || dec.isInfinite) ? 0.0 : dec;
      final tiUt = result.ti / 1000.0;
      final safeTi = (tiUt.isFinite && tiUt >= 15.0 && tiUt <= 80.0)
          ? tiUt
          : null;
      return MagneticInfo(
        declinationDeg: safeDec,
        expectedIntensityUt: safeTi,
      );
    } catch (_) {
      return MagneticInfo.fallback;
    }
  }

  /// يحسب الانحراف المغناطيسي (نموذج WMM بدون إنترنت) بالدرجات:
  /// موجب نحو الشرق، وسالب نحو الغرب.
  static double magneticDeclinationDegrees({
    required double latitude,
    required double longitude,
    DateTime? date,
  }) {
    return magneticInfo(
      latitude: latitude,
      longitude: longitude,
      date: date,
    ).declinationDeg;
  }

  /// يقيّم دقة البوصلة بناءً على فرق شدة المجال المقاسة عن المتوقع عالمياً.
  static CompassAccuracy evaluateCompassAccuracy({
    required double measuredStrengthUt,
    double? expectedStrengthUt,
  }) {
    if (!measuredStrengthUt.isFinite || measuredStrengthUt <= 0) {
      return CompassAccuracy.unknown;
    }
    if (measuredStrengthUt < 20.0 || measuredStrengthUt > 70.0) {
      return CompassAccuracy.low;
    }
    if (expectedStrengthUt == null) {
      return CompassAccuracy.medium;
    }
    final diff = (measuredStrengthUt - expectedStrengthUt).abs();
    if (diff <= 8.0) {
      return CompassAccuracy.high;
    }
    if (diff <= 16.0) {
      return CompassAccuracy.medium;
    }
    return CompassAccuracy.low;
  }

  /// يحوّل زاوية الشمال المغناطيسي إلى زاوية الشمال الحقيقي بتطبيق الانحراف المغناطيسي.
  static double applyDeclination({
    required double magneticHeadingDeg,
    required double declinationDeg,
  }) {
    return normalize360(magneticHeadingDeg + declinationDeg);
  }

  /// يحسب اتجاه الهاتف (0°–360°) مع تعويض ميل الهاتف باستخدام التسارع والمغناطيس.
  static double? tiltCompensatedHeading({
    required double ax,
    required double ay,
    required double az,
    required double mx,
    required double my,
    required double mz,
  }) {
    // متجه الشرق: H = m × a
    double hx = my * az - mz * ay;
    double hy = mz * ax - mx * az;
    double hz = mx * ay - my * ax;

    final normH = math.sqrt(hx * hx + hy * hy + hz * hz);
    if (normH < 0.1) {
      return null;
    }
    final invH = 1.0 / normH;
    hx *= invH;
    hy *= invH;
    hz *= invH;

    final normA = math.sqrt(ax * ax + ay * ay + az * az);
    if (normA < 0.1) {
      return null;
    }
    final invA = 1.0 / normA;
    final nax = ax * invA;
    final naz = az * invA;

    // متجه الشمال (مركبة Y فقط لحساب زاوية السمت): M = A × H
    final my2 = naz * hx - nax * hz;

    final azimuthRad = math.atan2(hy, my2);
    return normalize360(_radToDeg(azimuthRad));
  }

  static double _degToRad(double d) => d * math.pi / 180.0;
  static double _radToDeg(double r) => r * 180.0 / math.pi;
}
