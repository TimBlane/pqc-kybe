import 'package:flutter/material.dart';

/// Display style for the PQC-Kybe brand emblem.
enum PqcKybeLogoStyle {
  /// Pair 1 squircle badge (Obsidian in dark mode, Ceramic Frost in light mode).
  badge,

  /// Borderless transparent vector glyph for inline headers or custom surfaces.
  bare,
}

class _PqcLogoPalette {
  final Color tileTopLeft;
  final Color tileBottomRight;
  final Color tileRim;
  final Color crossAxes;
  final Color foreground;

  const _PqcLogoPalette({
    required this.tileTopLeft,
    required this.tileBottomRight,
    required this.tileRim,
    required this.crossAxes,
    required this.foreground,
  });

  static const dark = _PqcLogoPalette(
    tileTopLeft: Color(0xFF132927),
    tileBottomRight: Color(0xFF091313),
    tileRim: Color(0x382DD4BF), // #2DD4BF @ 22%
    crossAxes: Color(0xEB0D9488), // #0D9488 @ 92%
    foreground: Color(0xFF2DD4BF),
  );

  static const light = _PqcLogoPalette(
    tileTopLeft: Color(0xFFFFFFFF),
    tileBottomRight: Color(0xFFE6F4F1),
    tileRim: Color(0x3D0D9488), // #0D9488 @ 24%
    crossAxes: Color(0xD94DB6AC), // #4DB6AC @ 85%
    foreground: Color(0xFF005A51),
  );

  static _PqcLogoPalette resolve(Brightness brightness) {
    return brightness == Brightness.dark ? dark : light;
  }
}

/// Resolution-independent vector PQC-Kybe app emblem (H3-L1 · 1.16x Pair 1).
///
/// Automatically adapts between the Dark Obsidian Quantum-Teal palette and the
/// Light Ceramic-Frost Emerald palette based on active [Theme.of(context).brightness].
class PqcKybeLogo extends StatelessWidget {
  final double size;
  final PqcKybeLogoStyle style;
  final Brightness? brightnessOverride;

  const PqcKybeLogo({
    super.key,
    this.size = 44,
    this.style = PqcKybeLogoStyle.badge,
    this.brightnessOverride,
  });

  @override
  Widget build(BuildContext context) {
    final brightness = brightnessOverride ?? Theme.of(context).brightness;
    return Semantics(
      label: 'PQC-Kybe emblem',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _PqcKybeLogoPainter(
            brightness: brightness,
            style: style,
          ),
        ),
      ),
    );
  }
}

class _PqcKybeLogoPainter extends CustomPainter {
  final Brightness brightness;
  final PqcKybeLogoStyle style;

  const _PqcKybeLogoPainter({
    required this.brightness,
    required this.style,
  });

  static const double _designSize = 128.0;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / _designSize;
    final dx = (size.width - _designSize * s) / 2.0;
    final dy = (size.height - _designSize * s) / 2.0;

    canvas.save();
    canvas.translate(dx, dy);

    final palette = _PqcLogoPalette.resolve(brightness);
    final bool boostTinyStrokes = size.shortestSide <= 24.0;

    if (style == PqcKybeLogoStyle.badge) {
      _drawBadgeTile(canvas, s, palette);
    }
    _drawCrossBolts(canvas, s, palette);
    _drawEllipticCurve(canvas, s, palette, boostTinyStrokes);
    _drawVaultLock(canvas, s, palette);

    canvas.restore();
  }

  void _drawBadgeTile(Canvas canvas, double s, _PqcLogoPalette palette) {
    final tileRect = Rect.fromLTWH(4.0 * s, 4.0 * s, 120.0 * s, 120.0 * s);
    final tileRRect = RRect.fromRectAndRadius(tileRect, Radius.circular(28.0 * s));
    final gradShader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [palette.tileTopLeft, palette.tileBottomRight],
    ).createShader(Rect.fromLTWH(12.0 * s, 8.0 * s, 104.0 * s, 112.0 * s));

    canvas.drawRRect(tileRRect, Paint()..shader = gradShader);

    final rimRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(4.75 * s, 4.75 * s, 118.5 * s, 118.5 * s),
      Radius.circular(27.25 * s),
    );
    canvas.drawRRect(
      rimRRect,
      Paint()
        ..color = palette.tileRim
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * s,
    );
  }

  void _drawCrossBolts(Canvas canvas, double s, _PqcLogoPalette palette) {
    final boltPaint = Paint()
      ..color = palette.crossAxes
      ..style = PaintingStyle.fill;
    final capR = Radius.circular(3.48 * s);

    // 4 exact segments cleanly terminated around the (36.74..72.70, 46.02..81.98) lock pocket.
    final arms = <RRect>[
      RRect.fromLTRBAndCorners(9.48 * s, 60.52 * s, 36.74 * s, 67.48 * s, topLeft: capR, bottomLeft: capR),
      RRect.fromLTRBAndCorners(72.70 * s, 60.52 * s, 118.52 * s, 67.48 * s, topRight: capR, bottomRight: capR),
      RRect.fromLTRBAndCorners(51.24 * s, 9.48 * s, 58.20 * s, 46.02 * s, topLeft: capR, topRight: capR),
      RRect.fromLTRBAndCorners(51.24 * s, 81.98 * s, 58.20 * s, 118.52 * s, bottomLeft: capR, bottomRight: capR),
    ];

    for (final arm in arms) {
      canvas.drawRRect(arm, boltPaint);
    }
  }

  void _drawEllipticCurve(
    Canvas canvas,
    double s,
    _PqcLogoPalette palette,
    bool boostTinyStrokes,
  ) {
    final curvePath = Path()
      ..moveTo(105.76 * s, 15.28 * s)
      ..cubicTo(89.52 * s, 31.52 * s, 80.24 * s, 41.96 * s, 69.80 * s, 41.96 * s)
      ..cubicTo(59.36 * s, 41.96 * s, 52.40 * s, 32.68 * s, 41.96 * s, 32.68 * s)
      ..cubicTo(28.04 * s, 32.68 * s, 21.08 * s, 46.60 * s, 21.08 * s, 64.00 * s)
      ..cubicTo(21.08 * s, 81.40 * s, 28.04 * s, 95.32 * s, 41.96 * s, 95.32 * s)
      ..cubicTo(52.40 * s, 95.32 * s, 59.36 * s, 86.04 * s, 69.80 * s, 86.04 * s)
      ..cubicTo(80.24 * s, 86.04 * s, 89.52 * s, 96.48 * s, 105.76 * s, 112.72 * s);

    final double strokeW = (boostTinyStrokes ? 4.35 : 3.48) * s;
    canvas.drawPath(
      curvePath,
      Paint()
        ..color = palette.foreground
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  void _drawVaultLock(Canvas canvas, double s, _PqcLogoPalette palette) {
    final lockPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(40.80 * s, 50.08 * s, 27.84 * s, 27.84 * s),
          Radius.circular(6.96 * s),
        ),
      )
      ..moveTo(52.63 * s, 64.23 * s)
      ..arcToPoint(
        Offset(56.81 * s, 64.23 * s),
        radius: Radius.circular(3.71 * s),
        largeArc: true,
        clockwise: true,
      )
      ..lineTo(57.74 * s, 72.58 * s)
      ..lineTo(51.70 * s, 72.58 * s)
      ..close();

    canvas.drawPath(
      lockPath,
      Paint()
        ..color = palette.foreground
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _PqcKybeLogoPainter oldDelegate) {
    return oldDelegate.brightness != brightness || oldDelegate.style != style;
  }
}
