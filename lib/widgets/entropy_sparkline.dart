import 'dart:math';
import 'package:flutter/material.dart';
import 'package:pqc_kybe/theme/cyber_theme.dart';

class EntropySparkline extends StatelessWidget {
  final List<double> deltaHistory;
  final bool isWarning;
  final double currentDelta;

  const EntropySparkline({
    super.key,
    required this.deltaHistory,
    required this.isWarning,
    required this.currentDelta,
  });

  @override
  Widget build(BuildContext context) {
    final accentColor = isWarning ? CyberTheme.amberWarning : CyberTheme.neonCyan;
    final maxVal = deltaHistory.isEmpty ? 1.0 : max(0.8, deltaHistory.reduce(max));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF070B12).withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: accentColor.withValues(alpha: 0.8),
                      blurRadius: 4,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'ENTROPY OSCILLOSCOPE',
                style: CyberTheme.mono(
                  color: CyberTheme.textMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'Δ ${currentDelta.toStringAsFixed(3)} b/evt',
                style: CyberTheme.mono(
                  color: accentColor,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: 220,
            height: 38,
            child: CustomPaint(
              painter: _SparklinePainter(
                data: deltaHistory,
                color: accentColor,
                maxVal: maxVal,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> data;
  final Color color;
  final double maxVal;

  _SparklinePainter({
    required this.data,
    required this.color,
    required this.maxVal,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (data.length < 2) return;

    final width = size.width;
    final height = size.height;

    // 1. Draw threshold line at ~0.02 of max
    final thresholdY = height - (0.01 / maxVal) * (height - 6) - 3;
    final dashPaint = Paint()
      ..color = CyberTheme.amberWarning.withValues(alpha: 0.3)
      ..strokeWidth = 0.8;
    for (double x = 0; x < width; x += 6) {
      canvas.drawLine(Offset(x, thresholdY), Offset(x + 3, thresholdY), dashPaint);
    }

    // 2. Build curve path
    final dx = width / (data.length - 1);
    final path = Path();
    final fillPath = Path();

    for (int i = 0; i < data.length; i++) {
      final x = i * dx;
      final normalized = (data[i] / maxVal).clamp(0.0, 1.0);
      final y = height - (normalized * (height - 8)) - 4;

      if (i == 0) {
        path.moveTo(x, y);
        fillPath.moveTo(x, height);
        fillPath.lineTo(x, y);
      } else {
        final prevX = (i - 1) * dx;
        final prevNorm = (data[i - 1] / maxVal).clamp(0.0, 1.0);
        final prevY = height - (prevNorm * (height - 8)) - 4;

        final midX = (prevX + x) / 2;
        path.cubicTo(midX, prevY, midX, y, x, y);
        fillPath.cubicTo(midX, prevY, midX, y, x, y);
      }
    }

    fillPath.lineTo(width, height);
    fillPath.close();

    // 3. Draw gradient fill
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: 0.28),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, width, height));
    canvas.drawPath(fillPath, fillPaint);

    // 4. Draw stroke line
    final strokePaint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, strokePaint);

    // 5. Draw pulse point at latest position
    final lastNormalized = (data.last / maxVal).clamp(0.0, 1.0);
    final lastY = height - (lastNormalized * (height - 8)) - 4;
    final lastPos = Offset(width, lastY);

    final dotGlow = Paint()
      ..color = color.withValues(alpha: 0.4)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawCircle(lastPos, 4, dotGlow);

    final dotCore = Paint()..color = Colors.white;
    canvas.drawCircle(lastPos, 2, dotCore);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) => true;
}
