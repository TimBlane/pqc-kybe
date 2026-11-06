import 'package:flutter/material.dart';
import 'package:pqc_kybe/theme/cyber_theme.dart';

class HexMatrixDisplay extends StatelessWidget {
  final String visualDigestHex;
  final double accumulatedBits;
  final double progress;
  final bool isReady;

  const HexMatrixDisplay({
    super.key,
    required this.visualDigestHex,
    required this.accumulatedBits,
    required this.progress,
    required this.isReady,
  });

  @override
  Widget build(BuildContext context) {
    // Split 64 hex chars into 32 byte pairs
    final cleanHex = visualDigestHex.padRight(64, '0').substring(0, 64);
    final bytes = <String>[];
    for (int i = 0; i < 64; i += 2) {
      bytes.add(cleanHex.substring(i, i + 2).toUpperCase());
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0C131D),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isReady
              ? CyberTheme.neonGreen.withValues(alpha: 0.6)
              : CyberTheme.borderDark,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: isReady ? CyberTheme.neonGreen : CyberTheme.neonCyan,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: (isReady
                                  ? CyberTheme.neonGreen
                                  : CyberTheme.neonCyan)
                              .withValues(alpha: 0.8),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'SHAKE256 SPONGE DIGEST (VERACRYPT MATRIX)',
                    style: TextStyle(
                      color: CyberTheme.textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
              Text(
                '${(progress * 100).toStringAsFixed(1)}%',
                style: TextStyle(
                  color: isReady ? CyberTheme.neonGreen : CyberTheme.neonCyan,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // 4 Rows x 8 Bytes Matrix
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF060A10),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF142032)),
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
                      // Offset prefix
                      Text(
                        '$offsetLabel: ',
                        style: const TextStyle(
                          color: CyberTheme.textMuted,
                          fontSize: 11,
                          fontFamily: 'monospace',
                        ),
                      ),
                      const SizedBox(width: 4),
                      // 8 bytes in row
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: List.generate(8, (colIdx) {
                            final byteVal = rowBytes[colIdx];
                            final isHalf = colIdx == 4;

                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isHalf) const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: (isReady
                                            ? CyberTheme.neonGreen
                                            : CyberTheme.neonCyan)
                                        .withValues(alpha: 0.06),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                  child: Text(
                                    byteVal,
                                    style: TextStyle(
                                      color: isReady
                                          ? CyberTheme.neonGreen
                                          : CyberTheme.neonCyan,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.5,
                                      fontFamily: 'monospace',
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

          // Linear Progress Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 6,
              child: LinearProgressIndicator(
                value: progress.clamp(0.0, 1.0),
                backgroundColor: const Color(0xFF142032),
                valueColor: AlwaysStoppedAnimation<Color>(
                  isReady ? CyberTheme.neonGreen : CyberTheme.neonCyan,
                ),
              ),
            ),
          ),

          const SizedBox(height: 8),

          // Entropy bits count info
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Conservative Min-Entropy: ${accumulatedBits.toStringAsFixed(1)} / 512.0 bits',
                style: const TextStyle(
                  color: CyberTheme.textSecondary,
                  fontSize: 11,
                  fontFamily: 'monospace',
                ),
              ),
              Text(
                isReady
                    ? 'READY TO FORGE IDENTITY'
                    : 'GATHERING PHYSICAL NOISE...',
                style: TextStyle(
                  color: isReady
                      ? CyberTheme.neonGreen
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
    );
  }
}
