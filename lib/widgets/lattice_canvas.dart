import 'dart:math';
import 'package:flutter/material.dart';
import 'package:pqc_kybe/src/rust/api/pqc_api.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/cyber_theme.dart';
import 'package:pqc_kybe/widgets/entropy_sparkline.dart';

class LatticeEntropyCanvas extends StatefulWidget {
  final void Function(EntropyStatus status) onEntropyUpdate;
  final bool isReady;
  final LocaleState? localeState;

  const LatticeEntropyCanvas({
    super.key,
    required this.onEntropyUpdate,
    required this.isReady,
    this.localeState,
  });

  @override
  State<LatticeEntropyCanvas> createState() => _LatticeEntropyCanvasState();
}

class _LatticeEntropyCanvasState extends State<LatticeEntropyCanvas>
    with SingleTickerProviderStateMixin {
  final Stopwatch _stopwatch = Stopwatch()..start();
  late final AnimationController _ticker;

  final List<_TrailPoint> _points = [];
  final List<_SparkParticle> _sparks = [];
  final List<double> _deltaHistory = List.filled(40, 0.0, growable: true);

  Offset? _pointerPos;
  double _lastBits = 0.0;
  double _currentDelta = 0.0;
  bool _isLowEntropyMotion = false;
  int _eventCount = 0;

  @override
  void initState() {
    super.initState();
    // 120Hz continuous refresh loop for fluid trail decay and particle physics
    _ticker = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat();

    _ticker.addListener(_updatePhysics);
  }

  @override
  void dispose() {
    _ticker.removeListener(_updatePhysics);
    _ticker.dispose();
    super.dispose();
  }

  void _updatePhysics() {
    final now = _stopwatch.elapsedMicroseconds;

    // Decay trail points (600ms)
    _points.removeWhere((p) => (now - p.timestampUs) > 600000);

    // Update & decay sparks
    for (int i = _sparks.length - 1; i >= 0; i--) {
      final s = _sparks[i];
      final age = (now - s.birthUs) / 400000.0; // 400ms life
      if (age >= 1.0) {
        _sparks.removeAt(i);
      } else {
        s.position += s.velocity;
        s.life = 1.0 - age;
      }
    }

    if (mounted) setState(() {});
  }

  void _spawnSparks(Offset pos, Color color, int count) {
    final rand = Random();
    final now = _stopwatch.elapsedMicroseconds;
    for (int i = 0; i < count; i++) {
      final angle = rand.nextDouble() * 2 * pi;
      final speed = 1.5 + rand.nextDouble() * 4.0;
      _sparks.add(_SparkParticle(
        position: pos,
        velocity: Offset(cos(angle) * speed, sin(angle) * speed),
        color: color,
        birthUs: now,
        size: 1.5 + rand.nextDouble() * 2.0,
      ));
    }
  }

  void _handlePointerEvent(PointerEvent event) {
    final pos = event.localPosition;
    final ts = _stopwatch.elapsedMicroseconds;
    final pressure = event.pressure > 0.0 ? event.pressure : 1.0;
    _pointerPos = pos;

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

      final deltaBits = max(0.0, status.accumulatedBits - _lastBits);
      _currentDelta = deltaBits;
      _lastBits = status.accumulatedBits;
      _eventCount++;

      // Record sparkline history (cap at 80 items)
      _deltaHistory.add(deltaBits);
      if (_deltaHistory.length > 80) {
        _deltaHistory.removeAt(0);
      }

      // Detect robotic/uniform linear motion with low entropy increment
      if (_eventCount > 10 && deltaBits < 0.012) {
        _isLowEntropyMotion = true;
      } else {
        _isLowEntropyMotion = false;
      }

      final color = _isLowEntropyMotion
          ? CyberTheme.amberWarning
          : widget.isReady
              ? CyberTheme.emeraldGreen
              : CyberTheme.neonCyan;

      // Check sharp curvature to spawn particle bursts
      if (_points.length >= 2) {
        final pPrev = _points.last.position;
        final dist = (pos - pPrev).distance;
        if (dist > 18.0) {
          _spawnSparks(pos, color, 3);
        }
      }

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
    final l10n = widget.localeState ?? LocaleState();
    final borderColor = widget.isReady
        ? CyberTheme.emeraldGreen
        : _isLowEntropyMotion
            ? CyberTheme.amberWarning
            : CyberTheme.neonCyan;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF06090F),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: borderColor.withValues(alpha: widget.isReady ? 0.7 : 0.4),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: borderColor.withValues(alpha: 0.07),
            blurRadius: 20,
            spreadRadius: 2,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: MouseRegion(
          onExit: (_) {
            _pointerPos = null;
            if (mounted) setState(() {});
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _handlePointerEvent,
            onPointerMove: _handlePointerEvent,
            onPointerHover: _handlePointerEvent,
            onPointerCancel: (_) {
              _pointerPos = null;
              if (mounted) setState(() {});
            },
            child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Lattice Distortion & Ribbon Spline Canvas
              CustomPaint(
                painter: _LatticeCanvasPainter(
                  pointerPos: _pointerPos,
                  points: List.of(_points),
                  sparks: List.of(_sparks),
                  nowUs: _stopwatch.elapsedMicroseconds,
                  isWarning: _isLowEntropyMotion,
                  isReady: widget.isReady,
                ),
              ),

              // 2. Top Header HUD
              Positioned(
                top: 14,
                left: 16,
                right: 16,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF080D16).withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: borderColor.withValues(alpha: 0.5)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: borderColor,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: borderColor.withValues(alpha: 0.8),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            widget.isReady
                                ? (l10n.isZh ? '格点晶格已饱和 (≥ 512 比特)' : 'LATTICE FIELD SATURATED (≥ 512 BITS)')
                                : _isLowEntropyMotion
                                    ? (l10n.isZh ? '⚠ 检测到机械匀速直线 (请做无规则变速曲线)' : '⚠ LINEAR TRAJECTORY DETECTED (MOVE ERRATICALLY)')
                                    : (l10n.isZh ? 'ML-KEM 格基引力场 (120Hz 实时高频采集)' : 'ML-KEM LATTICE GRAVITY FIELD (120Hz ACTIVE)'),
                            style: CyberTheme.mono(
                              color: borderColor,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      l10n.nonLinearTip,
                      style: CyberTheme.mono(
                        color: CyberTheme.textMuted.withValues(alpha: 0.7),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),

              // 3. Bottom Corner Oscilloscope Sparkline
              Positioned(
                bottom: 12,
                left: 16,
                child: EntropySparkline(
                  deltaHistory: _deltaHistory,
                  isWarning: _isLowEntropyMotion,
                  currentDelta: _currentDelta,
                ),
              ),

              // 4. Center Guidance when Idle
              if (_points.isEmpty && !widget.isReady)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.blur_on_rounded,
                        size: 44,
                        color: CyberTheme.neonCyan.withValues(alpha: 0.4),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        l10n.swipeCanvasGuidance,
                        style: CyberTheme.mono(
                          color: CyberTheme.neonCyan.withValues(alpha: 0.75),
                          fontSize: 12,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        l10n.canvasSubGuidance,
                        style: CyberTheme.mono(
                          color: CyberTheme.textMuted.withValues(alpha: 0.8),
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

class _SparkParticle {
  Offset position;
  Offset velocity;
  Color color;
  int birthUs;
  double size;
  double life = 1.0;

  _SparkParticle({
    required this.position,
    required this.velocity,
    required this.color,
    required this.birthUs,
    required this.size,
  });
}

class _LatticeCanvasPainter extends CustomPainter {
  final Offset? pointerPos;
  final List<_TrailPoint> points;
  final List<_SparkParticle> sparks;
  final int nowUs;
  final bool isWarning;
  final bool isReady;

  _LatticeCanvasPainter({
    required this.pointerPos,
    required this.points,
    required this.sparks,
    required this.nowUs,
    required this.isWarning,
    required this.isReady,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const spacing = 28.0;
    const influenceRadius = 120.0;

    final baseNodeColor = const Color(0xFF131C2C).withValues(alpha: 0.45);
    final glowColor = isReady
        ? CyberTheme.emeraldGreen
        : isWarning
            ? CyberTheme.amberWarning
            : CyberTheme.neonCyan;

    // 1. Draw Lattice Nodes with Radial Gravity Distortion
    final nodePaint = Paint();
    final pPos = pointerPos;

    for (double x = 14; x < size.width; x += spacing) {
      for (double y = 14; y < size.height; y += spacing) {
        var drawPos = Offset(x, y);
        var radius = 1.1;
        var nodeCol = baseNodeColor;

        if (pPos != null) {
          final diff = drawPos - pPos;
          final dist = diff.distance;

          if (dist < influenceRadius && dist > 0.1) {
            final factor = (1.0 - (dist / influenceRadius));
            final displacement = (diff / dist) * (14.0 * factor * factor);
            drawPos += displacement;

            nodeCol = Color.lerp(baseNodeColor, glowColor, factor * 0.95)!;
            radius = 1.1 + (2.4 * factor);

            // Connect neighboring distorted nodes
            if (factor > 0.5) {
              final linkPaint = Paint()
                ..color = glowColor.withValues(alpha: factor * 0.15)
                ..strokeWidth = 0.8;
              canvas.drawLine(drawPos, pPos, linkPaint);
            }
          }
        }

        nodePaint.color = nodeCol;
        canvas.drawCircle(drawPos, radius, nodePaint);
      }
    }

    // 2. Draw Multi-Layer Spline Ribbon Trail
    if (points.length >= 2) {
      // Build smooth Catmull-Rom / Quadratic Bezier Path
      final path = Path();
      path.moveTo(points.first.position.dx, points.first.position.dy);

      for (int i = 1; i < points.length; i++) {
        final p0 = points[i - 1].position;
        final p1 = points[i].position;
        final mid = (p0 + p1) / 2;
        path.quadraticBezierTo(p0.dx, p0.dy, mid.dx, mid.dy);
      }
      path.lineTo(points.last.position.dx, points.last.position.dy);

      // Layer A: Outer Wide Ambient Glow
      final outerGlowPaint = Paint()
        ..color = glowColor.withValues(alpha: 0.28)
        ..strokeWidth = 14.0
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
      canvas.drawPath(path, outerGlowPaint);

      // Layer B: Main Neon Ribbon
      final ribbonPaint = Paint()
        ..color = glowColor.withValues(alpha: 0.85)
        ..strokeWidth = 4.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, ribbonPaint);

      // Layer C: High-Energy Filament Core
      final corePaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, corePaint);
    }

    // 3. Draw Spark Particles
    for (final s in sparks) {
      final sparkAlpha = (s.life * 255).clamp(0, 255).toInt();
      final pColor = s.color.withAlpha(sparkAlpha);

      final sparkGlow = Paint()
        ..color = pColor.withValues(alpha: s.life * 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
      canvas.drawCircle(s.position, s.size * 1.8 * s.life, sparkGlow);

      final sparkCore = Paint()..color = Colors.white.withAlpha(sparkAlpha);
      canvas.drawCircle(s.position, s.size * 0.8 * s.life, sparkCore);
    }
  }

  @override
  bool shouldRepaint(covariant _LatticeCanvasPainter oldDelegate) => true;
}
