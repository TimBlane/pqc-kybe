import 'package:flutter/material.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/cyber_theme.dart';
import 'package:pqc_kybe/widgets/precision_card.dart';

class HexMatrixDisplay extends StatefulWidget {
  final String visualDigestHex;
  final double accumulatedBits;
  final double progress;
  final bool isReady;
  final LocaleState? localeState;

  const HexMatrixDisplay({
    super.key,
    required this.visualDigestHex,
    required this.accumulatedBits,
    required this.progress,
    required this.isReady,
    this.localeState,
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
      duration: const Duration(milliseconds: 350),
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
    final l10n = widget.localeState ?? LocaleState();
    final bytes = _parseBytes(widget.visualDigestHex);
    final variant = widget.isReady
        ? PrecisionCardVariant.success
        : PrecisionCardVariant.normal;

    return PrecisionGlassCard(
      variant: variant,
      title: l10n.isZh
          ? 'SHAKE256 海绵状态扩散 (热力脉冲矩阵)'
          : 'SHAKE256 SPONGE DIFFUSION (HEATMAP MATRIX)',
      titleIcon: Icons.grid_view_rounded,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
            decoration: BoxDecoration(
              color: (widget.isReady ? CyberTheme.emeraldGreen : CyberTheme.neonCyan)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: (widget.isReady ? CyberTheme.emeraldGreen : CyberTheme.neonCyan)
                    .withValues(alpha: 0.4),
              ),
            ),
            child: Text(
              '${(widget.progress * 100).toStringAsFixed(1)}%',
              style: CyberTheme.mono(
                color: widget.isReady ? CyberTheme.emeraldGreen : CyberTheme.neonCyan,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 4 Rows x 8 Columns Heatmap Matrix Grid
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF04070D),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: CyberTheme.borderSubtle.withValues(alpha: 0.7)),
            ),
            child: Column(
              children: List.generate(4, (rowIdx) {
                final rowBytes = bytes.sublist(rowIdx * 8, (rowIdx + 1) * 8);
                final offsetLabel =
                    '0x${(rowIdx * 8).toRadixString(16).padLeft(2, '0').toUpperCase()}';

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2.5),
                  child: Row(
                    children: [
                      // Offset Label
                      Text(
                        '$offsetLabel  ',
                        style: CyberTheme.mono(
                          color: CyberTheme.textMuted.withValues(alpha: 0.6),
                          fontSize: 11,
                        ),
                      ),

                      // 8 Byte Cells in this row
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: List.generate(8, (colIdx) {
                            final byteIdx = rowIdx * 8 + colIdx;
                            final byteVal = rowBytes[colIdx];
                            final pulse = _pulseIntensities[byteIdx];
                            final isHalf = colIdx == 4;

                            // Pulse interpolation
                            final cellBg = Color.lerp(
                              const Color(0xFF090E17),
                              CyberTheme.neonCyan.withValues(alpha: 0.28),
                              pulse,
                            )!;

                            final cellBorder = Color.lerp(
                              const Color(0xFF141F30),
                              CyberTheme.neonCyan,
                              pulse,
                            )!;

                            final textColor = Color.lerp(
                              CyberTheme.textSecondary,
                              Colors.white,
                              pulse,
                            )!;

                            final hexStr =
                                byteVal.toRadixString(16).padLeft(2, '0').toUpperCase();

                            return Row(
                              children: [
                                if (isHalf) const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: cellBg,
                                    borderRadius: BorderRadius.circular(3),
                                    border: Border.all(color: cellBorder, width: 0.9),
                                    boxShadow: pulse > 0.05
                                        ? [
                                            BoxShadow(
                                              color: CyberTheme.neonCyan.withValues(
                                                alpha: 0.3 * pulse,
                                              ),
                                              blurRadius: 4,
                                              spreadRadius: 1,
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Text(
                                    hexStr,
                                    style: CyberTheme.mono(
                                      color: textColor,
                                      fontSize: 11,
                                      fontWeight: pulse > 0.1
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          }),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),

          const SizedBox(height: 12),

          // Linear Precision Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: SizedBox(
              height: 5,
              child: LinearProgressIndicator(
                value: widget.progress.clamp(0.0, 1.0),
                backgroundColor: const Color(0xFF101726),
                valueColor: AlwaysStoppedAnimation<Color>(
                  widget.isReady ? CyberTheme.emeraldGreen : CyberTheme.neonCyan,
                ),
              ),
            ),
          ),

          const SizedBox(height: 8),

          // Tabular Figures Readout Footer
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${l10n.isZh ? "保守物理最小熵" : "Conservative Min-Entropy"}: ${widget.accumulatedBits.toStringAsFixed(1)} / 512.0 bits',
                style: CyberTheme.mono(
                  color: CyberTheme.textSecondary,
                  fontSize: 11,
                ),
              ),
              Row(
                children: [
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: widget.isReady
                          ? CyberTheme.emeraldGreen
                          : CyberTheme.amberWarning,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    widget.isReady
                        ? (l10n.isZh ? '熵池饱和已就绪' : 'HARVEST SATURATED')
                        : (l10n.isZh ? '物理噪声扩散中' : 'DIFFUSING PHYSICAL NOISE'),
                    style: CyberTheme.mono(
                      color: widget.isReady
                          ? CyberTheme.emeraldGreen
                          : CyberTheme.amberWarning,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
