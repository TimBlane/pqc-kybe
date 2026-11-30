import 'package:flutter/material.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/m3_theme.dart';

class HexMatrixDisplay extends StatefulWidget {
  final String visualDigestHex;
  final double accumulatedBits;
  final double progress;
  final bool isReady;
  final LocaleState localeState;

  const HexMatrixDisplay({
    super.key,
    required this.visualDigestHex,
    required this.accumulatedBits,
    required this.progress,
    required this.isReady,
    required this.localeState,
  });

  @override
  State<HexMatrixDisplay> createState() => _HexMatrixDisplayState();
}

class _HexMatrixDisplayState extends State<HexMatrixDisplay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  final List<double> _pulseIntensities = List.filled(32, 0.0);
  String _lastHex = '';

  @override
  void initState() {
    super.initState();
    _lastHex = widget.visualDigestHex;
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    )..addListener(_decayPulses);
  }

  @override
  void didUpdateWidget(covariant HexMatrixDisplay oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.visualDigestHex != _lastHex) {
      _detectDiffAndPulse(widget.visualDigestHex, _lastHex);
      _lastHex = widget.visualDigestHex;
      _pulseController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  void _decayPulses() {
    final t = 1.0 - _pulseController.value;
    for (int i = 0; i < 32; i++) {
      if (_pulseIntensities[i] > 0) {
        _pulseIntensities[i] = _pulseIntensities[i] * t;
      }
    }
    setState(() {});
  }

  void _detectDiffAndPulse(String newHex, String oldHex) {
    for (int i = 0; i < 32; i++) {
      final start = i * 2;
      final end = start + 2;
      final newByte = (start < newHex.length) ? newHex.substring(start, end) : '';
      final oldByte = (start < oldHex.length) ? oldHex.substring(start, end) : '';
      if (newByte != oldByte) {
        _pulseIntensities[i] = 1.0;
      }
    }
  }

  List<int> _parseBytes(String hex) {
    final clean = hex.replaceAll(RegExp(r'\s+'), '');
    final bytes = <int>[];
    for (int i = 0; i < 64; i += 2) {
      if (i + 1 < clean.length) {
        final val = int.tryParse(clean.substring(i, i + 2), radix: 16) ?? 0;
        bytes.add(val);
      } else {
        bytes.add(0);
      }
    }
    return bytes;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = widget.localeState;
    final bytes = _parseBytes(widget.visualDigestHex);

    return Card(
      color: colorScheme.surfaceContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Card Header: Title & Progress Chip
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.grid_view_rounded,
                          size: 20,
                          color: colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.hexMatrixTitle,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              l10n.hexMatrixSub,
                              style: theme.textTheme.bodySmall?.copyWith(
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
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: (widget.isReady ? colorScheme.tertiaryContainer : colorScheme.secondaryContainer),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${(widget.progress * 100).toStringAsFixed(1)}%',
                    style: M3Theme.mono(
                      context,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: widget.isReady
                          ? colorScheme.onTertiaryContainer
                          : colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // 4 Rows x 8 Columns Tonal Capsule Grid
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
              ),
              child: Column(
                children: List.generate(4, (rowIdx) {
                  final rowBytes = bytes.sublist(rowIdx * 8, (rowIdx + 1) * 8);
                  final offsetLabel =
                      '0x${(rowIdx * 8).toRadixString(16).padLeft(2, '0').toUpperCase()}';

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2.0),
                    child: Row(
                      children: [
                        // Row Offset
                        SizedBox(
                          width: 34,
                          child: Text(
                            offsetLabel,
                            style: M3Theme.mono(
                              context,
                              fontSize: 10,
                              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),

                        // 8 Capsule Cells
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: List.generate(8, (colIdx) {
                                final byteIdx = rowIdx * 8 + colIdx;
                                final byteVal = rowBytes[colIdx];
                                final pulse = _pulseIntensities[byteIdx];
                                final isHalf = colIdx == 4;

                                // M3 Tonal Diff Transition
                                final cellBg = Color.lerp(
                                  colorScheme.surfaceContainerHigh,
                                  colorScheme.primaryContainer,
                                  pulse,
                                )!;

                                final textColor = Color.lerp(
                                  colorScheme.onSurfaceVariant,
                                  colorScheme.onPrimaryContainer,
                                  pulse,
                                )!;

                                final hexStr =
                                    byteVal.toRadixString(16).padLeft(2, '0').toUpperCase();

                                return Row(
                                  children: [
                                    SizedBox(width: colIdx == 0 ? 0 : (isHalf ? 8 : 4)),
                                    AnimatedContainer(
                                      duration: const Duration(milliseconds: 150),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: cellBg,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        hexStr,
                                        style: M3Theme.mono(
                                          context,
                                          fontSize: 11,
                                          fontWeight: pulse > 0.1
                                              ? FontWeight.bold
                                              : FontWeight.w500,
                                          color: textColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              }),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ),

            const SizedBox(height: 12),

            // M3 Linear Progress Bar (10px height, 8px radius)
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: 10,
                child: LinearProgressIndicator(
                  value: widget.progress.clamp(0.0, 1.0),
                  backgroundColor: colorScheme.surfaceContainerHighest,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    widget.isReady ? colorScheme.tertiary : colorScheme.primary,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 8),

            // Tabular Readout Footer
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${l10n.accumulatedMinEntropy}: ${widget.accumulatedBits.clamp(0.0, 512.0).toStringAsFixed(1)} / 512.0 bits',
                    style: M3Theme.mono(
                      context,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: widget.isReady ? colorScheme.tertiary : colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      widget.isReady
                          ? (l10n.isZh ? '物理熵饱和就绪' : 'HARVEST SATURATED')
                          : (l10n.isZh ? '海绵吸收扩散中' : 'ABSORBING DIFFUSION'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: widget.isReady ? colorScheme.tertiary : colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
