import 'dart:math';
import 'package:flutter/material.dart';
import 'package:pqc_kybe/src/rust/api/pqc_api.dart';
import 'package:pqc_kybe/theme/cyber_theme.dart';

class EntropyCanvas extends StatefulWidget {
  final void Function(EntropyStatus status) onEntropyUpdate;
  final bool isReady;

  const EntropyCanvas({
    super.key,
    required this.onEntropyUpdate,
    required this.isReady,
  });

  @override
  State<EntropyCanvas> createState() => _EntropyCanvasState();
}

class _EntropyCanvasState extends State<EntropyCanvas>
    with SingleTickerProviderStateMixin {
  final Stopwatch _stopwatch = Stopwatch()..start();
  late final AnimationController _ticker;

  final List<_TrailPoint> _points = [];
  double _lastBits = 0.0;
  bool _isLowEntropyMotion = false;
  int _eventCount = 0;

  @override
  void initState() {
    super.initState();
    // Continuous 120Hz rendering loop for smooth trail decay
    _ticker = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat();

    _ticker.addListener(_decayParticles);
  }

  @override
  void dispose() {
    _ticker.removeListener(_decayParticles);
    _ticker.dispose();
    super.dispose();
  }

  void _decayParticles() {
    if (_points.isEmpty) return;
    final now = _stopwatch.elapsedMicroseconds;
    _points.removeWhere((p) => (now - p.timestampUs) > 650000); // 650ms decay
    setState(() {});
  }

  void _handlePointerEvent(PointerEvent event) {
    final pos = event.localPosition;
    final ts = _stopwatch.elapsedMicroseconds;
    final pressure = event.pressure > 0.0 ? event.pressure : 1.0;

    try {
      final status = pushPhysicalEvent(
        x: pos.dx,
        y: pos.dy,
        timestampUs: BigInt.from(ts),
        pressure: pressure,
        gyroX: 0.0,
        gyroY: 0.0,
        gyroZ: 0.0,
      );

      final deltaBits = status.accumulatedBits - _lastBits;
      _lastBits = status.accumulatedBits;
      _eventCount++;

      // When deltaBits is extremely low despite cursor movement, warn user
      if (_eventCount > 8 && deltaBits < 0.03) {
        _isLowEntropyMotion = true;
      } else {
        _isLowEntropyMotion = false;
      }

      final color = _isLowEntropyMotion
          ? CyberTheme.amberWarning
          : widget.isReady
              ? CyberTheme.neonGreen
              : CyberTheme.neonCyan;

      _points.add(_TrailPoint(
        position: pos,
        timestampUs: ts,
        color: color,
        pressure: pressure,
      ));

      widget.onEntropyUpdate(status);
    } catch (_) {
      // Ignored if session is reset or uninitialized
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF070B11),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: widget.isReady
              ? CyberTheme.neonGreen.withValues(alpha: 0.6)
              : _isLowEntropyMotion
                  ? CyberTheme.amberWarning.withValues(alpha: 0.5)
                  : CyberTheme.neonCyan.withValues(alpha: 0.35),
          width: 1.5,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _handlePointerEvent,
          onPointerMove: _handlePointerEvent,
          onPointerHover: _handlePointerEvent,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: _CyberTrailPainter(
                  points: List.of(_points),
                  nowUs: _stopwatch.elapsedMicroseconds,
                ),
              ),
              // Guide HUD
              Positioned(
                top: 14,
                left: 16,
                right: 16,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: widget.isReady
                                ? CyberTheme.neonGreen
                                : _isLowEntropyMotion
                                    ? CyberTheme.amberWarning
                                    : CyberTheme.neonCyan,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: (_isLowEntropyMotion
                                        ? CyberTheme.amberWarning
                                        : CyberTheme.neonCyan)
                                    .withValues(alpha: 0.7),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          widget.isReady
                              ? 'ENTROPY HARVEST FULL (512 BITS)'
                              : _isLowEntropyMotion
                                  ? '⚠ ROBOTIC / CONSTANT VELOCITY (PENALIZED)'
                                  : 'ACTIVE PHYSICAL SAMPLING (120Hz)',
                          style: TextStyle(
                            color: widget.isReady
                                ? CyberTheme.neonGreen
                                : _isLowEntropyMotion
                                    ? CyberTheme.amberWarning
                                    : CyberTheme.neonCyan,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Move cursor dynamically in curves & jitter',
                      style: TextStyle(
                        color: CyberTheme.textMuted.withValues(alpha: 0.8),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (_points.isEmpty && !widget.isReady)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.gesture_rounded,
                        size: 40,
                        color: CyberTheme.neonCyan.withValues(alpha: 0.4),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'SWIPE / MOVE CURSOR HERE TO HARVEST PHYSICAL NOISE',
                        style: TextStyle(
                          color: CyberTheme.neonCyan.withValues(alpha: 0.6),
                          fontSize: 12,
                          letterSpacing: 1.0,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Coordinates, timestamps & microsecond jitter feed the Shake256 sponge',
                        style: TextStyle(
                          color: CyberTheme.textMuted.withValues(alpha: 0.7),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrailPoint {
  final Offset position;
  final int timestampUs;
  final Color color;
  final double pressure;

  _TrailPoint({
    required this.position,
    required this.timestampUs,
    required this.color,
    required this.pressure,
  });
}

class _CyberTrailPainter extends CustomPainter {
  final List<_TrailPoint> points;
  final int nowUs;

  _CyberTrailPainter({required this.points, required this.nowUs});

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Subtle Cyber Grid
    final gridPaint = Paint()
      ..color = const Color(0xFF131D2E).withValues(alpha: 0.4)
      ..strokeWidth = 0.5;

    const step = 32.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    if (points.isEmpty) return;

    // 2. Trajectory lines & glowing particles
    for (int i = 0; i < points.length; i++) {
      final p = points[i];
      final ageUs = nowUs - p.timestampUs;
      if (ageUs < 0 || ageUs > 650000) continue;

      final life = 1.0 - (ageUs / 650000.0);
      final alpha = (life * 255).clamp(0, 255).toInt();
      final pointColor = p.color.withAlpha(alpha);

      // Connected trail
      if (i > 0) {
        final prev = points[i - 1];
        final prevAge = nowUs - prev.timestampUs;
        if (prevAge <= 650000) {
          final dist = (p.position - prev.position).distance;
          if (dist < 120.0) {
            final linePaint = Paint()
              ..color = pointColor.withValues(alpha: life * 0.7)
              ..strokeWidth = max(1.5, 4.0 * life * p.pressure)
              ..strokeCap = StrokeCap.round;
            canvas.drawLine(prev.position, p.position, linePaint);
          }
        }
      }

      // Outer Glow
      final glowPaint = Paint()
        ..color = pointColor.withValues(alpha: life * 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
      canvas.drawCircle(p.position, 6.0 * life, glowPaint);

      // Core Particle
      final corePaint = Paint()..color = pointColor;
      canvas.drawCircle(p.position, 2.5 * life, corePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CyberTrailPainter oldDelegate) => true;
}
