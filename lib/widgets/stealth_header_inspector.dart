import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/m3_theme.dart';

class StealthHeaderInspector extends StatelessWidget {
  final List<int>? headerBytes;
  final String? title;
  final LocaleState localeState;

  const StealthHeaderInspector({
    super.key,
    this.headerBytes,
    this.title,
    required this.localeState,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = localeState;

    final hasData = headerBytes != null && headerBytes!.isNotEmpty;
    final bytes32 = hasData
        ? (headerBytes!.length >= 32
            ? headerBytes!.sublist(0, 32)
            : List<int>.generate(32, (i) => i < headerBytes!.length ? headerBytes![i] : 0))
        : null;

    final entropy = bytes32 != null ? _calculateByteShannonEntropy(bytes32) : 0.0;
    final isHighEntropy = entropy >= 7.80;

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Row: Title & Badge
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
                          Icons.grain_rounded,
                          size: 18,
                          color: hasData ? colorScheme.primary : colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          title ?? l10n.inspectorTitle,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: hasData ? colorScheme.secondaryContainer : colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        hasData ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                        size: 12,
                        color: hasData ? colorScheme.onSecondaryContainer : colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        hasData ? l10n.zeroMagicBytes : l10n.awaitingCiphertext,
                        style: TextStyle(
                          color: hasData ? colorScheme.onSecondaryContainer : colorScheme.onSurfaceVariant,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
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
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.4)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: List.generate(32, (i) {
                  final val = bytes32 != null ? bytes32[i] : 0;
                  final norm = hasData ? (val / 255.0).clamp(0.08, 1.0) : 0.08;
                  final barColor = hasData
                      ? Color.lerp(colorScheme.primary, colorScheme.tertiary, val / 255.0)!
                      : colorScheme.outlineVariant.withValues(alpha: 0.3);

                  return Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      height: 36 * norm,
                      decoration: BoxDecoration(
                        color: barColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  );
                }),
              ),
            ),

            const SizedBox(height: 10),

            // Shannon Entropy & Format Info
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: l10n.shannonEntropyLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        TextSpan(
                          text: hasData ? '${entropy.toStringAsFixed(2)}/8.0' : '--/8.0',
                          style: M3Theme.mono(
                            context,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: hasData
                                ? (isHighEntropy ? colorScheme.primary : colorScheme.error)
                                : colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (hasData)
                          TextSpan(
                            text: ' ${isHighEntropy ? l10n.uniformWhiteNoise : l10n.suboptimal}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: isHighEntropy ? colorScheme.primary : colorScheme.error,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    l10n.formatBlinded,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),

            if (hasData && bytes32 != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SelectableText(
                  _formatHex32(bytes32),
                  style: M3Theme.mono(
                    context,
                    fontSize: 11,
                    color: colorScheme.onSurface,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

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
