import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:pqc_kybe/src/rust/api/pqc_api.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/cyber_theme.dart';
import 'package:pqc_kybe/widgets/hex_matrix_display.dart';
import 'package:pqc_kybe/widgets/lattice_canvas.dart';
import 'package:pqc_kybe/widgets/precision_card.dart';

class EntropyForgeScreen extends StatefulWidget {
  final IdentityState identityState;
  final LocaleState localeState;

  const EntropyForgeScreen({
    super.key,
    required this.identityState,
    required this.localeState,
  });

  @override
  State<EntropyForgeScreen> createState() => _EntropyForgeScreenState();
}

class _EntropyForgeScreenState extends State<EntropyForgeScreen> {
  EntropyStatus _status = const EntropyStatus(
    progress: 0.0,
    accumulatedBits: 0.0,
    visualDigestHex: '0000000000000000000000000000000000000000000000000000000000000000',
    isReady: false,
  );

  bool _isForging = false;

  @override
  void initState() {
    super.initState();
    _initSession();
  }

  void _initSession() {
    try {
      initEntropySession();
      setState(() {
        _status = const EntropyStatus(
          progress: 0.0,
          accumulatedBits: 0.0,
          visualDigestHex: '0000000000000000000000000000000000000000000000000000000000000000',
          isReady: false,
        );
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to initialize entropy session: $e')),
      );
    }
  }

  void _onEntropyUpdate(EntropyStatus newStatus) {
    setState(() {
      _status = newStatus;
    });
  }

  Future<void> _showForgeDialog() async {
    final l10n = widget.localeState;
    final passwordController = TextEditingController();
    final confirmController = TextEditingController();
    final pathController = TextEditingController(text: 'my_identity.kybe');
    bool obscure = true;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: PrecisionGlassCard(
              variant: PrecisionCardVariant.active,
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: CyberTheme.neonCyan.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: CyberTheme.neonCyan.withValues(alpha: 0.4),
                          ),
                        ),
                        child: const Icon(Icons.shield_rounded, color: CyberTheme.neonCyan, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.forgeDialogTitle,
                              style: const TextStyle(
                                color: CyberTheme.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              l10n.forgeDialogSub,
                              style: const TextStyle(
                                color: CyberTheme.textMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.forgeDialogDesc,
                    style: const TextStyle(color: CyberTheme.textSecondary, fontSize: 12, height: 1.4),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: pathController,
                    decoration: InputDecoration(
                      labelText: l10n.keystoreOutputFile,
                      hintText: 'my_identity.kybe',
                      prefixIcon: const Icon(Icons.save_outlined, size: 18),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passwordController,
                    obscureText: obscure,
                    decoration: InputDecoration(
                      labelText: l10n.masterPassword,
                      prefixIcon: const Icon(Icons.lock_outline, size: 18),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                          size: 18,
                        ),
                        onPressed: () => setDialogState(() => obscure = !obscure),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: confirmController,
                    obscureText: obscure,
                    decoration: InputDecoration(
                      labelText: l10n.confirmPassword,
                      prefixIcon: const Icon(Icons.check_circle_outline, size: 18),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: CyberTheme.quantumPurple.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: CyberTheme.quantumPurple.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.security_rounded, size: 16, color: Color(0xFFD8B4FE)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.zeroPlaintextPolicy,
                            style: const TextStyle(color: Color(0xFFD8B4FE), fontSize: 11, height: 1.3),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: CyberTheme.textMuted,
                          side: const BorderSide(color: CyberTheme.borderSubtle),
                        ),
                        child: Text(l10n.cancel),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton.icon(
                        onPressed: () async {
                          final pw = passwordController.text;
                          final confirm = confirmController.text;
                          final path = pathController.text.trim();

                          if (path.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(l10n.specifyKeystorePath)),
                            );
                            return;
                          }
                          if (pw.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(l10n.passwordEmpty)),
                            );
                            return;
                          }
                          if (pw != confirm) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(l10n.passwordsDoNotMatch)),
                            );
                            return;
                          }

                          // Zeroize Dart text controllers immediately
                          passwordController.clear();
                          confirmController.clear();
                          Navigator.pop(ctx);

                          await _executeForge(path, utf8.encode(pw));
                        },
                        icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                        label: Text(l10n.forgeIdentity),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: CyberTheme.neonCyan,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _executeForge(String path, List<int> passwordBytes) async {
    setState(() => _isForging = true);
    try {
      final info = await generateAndSaveIdentity(
        password: passwordBytes,
        outputPath: path,
      );

      widget.identityState.setIdentity(info, path);
      _initSession(); // Reset pool for next use

      if (!mounted) return;
      _showSuccessDialog(info, path);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Identity creation failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _isForging = false);
    }
  }

  void _showSuccessDialog(PublicKeyInfo info, String path) {
    final l10n = widget.localeState;

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: PrecisionGlassCard(
            variant: PrecisionCardVariant.success,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: CyberTheme.neonGreen.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: CyberTheme.neonGreen.withValues(alpha: 0.4)),
                      ),
                      child: const Icon(Icons.check_circle_rounded, color: CyberTheme.neonGreen, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.identityForgedSuccess,
                          style: const TextStyle(
                            color: CyberTheme.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.securedWithArgon2,
                          style: const TextStyle(color: CyberTheme.neonGreen, fontSize: 11),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  l10n.savedKeystore,
                  style: const TextStyle(color: CyberTheme.textMuted, fontSize: 11, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  path,
                  style: const TextStyle(
                    color: CyberTheme.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    fontFamily: 'monospace',
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.hybridPkLabel,
                  style: const TextStyle(color: CyberTheme.textMuted, fontSize: 11, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: CyberTheme.bgObsidian,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: CyberTheme.borderSubtle),
                  ),
                  child: SelectableText(
                    '0x${IdentityState.bytesToHex(info.publicKeyBytes.sublist(0, 32))}... (${info.publicKeyBytes.length} bytes)',
                    style: const TextStyle(
                      color: CyberTheme.neonCyan,
                      fontSize: 11,
                      fontFamily: 'monospace',
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.fullFingerprintLabel,
                  style: const TextStyle(color: CyberTheme.textMuted, fontSize: 11, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: CyberTheme.bgObsidian,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: CyberTheme.neonGreen.withValues(alpha: 0.3)),
                  ),
                  child: SelectableText(
                    info.fingerprintHex,
                    style: const TextStyle(
                      color: CyberTheme.neonGreen,
                      fontSize: 11,
                      fontFamily: 'monospace',
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CyberTheme.neonGreen,
                        foregroundColor: Colors.black,
                      ),
                      child: Text(l10n.activateInWorkstation),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showLoadKeystoreDialog() async {
    final l10n = widget.localeState;
    final pathController = TextEditingController(text: 'my_identity.kybe');
    final passwordController = TextEditingController();
    bool obscure = true;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: PrecisionGlassCard(
              variant: PrecisionCardVariant.normal,
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: CyberTheme.quantumPurple.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: CyberTheme.quantumPurple.withValues(alpha: 0.4)),
                        ),
                        child: const Icon(Icons.key_rounded, color: CyberTheme.quantumPurple, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        l10n.loadKeystoreTitle,
                        style: const TextStyle(
                          color: CyberTheme.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: pathController,
                    decoration: InputDecoration(
                      labelText: l10n.keystoreOutputFile,
                      prefixIcon: const Icon(Icons.file_open_outlined, size: 18),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passwordController,
                    obscureText: obscure,
                    decoration: InputDecoration(
                      labelText: l10n.unlockPassword,
                      prefixIcon: const Icon(Icons.lock_outline, size: 18),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                          size: 18,
                        ),
                        onPressed: () => setDialogState(() => obscure = !obscure),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: CyberTheme.textMuted,
                          side: const BorderSide(color: CyberTheme.borderSubtle),
                        ),
                        child: Text(l10n.cancel),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        onPressed: () async {
                          final path = pathController.text.trim();
                          final pw = passwordController.text;
                          if (path.isEmpty || pw.isEmpty) return;

                          passwordController.clear();
                          Navigator.pop(ctx);

                          try {
                            final info = await loadPublicKeyFromKeystore(
                              keystorePath: path,
                              password: utf8.encode(pw),
                            );

                            widget.identityState.setIdentity(info, path);
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  '${l10n.identityUnlockedToast} ${widget.identityState.abbreviatedFingerprint}',
                                ),
                              ),
                            );
                          } catch (e) {
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Failed to load keystore: $e')),
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: CyberTheme.quantumPurple,
                          foregroundColor: Colors.white,
                        ),
                        child: Text(l10n.unlockAndLoad),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.localeState;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.entropyScreenTitle,
                    style: const TextStyle(
                      color: CyberTheme.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.entropyScreenSubtitle,
                    style: TextStyle(
                      color: CyberTheme.textMuted.withValues(alpha: 0.9),
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _initSession,
                    icon: const Icon(Icons.refresh_rounded, size: 14),
                    label: Text(l10n.resetPool),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: CyberTheme.textSecondary,
                      side: const BorderSide(color: CyberTheme.borderSubtle),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      textStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        fontFamilyFallback: CyberTheme.fontFallbacks,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: _showLoadKeystoreDialog,
                    icon: const Icon(Icons.file_open_outlined, size: 14),
                    label: Text(l10n.loadKeystore),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: CyberTheme.neonCyan,
                      side: BorderSide(color: CyberTheme.neonCyan.withValues(alpha: 0.3)),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      textStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        fontFamilyFallback: CyberTheme.fontFallbacks,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 16),

          // 120Hz Interactive Lattice Field Canvas
          SizedBox(
            height: 340,
            child: LatticeEntropyCanvas(
              onEntropyUpdate: _onEntropyUpdate,
              isReady: _status.isReady,
              localeState: l10n,
            ),
          ),

          const SizedBox(height: 16),

          // Byte-Diff Heatmap Matrix & Progress Display
          HexMatrixDisplay(
            visualDigestHex: _status.visualDigestHex,
            accumulatedBits: _status.accumulatedBits,
            progress: _status.progress,
            isReady: _status.isReady,
            localeState: l10n,
          ),

          const SizedBox(height: 16),

          // Action Banner when 512 bits reached
          if (_status.isReady)
            PrecisionGlassCard(
              variant: PrecisionCardVariant.active,
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: CyberTheme.neonGreen.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                      border: Border.all(color: CyberTheme.neonGreen.withValues(alpha: 0.4)),
                    ),
                    child: const Icon(Icons.fingerprint, color: CyberTheme.neonGreen, size: 28),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.sufficientEntropy,
                          style: const TextStyle(
                            color: CyberTheme.neonGreen,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          l10n.readyToForgeDesc,
                          style: const TextStyle(color: CyberTheme.textSecondary, fontSize: 11, height: 1.3),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  ElevatedButton.icon(
                    onPressed: _isForging ? null : _showForgeDialog,
                    icon: _isForging
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                          )
                        : const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: Text(_isForging ? l10n.forging : l10n.forgeIdentity),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CyberTheme.neonGreen,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                      textStyle: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 0.8),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
