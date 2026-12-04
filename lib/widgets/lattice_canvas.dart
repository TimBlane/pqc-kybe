import 'dart:math';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:pqc_kybe/src/rust/api/pqc_api.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/m3_theme.dart';

/// Eagerly claims the gesture arena on pointer down so dragging inside the
/// entropy canvas never triggers outer vertical page scrolling on mobile/touch.
class _EagerCanvasDragRecognizer extends OneSequenceGestureRecognizer {
  @override
  String get debugDescription => 'eager_canvas_drag';

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (!event.down) {
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}
}

class LatticeEntropyCanvas extends StatefulWidget {
  final void Function(EntropyStatus status) onEntropyUpdate;
  final bool isReady;
  final LocaleState localeState;

  const LatticeEntropyCanvas({
    super.key,
    required this.onEntropyUpdate,
    required this.isReady,
    required this.localeState,
  });

  @override
  State<LatticeEntropyCanvas> createState() => _LatticeEntropyCanvasState();
}

class _LatticeEntropyCanvasState extends State<LatticeEntropyCanvas>
    with SingleTickerProviderStateMixin {
  static const int _minFfiIntervalUs = 20000;
  static const int _idleFfiFallbackUs = 100000;
  static const double _minFfiDistPx = 4.0;

  final Stopwatch _stopwatch = Stopwatch()..start();
  late final AnimationController _ticker;

  final List<_TrailPoint> _points = [];
  final List<_SparkParticle> _sparks = [];
  final List<double> _deltaHistory = List.filled(50, 0.0, growable: true);

  Offset? _pointerPos;
  Offset? _lastFfiPos;
  int _lastPhysicsUs = 0;
  int _lastFfiPushUs = 0;
  double _lastBits = 0.0;
  double _currentDelta = 0.0;
  bool _isLowEntropyMotion = false;
  int _eventCount = 0;

  @override
  void initState() {
    super.initState();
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
    final dtSec = _lastPhysicsUs == 0
        ? (1.0 / 60.0)
        : ((now - _lastPhysicsUs) / 1000000.0).clamp(0.0, 0.05);
    _lastPhysicsUs = now;
    final frameScale = dtSec * 60.0;

    // Decay trail points (600ms)
    _points.removeWhere((p) => (now - p.timestampUs) > 600000);

    // Update spark particles using real elapsed dt so 60Hz and 120Hz+ match pacing
    final drag = pow(0.92, frameScale).toDouble();
    for (int i = _sparks.length - 1; i >= 0; i--) {
      final s = _sparks[i];
      s.life -= 0.04 * frameScale;
      s.x += s.vx * frameScale;
      s.y += s.vy * frameScale;
      s.vx *= drag;
      s.vy *= drag;
      if (s.life <= 0) {
        _sparks.removeAt(i);
      }
    }

    if (mounted) setState(() {});
  }

  void _handlePointerEvent(PointerEvent event) {
    final pos = event.localPosition;
    final now = _stopwatch.elapsedMicroseconds;
    _pointerPos = pos;

    // Calculate velocity for spark emission on sharp turns
    if (_points.length >= 2) {
      final prev = _points.last.position;
      final dist = (pos - prev).distance;
      if (dist > 18) {
        // Emit subtle particles
        final angle = (pos - prev).direction;
        final rnd = Random();
        for (int i = 0; i < 2; i++) {
          final pAngle = angle + (rnd.nextDouble() - 0.5) * 1.5;
          final speed = rnd.nextDouble() * 3 + 1;
          _sparks.add(_SparkParticle(
            x: pos.dx,
            y: pos.dy,
            vx: cos(pAngle) * speed,
            vy: sin(pAngle) * speed,
            life: 1.0,
            radius: rnd.nextDouble() * 2 + 1.2,
          ));
        }
      }
    }

    _points.add(_TrailPoint(position: pos, timestampUs: now));

    final elapsedSinceFfi = now - _lastFfiPushUs;
    final distSinceFfi = _lastFfiPos == null ? double.infinity : (pos - _lastFfiPos!).distance;
    final shouldPushFfi = event is PointerDownEvent ||
        _lastFfiPushUs == 0 ||
        (elapsedSinceFfi >= _minFfiIntervalUs &&
            (distSinceFfi >= _minFfiDistPx || elapsedSinceFfi >= _idleFfiFallbackUs));
    if (!shouldPushFfi) {
      return;
    }

    _lastFfiPushUs = now;
    _lastFfiPos = pos;

    final pressure = event.pressure.clamp(0.0, 1.0);
    try {
      final status = pushPhysicalEvent(
        x: pos.dx,
        y: pos.dy,
        timestampUs: BigInt.from(now),
        pressure: pressure,
        gyroX: 0.0,
        gyroY: 0.0,
        gyroZ: 0.0,
      );

      _eventCount++;
      if (status.accumulatedBits < _lastBits) {
        _lastBits = 0.0;
      }
      final delta = status.accumulatedBits - _lastBits;
      _lastBits = status.accumulatedBits;

      double moveDist = 0.0;
      if (_points.length >= 2) {
        moveDist = (pos - _points[_points.length - 2].position).distance;
      }

      if (delta > 0.0001) {
        _currentDelta = delta;
      } else if (moveDist > 1.0) {
        // Pointer is actively moving even if entropy pool reached target threshold
        _currentDelta = ((moveDist / 12.0).clamp(0.05, 0.95));
      } else {
        _currentDelta = 0.0;
      }

      if (_deltaHistory.length >= 50) _deltaHistory.removeAt(0);
      _deltaHistory.add(_currentDelta);

      // Warning when delta bits is very low (<0.012) over consecutive scored events
      if (_eventCount % 4 == 0) {
        final recentAvg = _deltaHistory.sublist(max(0, _deltaHistory.length - 12)).reduce((a, b) => a + b) / 12;
        _isLowEntropyMotion = recentAvg < 0.012 && !widget.isReady;
      }

      widget.onEntropyUpdate(status);
    } catch (_) {
      // Ignored if session is reset or uninitialized
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = widget.localeState;

    final Color statusColor = widget.isReady
        ? colorScheme.tertiary
        : _isLowEntropyMotion
            ? colorScheme.error
            : colorScheme.primary;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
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
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              gestures: <Type, GestureRecognizerFactory>{
                _EagerCanvasDragRecognizer:
                    GestureRecognizerFactoryWithHandlers<_EagerCanvasDragRecognizer>(
                  () => _EagerCanvasDragRecognizer(),
                  (_) {},
                ),
              },
              child: Stack(
              fit: StackFit.expand,
              children: [
                // 1. M3 Lattice Gravitational Canvas
                CustomPaint(
                  painter: _M3LatticeCanvasPainter(
                    pointerPos: _pointerPos,
                    points: List.of(_points),
                    sparks: List.of(_sparks),
                    colorScheme: colorScheme,
                    isWarning: _isLowEntropyMotion,
                    isReady: widget.isReady,
                    nowUs: _stopwatch.elapsedMicroseconds,
                  ),
                ),

                // 2. Top-Left Status Indicator Badge
                Positioned(
                  top: 16,
                  left: 20,
                  right: 20,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: statusColor.withValues(alpha: 0.35),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              widget.isReady
                                  ? (l10n.isZh ? '物理熵饱和就绪 (≥ 512 比特)' : 'ENTROPY SATURATED (≥ 512 BITS)')
                                  : _isLowEntropyMotion
                                      ? (l10n.isZh ? '⚠ 机械匀速轨迹惩罚中 (请做变速曲线)' : '⚠ LINEAR MOTION DETECTED')
                                      : (l10n.isZh ? '物理格基微秒采样' : 'LATTICE CONTINUOUS SAMPLING'),
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // 3. Bottom Embedded Rate Sparkline & Status HUD
                Positioned(
                  bottom: 16,
                  left: 20,
                  right: 20,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      // Rate Sparkline
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainer.withValues(alpha: 0.8),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 80,
                              height: 22,
                              child: CustomPaint(
                                painter: _SparklinePainter(
                                  data: _deltaHistory,
                                  color: statusColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '+${_currentDelta.toStringAsFixed(2)} b/e',
                              style: M3Theme.mono(
                                context,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: statusColor,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Hint Text
                      Text(
                        l10n.nonLinearTip,
                        style: TextStyle(
                          color: colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),

                // 4. Idle Guide
                if (_points.isEmpty && !widget.isReady)
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.touch_app_rounded,
                          size: 36,
                          color: colorScheme.primary.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          l10n.swipeCanvasGuidance,
                          style: TextStyle(
                            color: colorScheme.onSurface,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.canvasSubGuidance,
                          style: TextStyle(
                            color: colorScheme.onSurfaceVariant,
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
      ),
    );
  }
}

class _TrailPoint {
  final Offset position;
  final int timestampUs;
  _TrailPoint({required this.position, required this.timestampUs});
}

class _SparkParticle {
  double x;
  double y;
  double vx;
  double vy;
  double life;
  double radius;
  _SparkParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.life,
    required this.radius,
  });
}

class _M3LatticeCanvasPainter extends CustomPainter {
  final Offset? pointerPos;
  final List<_TrailPoint> points;
  final List<_SparkParticle> sparks;
  final ColorScheme colorScheme;
  final bool isWarning;
  final bool isReady;
  final int nowUs;

  _M3LatticeCanvasPainter({
    required this.pointerPos,
    required this.points,
    required this.sparks,
    required this.colorScheme,
    required this.isWarning,
    required this.isReady,
    required this.nowUs,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double spacing = 28.0;
    const double maxDist = 120.0;

    final dotBaseColor = colorScheme.outlineVariant.withValues(alpha: 0.35);
    final dotActiveColor = isWarning
        ? colorScheme.error
        : isReady
            ? colorScheme.tertiary
            : colorScheme.primary;

    final dotPaint = Paint()..style = PaintingStyle.fill;

    // 1. Draw 28px Lattice Grid with Gravitational Displacement
    final cols = (size.width / spacing).ceil() + 1;
    final rows = (size.height / spacing).ceil() + 1;

    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        final origin = Offset(c * spacing, r * spacing);
        Offset renderPos = origin;
        Color dotColor = dotBaseColor;
        double radius = 1.6;

        if (pointerPos != null) {
          final dist = (origin - pointerPos!).distance;
          if (dist < maxDist) {
            final factor = (1.0 - (dist / maxDist));
            final displacement = factor * factor * 16.0;
            final angle = (origin - pointerPos!).direction;

            renderPos = Offset(
              origin.dx + cos(angle) * displacement,
              origin.dy + sin(angle) * displacement,
            );

            dotColor = Color.lerp(dotBaseColor, dotActiveColor, factor)!;
            radius = 1.6 + factor * 2.2;
          }
        }

        dotPaint.color = dotColor;
        canvas.drawCircle(renderPos, radius, dotPaint);
      }
    }

    // 2. Draw Smooth Spline Fluid Ribbon
    if (points.length >= 2) {
      final trailColor = isWarning
          ? colorScheme.error
          : isReady
              ? colorScheme.tertiary
              : colorScheme.primary;

      for (int i = 0; i < points.length - 1; i++) {
        final p0 = points[i];
        final p1 = points[i + 1];
        final age = (nowUs - p0.timestampUs).clamp(0, 600000);
        final life = (1.0 - (age / 600000)).clamp(0.0, 1.0);

        final strokePaint = Paint()
          ..color = trailColor.withValues(alpha: 0.7 * life)
          ..strokeWidth = 3.0 * life + 1.0
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke;

        canvas.drawLine(p0.position, p1.position, strokePaint);
      }
    }

    // 3. Draw Spark Particles
    for (final s in sparks) {
      final sparkColor = isWarning ? colorScheme.error : colorScheme.primary;
      final sparkPaint = Paint()
        ..color = sparkColor.withValues(alpha: s.life.clamp(0.0, 1.0))
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(s.x, s.y), s.radius * s.life, sparkPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _M3LatticeCanvasPainter oldDelegate) => true;
}

class _SparklinePainter extends CustomPainter {
  final List<double> data;
  final Color color;

  _SparklinePainter({required this.data, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;

    final maxVal = max(0.08, data.reduce(max));
    final path = Path();
    final fillPath = Path();

    final stepX = size.width / (data.length - 1);

    for (int i = 0; i < data.length; i++) {
      final normY = (data[i] / maxVal).clamp(0.0, 1.0);
      final x = i * stepX;
      final y = size.height - (normY * size.height * 0.85) - 2;

      if (i == 0) {
        path.moveTo(x, y);
        fillPath.moveTo(x, size.height);
        fillPath.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }

    fillPath.lineTo(size.width, size.height);
    fillPath.close();

    final fillPaint = Paint()
      ..color = color.withValues(alpha: 0.15)
      ..style = PaintingStyle.fill;
    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, linePaint);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) => true;
}
