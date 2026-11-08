import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/cyber_theme.dart';
import 'package:pqc_kybe/widgets/precision_card.dart';

/// Hardware-grade Holographic Keycard representing an active or loaded
/// Post-Quantum Hybrid Identity (ML-KEM-1024 + X25519).
class HolographicKeycard extends StatelessWidget {
  final IdentityState identityState;
  final LocaleState? localeState;
  final VoidCallback? onLock;
  final VoidCallback? onLoadKeystore;

  const HolographicKeycard({
    super.key,
    required this.identityState,
    this.localeState,
    this.onLock,
    this.onLoadKeystore,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = localeState ?? LocaleState();
    final hasId = identityState.hasIdentity;
    final fp = identityState.fullFingerprint;

    return PrecisionGlassCard(
      variant: hasId ? PrecisionCardVariant.active : PrecisionCardVariant.normal,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Card Header: Brand, Chip Motif & Session Status
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // SIM/Smartcard Chip visual motif
                  _buildSmartCardChip(hasId),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.cardTitle,
                        style: const TextStyle(
                          color: CyberTheme.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasId ? l10n.activeEnclaveSession : l10n.noIdentityMountedCard,
                        style: TextStyle(
                          color: hasId ? CyberTheme.neonCyan : CyberTheme.textMuted,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              // Status Pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: hasId
                      ? CyberTheme.neonGreen.withValues(alpha: 0.12)
                      : CyberTheme.textMuted.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: hasId
                        ? CyberTheme.neonGreen.withValues(alpha: 0.4)
                        : CyberTheme.borderSubtle,
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: hasId ? CyberTheme.neonGreen : CyberTheme.textMuted,
                        shape: BoxShape.circle,
                        boxShadow: hasId
                            ? [
                                BoxShadow(
                                  color: CyberTheme.neonGreen.withValues(alpha: 0.6),
                                  blurRadius: 4,
                                ),
                              ]
                            : null,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      hasId ? l10n.sealedRam : l10n.idleStatus,
                      style: TextStyle(
                        color: hasId ? CyberTheme.neonGreen : CyberTheme.textMuted,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          // Middle Section: Deterministic Identicon + Key Info
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // 5x5 Deterministic Identicon Avatar
              _buildIdenticon(fp, hasId),
              const SizedBox(width: 16),

              // Algorithm Specs & Metadata
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Dual Algorithm Pills
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _buildAlgoBadge('ML-KEM-1024', CyberTheme.neonCyan),
                        _buildAlgoBadge('X25519', CyberTheme.quantumPurple),
                        _buildAlgoBadge('1600 BYTES', CyberTheme.neonGreen),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // Keystore Path
                    Text(
                      l10n.keystoreStorage,
                      style: TextStyle(
                        color: CyberTheme.textMuted.withValues(alpha: 0.7),
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasId ? (identityState.keystorePath ?? 'RAM Session') : '---',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: hasId ? CyberTheme.textSecondary : CyberTheme.textMuted,
                        fontSize: 11,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Segmented Color-Coded Fingerprint Display
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: CyberTheme.bgObsidian.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: hasId
                    ? CyberTheme.neonCyan.withValues(alpha: 0.25)
                    : CyberTheme.borderSubtle,
                width: 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      l10n.sha3FingerprintTitle,
                      style: TextStyle(
                        color: CyberTheme.textMuted.withValues(alpha: 0.8),
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    if (hasId)
                      InkWell(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: fp));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(l10n.fpCopied),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        },
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          child: Row(
                            children: [
                              const Icon(Icons.copy_rounded, size: 12, color: CyberTheme.neonCyan),
                              const SizedBox(width: 4),
                              Text(
                                l10n.copy,
                                style: const TextStyle(
                                  color: CyberTheme.neonCyan,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                hasId
                    ? _buildSegmentedFingerprint(fp)
                    : const Text(
                        '00000000 ........................................ 00000000',
                        style: TextStyle(
                          color: CyberTheme.textMuted,
                          fontSize: 11,
                          fontFamily: 'monospace',
                          letterSpacing: 0.5,
                        ),
                      ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Bottom Action Buttons
          Row(
            children: [
              if (hasId) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(
                        text: IdentityState.bytesToHex(identityState.publicKeyBytes!),
                      ));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.fullPkHexCopied),
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                    icon: const Icon(Icons.key_outlined, size: 14),
                    label: Text(l10n.copy1600bPubKey),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: CyberTheme.neonCyan,
                      side: BorderSide(color: CyberTheme.neonCyan.withValues(alpha: 0.3)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      textStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: l10n.lockIdentitySession,
                  onPressed: onLock ?? () => identityState.lockIdentity(),
                  icon: const Icon(Icons.lock_rounded, size: 16, color: CyberTheme.cyberRed),
                  style: IconButton.styleFrom(
                    backgroundColor: CyberTheme.cyberRed.withValues(alpha: 0.1),
                    side: BorderSide(color: CyberTheme.cyberRed.withValues(alpha: 0.3)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                ),
              ] else ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onLoadKeystore,
                    icon: const Icon(Icons.file_open_outlined, size: 14),
                    label: Text(l10n.unlockExistingKeystore),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: CyberTheme.textPrimary,
                      side: const BorderSide(color: CyberTheme.borderSubtle),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      textStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSmartCardChip(bool active) {
    return Container(
      width: 32,
      height: 24,
      decoration: BoxDecoration(
        color: active
            ? const Color(0xFFD4AF37).withValues(alpha: 0.2)
            : const Color(0xFF334155).withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: active ? const Color(0xFFF59E0B) : const Color(0xFF64748B),
          width: 1,
        ),
      ),
      child: Stack(
        children: [
          Center(
            child: Container(
              width: 14,
              height: 10,
              decoration: BoxDecoration(
                border: Border.all(
                  color: active
                      ? const Color(0xFFF59E0B).withValues(alpha: 0.6)
                      : const Color(0xFF64748B).withValues(alpha: 0.6),
                  width: 0.8,
                ),
              ),
            ),
          ),
          Positioned(
            left: 15,
            top: 0,
            bottom: 0,
            width: 1,
            child: Container(
              color: active
                  ? const Color(0xFFF59E0B).withValues(alpha: 0.5)
                  : const Color(0xFF64748B).withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIdenticon(String fingerprintHex, bool active) {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: CyberTheme.bgObsidian,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: active
              ? CyberTheme.neonCyan.withValues(alpha: 0.4)
              : CyberTheme.borderSubtle,
          width: 1,
        ),
        boxShadow: active
            ? [
                BoxShadow(
                  color: CyberTheme.neonCyan.withValues(alpha: 0.15),
                  blurRadius: 8,
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: _IdenticonPainter(fingerprintHex: fingerprintHex, active: active),
      ),
    );
  }

  Widget _buildSegmentedFingerprint(String hex) {
    if (hex.length < 16) {
      return Text(
        hex,
        style: const TextStyle(
          color: CyberTheme.neonCyan,
          fontSize: 11,
          fontFamily: 'monospace',
        ),
      );
    }

    final prefix = hex.substring(0, 8);
    final middle = hex.length > 16 ? hex.substring(8, hex.length - 8) : '';
    final suffix = hex.substring(hex.length - 8);

    return RichText(
      text: TextSpan(
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 11,
          letterSpacing: 0.6,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
        children: [
          TextSpan(
            text: prefix,
            style: const TextStyle(
              color: CyberTheme.neonCyan,
              fontWeight: FontWeight.bold,
            ),
          ),
          TextSpan(
            text: middle.isNotEmpty ? ' $middle ' : ' ',
            style: const TextStyle(
              color: Color(0xFF94A3B8),
              fontWeight: FontWeight.w500,
            ),
          ),
          TextSpan(
            text: suffix,
            style: const TextStyle(
              color: CyberTheme.quantumPurple,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlgoBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: color.withValues(alpha: 0.4), width: 0.8),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
          fontFamily: 'monospace',
        ),
      ),
    );
  }
}

/// CustomPainter generating a 5x5 symmetric geometric Identicon derived from
/// the public key SHA3-256 fingerprint.
class _IdenticonPainter extends CustomPainter {
  final String fingerprintHex;
  final bool active;

  _IdenticonPainter({required this.fingerprintHex, required this.active});

  @override
  void paint(Canvas canvas, Size size) {
    if (!active || fingerprintHex.isEmpty) {
      // Draw subtle placeholder grid
      final p = Paint()
        ..color = const Color(0xFF1E293B)
        ..style = PaintingStyle.fill;
      const gridSize = 5;
      final cellW = size.width / gridSize;
      final cellH = size.height / gridSize;
      for (int r = 0; r < gridSize; r++) {
        for (int c = 0; c < gridSize; c++) {
          if ((r + c) % 2 == 0) {
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(c * cellW + 1, r * cellH + 1, cellW - 2, cellH - 2),
                const Radius.circular(2),
              ),
              p,
            );
          }
        }
      }
      return;
    }

    // Convert hex to bytes
    final clean = fingerprintHex.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
    final bytes = <int>[];
    for (int i = 0; i + 1 < clean.length; i += 2) {
      final b = int.tryParse(clean.substring(i, i + 2), radix: 16);
      if (b != null) bytes.add(b);
    }
    if (bytes.length < 15) return;

    const gridSize = 5;
    final cellW = size.width / gridSize;
    final cellH = size.height / gridSize;

    // Symmetric 5x5:
    // Columns: 0, 1, 2, 3 (mirrors 1), 4 (mirrors 0).
    // Unique cells: 3 columns x 5 rows = 15 cells.
    int byteIdx = 0;
    for (int r = 0; r < gridSize; r++) {
      for (int c = 0; c <= 2; c++) {
        final b = bytes[byteIdx % bytes.length];
        byteIdx++;
        final isFilled = (b % 2) == 1;

        if (isFilled) {
          final isCenter = (c == 2);
          final color = isCenter
              ? CyberTheme.quantumPurple
              : Color.lerp(CyberTheme.neonCyan, const Color(0xFF00B4D8), r / 4.0)!;

          final fillPaint = Paint()
            ..color = color.withValues(alpha: 0.9)
            ..style = PaintingStyle.fill;

          // Draw column c
          final rect1 = Rect.fromLTWH(
            c * cellW + 1.2,
            r * cellH + 1.2,
            cellW - 2.4,
            cellH - 2.4,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect1, const Radius.circular(2)),
            fillPaint,
          );

          // Mirror to opposite column if not center
          if (c < 2) {
            final mirrorCol = 4 - c;
            final rect2 = Rect.fromLTWH(
              mirrorCol * cellW + 1.2,
              r * cellH + 1.2,
              cellW - 2.4,
              cellH - 2.4,
            );
            canvas.drawRRect(
              RRect.fromRectAndRadius(rect2, const Radius.circular(2)),
              fillPaint,
            );
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _IdenticonPainter oldDelegate) {
    return oldDelegate.fingerprintHex != fingerprintHex || oldDelegate.active != active;
  }
}
