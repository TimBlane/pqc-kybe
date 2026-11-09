import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/m3_theme.dart';

class HolographicKeycard extends StatelessWidget {
  final IdentityState identityState;
  final LocaleState localeState;
  final VoidCallback? onLock;
  final VoidCallback? onLoadKeystore;

  const HolographicKeycard({
    super.key,
    required this.identityState,
    required this.localeState,
    this.onLock,
    this.onLoadKeystore,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = localeState;
    final hasId = identityState.hasIdentity;
    final fp = identityState.fullFingerprint;

    return Card(
      color: hasId ? colorScheme.tertiaryContainer : colorScheme.surfaceContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Avatar + Title + Status Badge
            Row(
              children: [
                _buildIdenticon(context, fp, hasId),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.cardTitle,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: hasId
                              ? colorScheme.onTertiaryContainer
                              : colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasId ? l10n.activeEnclaveSession : l10n.noIdentityMountedCard,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: hasId
                              ? colorScheme.onTertiaryContainer.withValues(alpha: 0.8)
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: hasId ? colorScheme.tertiary : colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    hasId ? l10n.sealedRam : l10n.idleStatus,
                    style: TextStyle(
                      color: hasId ? colorScheme.onTertiary : colorScheme.onSurfaceVariant,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // M3 Badges & Spec Chips
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _buildChip(context, 'ML-KEM-1024', hasId),
                _buildChip(context, 'X25519', hasId),
                _buildChip(context, '1600B PK', hasId),
              ],
            ),

            const SizedBox(height: 14),

            // Keystore Path
            Row(
              children: [
                Icon(
                  Icons.folder_outlined,
                  size: 16,
                  color: hasId
                      ? colorScheme.onTertiaryContainer.withValues(alpha: 0.7)
                      : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hasId
                        ? '${l10n.keystoreStorage}: ${identityState.keystorePath ?? "RAM"}'
                        : '${l10n.keystoreStorage}: ---',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: hasId
                          ? colorScheme.onTertiaryContainer.withValues(alpha: 0.85)
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 14),

            // Segmented Fingerprint Box
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: hasId
                    ? colorScheme.surface.withValues(alpha: 0.6)
                    : colorScheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.5),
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
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (hasId)
                        InkWell(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: fp));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(l10n.fpCopied)),
                            );
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            child: Row(
                              children: [
                                Icon(Icons.copy_rounded, size: 13, color: colorScheme.primary),
                                const SizedBox(width: 4),
                                Text(
                                  l10n.copy,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.primary,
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
                      ? _buildSegmentedFp(context, fp)
                      : Text(
                          '00000000 ........................................ 00000000',
                          style: M3Theme.mono(
                            context,
                            fontSize: 11,
                            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                          ),
                        ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Actions
            Row(
              children: [
                if (hasId) ...[
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(
                          text: IdentityState.bytesToHex(identityState.publicKeyBytes!),
                        ));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.fullPkHexCopied)),
                        );
                      },
                      icon: const Icon(Icons.key_rounded, size: 16),
                      label: Text(l10n.copy1600bPubKey),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: l10n.backupKeystore,
                    onPressed: () => _showBackupDialog(context),
                    icon: const Icon(Icons.archive_outlined, size: 18),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: l10n.lockIdentitySession,
                    onPressed: onLock ?? () => identityState.lockIdentity(),
                    icon: Icon(Icons.lock_rounded, color: colorScheme.error, size: 18),
                  ),
                ] else ...[
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: onLoadKeystore,
                      icon: const Icon(Icons.file_open_rounded, size: 16),
                      label: Text(l10n.unlockExistingKeystore),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChip(BuildContext context, String label, bool active) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: active
            ? colorScheme.surface.withValues(alpha: 0.5)
            : colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: active ? colorScheme.onTertiaryContainer : colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _buildIdenticon(BuildContext context, String fingerprintHex, bool active) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: active ? colorScheme.surface : colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: _M3IdenticonPainter(
          fingerprintHex: fingerprintHex,
          active: active,
          colorScheme: colorScheme,
        ),
      ),
    );
  }

  Widget _buildSegmentedFp(BuildContext context, String hex) {
    final colorScheme = Theme.of(context).colorScheme;
    if (hex.length < 16) {
      return Text(hex, style: M3Theme.mono(context, fontSize: 11));
    }

    final prefix = hex.substring(0, 8);
    final middle = hex.length > 16 ? hex.substring(8, hex.length - 8) : '';
    final suffix = hex.substring(hex.length - 8);

    return RichText(
      text: TextSpan(
        style: M3Theme.mono(context, fontSize: 11),
        children: [
          TextSpan(
            text: prefix,
            style: TextStyle(
              color: colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
          TextSpan(
            text: middle.isNotEmpty ? ' $middle ' : ' ',
            style: TextStyle(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.normal,
            ),
          ),
          TextSpan(
            text: suffix,
            style: TextStyle(
              color: colorScheme.tertiary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  void _showBackupDialog(BuildContext context) {
    final l10n = localeState;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final srcPath = identityState.keystorePath;

    if (srcPath == null || !File(srcPath).existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.sourceKeystoreNotFound)),
      );
      return;
    }

    final now = DateTime.now();
    String pad2(int n) => n.toString().padLeft(2, '0');
    final stamp = '${now.year}${pad2(now.month)}${pad2(now.day)}_${pad2(now.hour)}${pad2(now.minute)}';
    final baseName = srcPath.endsWith('.kybe')
        ? srcPath.substring(0, srcPath.length - 5)
        : srcPath;
    final defaultBackup = '${baseName}_backup_$stamp.kybe';

    final controller = TextEditingController(text: defaultBackup);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colorScheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Row(
          children: [
            Icon(Icons.archive_outlined, color: colorScheme.primary),
            const SizedBox(width: 10),
            Text(
              l10n.backupDialogTitle,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${l10n.savedKeystore} $srcPath',
              style: M3Theme.mono(context, fontSize: 11, color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              decoration: InputDecoration(
                labelText: l10n.backupTargetLocation,
                prefixIcon: const Icon(Icons.drive_file_move_outlined, size: 18),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancel),
          ),
          FilledButton.icon(
            onPressed: () {
              final target = controller.text.trim();
              if (target.isEmpty) return;
              try {
                final targetFile = File(target);
                if (targetFile.parent.path.isNotEmpty && !targetFile.parent.existsSync()) {
                  targetFile.parent.createSync(recursive: true);
                }
                File(srcPath).copySync(target);
                identityState.addKnownKeystore(target);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('${l10n.backupSuccessToast} $target')),
                );
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Backup failed: $e')),
                );
              }
            },
            icon: const Icon(Icons.save_as_rounded, size: 16),
            label: Text(l10n.createBackup),
          ),
        ],
      ),
    );
  }
}

class _M3IdenticonPainter extends CustomPainter {
  final String fingerprintHex;
  final bool active;
  final ColorScheme colorScheme;

  _M3IdenticonPainter({
    required this.fingerprintHex,
    required this.active,
    required this.colorScheme,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (!active || fingerprintHex.isEmpty) {
      final p = Paint()
        ..color = colorScheme.outlineVariant.withValues(alpha: 0.3)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(size.width / 2, size.height / 2), size.width * 0.3, p);
      return;
    }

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

    int byteIdx = 0;
    for (int r = 0; r < gridSize; r++) {
      for (int c = 0; c <= 2; c++) {
        final b = bytes[byteIdx % bytes.length];
        byteIdx++;
        final isFilled = (b % 2) == 1;

        if (isFilled) {
          final isCenter = (c == 2);
          final color = isCenter ? colorScheme.tertiary : colorScheme.primary;
          final fillPaint = Paint()
            ..color = color.withValues(alpha: 0.85)
            ..style = PaintingStyle.fill;

          final rect1 = Rect.fromLTWH(c * cellW + 1, r * cellH + 1, cellW - 2, cellH - 2);
          canvas.drawRRect(RRect.fromRectAndRadius(rect1, const Radius.circular(3)), fillPaint);

          if (c < 2) {
            final mirrorCol = 4 - c;
            final rect2 = Rect.fromLTWH(mirrorCol * cellW + 1, r * cellH + 1, cellW - 2, cellH - 2);
            canvas.drawRRect(RRect.fromRectAndRadius(rect2, const Radius.circular(3)), fillPaint);
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _M3IdenticonPainter oldDelegate) {
    return oldDelegate.fingerprintHex != fingerprintHex || oldDelegate.active != active;
  }
}
