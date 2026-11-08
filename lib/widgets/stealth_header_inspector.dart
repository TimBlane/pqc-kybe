import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/cyber_theme.dart';
import 'package:pqc_kybe/widgets/precision_card.dart';

/// Visual inspector for the 32-byte blinded header (Salt / Nonce) of a
/// PQC-Kybe stealth container. Displays a 32-bar uniformity spectrum,
/// calculated Shannon entropy, and VeraCrypt-grade anti-fingerprinting indicators.
class StealthHeaderInspector extends StatelessWidget {
  final List<int>? headerBytes;
  final String? title;
  final LocaleState? localeState;

  const StealthHeaderInspector({
    super.key,
    this.headerBytes,
    this.title,
    this.localeState,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = localeState ?? LocaleState();
    // If bytes are provided, use first 32 bytes; otherwise generate a subtle idle state.
    final hasData = headerBytes != null && headerBytes!.isNotEmpty;
    final bytes32 = hasData
        ? (headerBytes!.length >= 32
            ? headerBytes!.sublist(0, 32)
            : List<int>.generate(32, (i) => i < headerBytes!.length ? headerBytes![i] : 0))
        : null;

    final entropy = bytes32 != null ? _calculateByteShannonEntropy(bytes32) : 0.0;
    final isHighEntropy = entropy >= 7.80;

    return PrecisionGlassCard(
      variant: hasData
          ? (isHighEntropy ? PrecisionCardVariant.success : PrecisionCardVariant.normal)
          : PrecisionCardVariant.normal,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.grain_rounded,
                    size: 16,
                    color: hasData ? CyberTheme.neonCyan : CyberTheme.textMuted,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    title ?? l10n.inspectorTitle,
                    style: const TextStyle(
                      color: CyberTheme.textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),

              // Anti-fingerprinting Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: hasData
                      ? CyberTheme.neonGreen.withValues(alpha: 0.1)
                      : CyberTheme.textMuted.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: hasData
                        ? CyberTheme.neonGreen.withValues(alpha: 0.4)
                        : CyberTheme.borderSubtle,
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      hasData ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                      size: 10,
                      color: hasData ? CyberTheme.neonGreen : CyberTheme.textMuted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      hasData ? l10n.zeroMagicBytes : l10n.awaitingCiphertext,
                      style: TextStyle(
                        color: hasData ? CyberTheme.neonGreen : CyberTheme.textMuted,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // 32-Bar Uniformity Spectrum Visualizer
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: CyberTheme.bgObsidian,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: CyberTheme.borderSubtle),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(32, (i) {
                final val = bytes32 != null ? bytes32[i] : 0;
                final norm = hasData ? (val / 255.0).clamp(0.08, 1.0) : 0.08;
                final barColor = hasData
                    ? Color.lerp(CyberTheme.neonCyan, CyberTheme.quantumPurple, val / 255.0)!
                    : CyberTheme.textMuted.withValues(alpha: 0.3);

                return Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    height: 38 * norm,
                    decoration: BoxDecoration(
                      color: barColor,
                      borderRadius: BorderRadius.circular(1),
                      boxShadow: hasData
                          ? [
                              BoxShadow(
                                color: barColor.withValues(alpha: 0.3),
                                blurRadius: 2,
                              ),
                            ]
                          : null,
                    ),
                  ),
                );
              }),
            ),
          ),

          const SizedBox(height: 10),

          // Metrics: Shannon Entropy & Hex Breakdown
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Shannon Entropy Score
              Row(
                children: [
                  Text(
                    l10n.shannonEntropyLabel,
                    style: TextStyle(
                      color: CyberTheme.textMuted.withValues(alpha: 0.8),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                  Text(
                    hasData
                        ? '${entropy.toStringAsFixed(3)} / 8.000 bits/byte'
                        : '-- / 8.000 bits/byte',
                    style: TextStyle(
                      color: hasData
                          ? (isHighEntropy ? CyberTheme.neonGreen : CyberTheme.amberWarning)
                          : CyberTheme.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (hasData) ...[
                    const SizedBox(width: 6),
                    Text(
                      isHighEntropy ? l10n.uniformWhiteNoise : l10n.suboptimal,
                      style: TextStyle(
                        color: isHighEntropy
                            ? CyberTheme.neonGreen.withValues(alpha: 0.8)
                            : CyberTheme.amberWarning,
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),

              // Format Spec
              Text(
                l10n.formatBlinded,
                style: TextStyle(
                  color: CyberTheme.textMuted.withValues(alpha: 0.7),
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),

          if (hasData && bytes32 != null) ...[
            const SizedBox(height: 8),
            // Formatted 32-Byte Hex readout
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF070B12),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: CyberTheme.borderSubtle),
              ),
              child: SelectableText(
                _formatHex32(bytes32),
                style: const TextStyle(
                  color: CyberTheme.neonCyan,
                  fontSize: 10,
                  fontFamily: 'monospace',
                  letterSpacing: 0.8,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Calculates the empirical bit-level Shannon entropy of the 32 bytes
  /// normalized to an 8-bit scale (0.0 .. 8.0 bits/byte).
  static double _calculateByteShannonEntropy(List<int> bytes) {
    if (bytes.isEmpty) return 0.0;

    int onesCount = 0;
    final totalBits = bytes.length * 8;
    for (final b in bytes) {
      for (int i = 0; i < 8; i++) {
        if (((b >> i) & 1) == 1) onesCount++;
      }
    }
    final zerosCount = totalBits - onesCount;

    final p0 = zerosCount / totalBits;
    final p1 = onesCount / totalBits;

    double bitEntropy = 0.0;
    if (p0 > 0) bitEntropy -= p0 * (math.log(p0) / math.ln2);
    if (p1 > 0) bitEntropy -= p1 * (math.log(p1) / math.ln2);

    return bitEntropy * 8.0;
  }

  static String _formatHex32(List<int> bytes) {
    final hexParts = <String>[];
    for (int i = 0; i < bytes.length; i++) {
      hexParts.add(bytes[i].toRadixString(16).padLeft(2, '0'));
    }
    final chunks = <String>[];
    for (int i = 0; i < hexParts.length; i += 4) {
      final end = math.min(i + 4, hexParts.length);
      chunks.add(hexParts.sublist(i, end).join(' '));
    }
    return chunks.join('   ');
  }
}
