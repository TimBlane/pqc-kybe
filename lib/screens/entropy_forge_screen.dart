import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:pqc_kybe/src/rust/api/pqc_api.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/theme/cyber_theme.dart';
import 'package:pqc_kybe/widgets/entropy_canvas.dart';
import 'package:pqc_kybe/widgets/hex_matrix_display.dart';

class EntropyForgeScreen extends StatefulWidget {
  final IdentityState identityState;

  const EntropyForgeScreen({super.key, required this.identityState});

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
    final passwordController = TextEditingController();
    final confirmController = TextEditingController();
    final pathController = TextEditingController(text: 'my_identity.kybe');
    bool obscure = true;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: CyberTheme.cardDark,
          shape: RoundedRectangleBorder(
            side: const BorderSide(color: CyberTheme.neonCyan, width: 1.5),
            borderRadius: BorderRadius.circular(12),
          ),
          title: const Row(
            children: [
              Icon(Icons.shield_outlined, color: CyberTheme.neonCyan, size: 20),
              SizedBox(width: 8),
              Text(
                'FORGE POST-QUANTUM IDENTITY',
                style: TextStyle(
                  color: CyberTheme.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Physical entropy reached 512 bits. The seed will be locked in RAM and sealed into an Argon2id + XChaCha20Poly1305 keystore envelope.',
                  style: TextStyle(color: CyberTheme.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: pathController,
                  decoration: const InputDecoration(
                    labelText: 'Keystore Output File (.kybe)',
                    hintText: 'my_identity.kybe',
                    prefixIcon: Icon(Icons.save_outlined, size: 18),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: passwordController,
                  obscureText: obscure,
                  decoration: InputDecoration(
                    labelText: 'Master Password',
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
                  decoration: const InputDecoration(
                    labelText: 'Confirm Password',
                    prefixIcon: Icon(Icons.check_circle_outline, size: 18),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: CyberTheme.quantumPurple.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: CyberTheme.quantumPurple.withValues(alpha: 0.4)),
                  ),
                  child: const Text(
                    '🔒 Zero-Plaintext Policy: Passwords are sent directly as UTF-8 bytes to Rust and immediately zeroized in place.',
                    style: TextStyle(color: Color(0xFFD8B4FE), fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('CANCEL', style: TextStyle(color: CyberTheme.textMuted)),
            ),
            ElevatedButton(
              onPressed: () async {
                final pw = passwordController.text;
                final confirm = confirmController.text;
                final path = pathController.text.trim();

                if (path.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Please specify a keystore path')),
                  );
                  return;
                }
                if (pw.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Password cannot be empty')),
                  );
                  return;
                }
                if (pw != confirm) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Passwords do not match')),
                  );
                  return;
                }

                // Zeroize Dart controller text immediately
                passwordController.clear();
                confirmController.clear();
                Navigator.pop(ctx);

                await _executeForge(path, utf8.encode(pw));
              },
              child: const Text('FORGE IDENTITY'),
            ),
          ],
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
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: CyberTheme.cardDark,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: CyberTheme.neonGreen, width: 1.5),
          borderRadius: BorderRadius.circular(12),
        ),
        title: const Row(
          children: [
            Icon(Icons.check_circle_outline, color: CyberTheme.neonGreen),
            SizedBox(width: 8),
            Text(
              'IDENTITY CREATED SUCCESSFULLY',
              style: TextStyle(
                color: CyberTheme.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Saved Keystore:',
              style: TextStyle(color: CyberTheme.textMuted, fontSize: 11),
            ),
            SelectableText(
              path,
              style: const TextStyle(
                color: CyberTheme.textPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Hybrid Public Key (1600 Bytes: X25519 + ML-KEM-1024):',
              style: TextStyle(color: CyberTheme.textMuted, fontSize: 11),
            ),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF090E17),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: CyberTheme.borderDark),
              ),
              child: SelectableText(
                '0x${IdentityState.bytesToHex(info.publicKeyBytes.sublist(0, 32))}... (${info.publicKeyBytes.length} bytes)',
                style: const TextStyle(color: CyberTheme.neonCyan, fontSize: 11),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'SHA3-256 Fingerprint:',
              style: TextStyle(color: CyberTheme.textMuted, fontSize: 11),
            ),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF090E17),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: CyberTheme.borderDark),
              ),
              child: SelectableText(
                info.fingerprintHex,
                style: const TextStyle(color: CyberTheme.neonGreen, fontSize: 11),
              ),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _showLoadKeystoreDialog() async {
    final pathController = TextEditingController(text: 'my_identity.kybe');
    final passwordController = TextEditingController();
    bool obscure = true;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: CyberTheme.cardDark,
          shape: RoundedRectangleBorder(
            side: const BorderSide(color: CyberTheme.quantumPurple, width: 1.5),
            borderRadius: BorderRadius.circular(12),
          ),
          title: const Row(
            children: [
              Icon(Icons.key_rounded, color: CyberTheme.electricPurple, size: 20),
              SizedBox(width: 8),
              Text(
                'LOAD EXISTING KEYSTORE',
                style: TextStyle(
                  color: CyberTheme.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: pathController,
                decoration: const InputDecoration(
                  labelText: 'Keystore Path (.kybe)',
                  prefixIcon: Icon(Icons.file_open_outlined, size: 18),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: passwordController,
                obscureText: obscure,
                decoration: InputDecoration(
                  labelText: 'Unlock Password',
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
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('CANCEL', style: TextStyle(color: CyberTheme.textMuted)),
            ),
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
                        'Identity unlocked: ${widget.identityState.abbreviatedFingerprint}',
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
              child: const Text('UNLOCK & LOAD'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Row 1: Header and Quick Action Buttons
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'PHYSICAL ENTROPY SPONGE & FORGE',
                    style: TextStyle(
                      color: CyberTheme.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Continuous microsecond differential sampling (Shake256)',
                    style: TextStyle(
                      color: CyberTheme.textMuted.withValues(alpha: 0.9),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _initSession,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('RESET POOL'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: CyberTheme.textSecondary,
                      side: const BorderSide(color: CyberTheme.borderDark),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: _showLoadKeystoreDialog,
                    icon: const Icon(Icons.file_open_outlined, size: 16),
                    label: const Text('LOAD KEYSTORE'),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Row 2: 120Hz Interactive Canvas
          SizedBox(
            height: 320,
            child: EntropyCanvas(
              onEntropyUpdate: _onEntropyUpdate,
              isReady: _status.isReady,
            ),
          ),

          const SizedBox(height: 16),

          // Row 3: Jumping Hex Matrix & Progress
          HexMatrixDisplay(
            visualDigestHex: _status.visualDigestHex,
            accumulatedBits: _status.accumulatedBits,
            progress: _status.progress,
            isReady: _status.isReady,
          ),

          const SizedBox(height: 16),

          // Row 4: Action Banner when Ready
          if (_status.isReady)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    CyberTheme.quantumPurple.withValues(alpha: 0.3),
                    CyberTheme.neonCyan.withValues(alpha: 0.15),
                  ],
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: CyberTheme.neonGreen, width: 1.5),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: CyberTheme.neonGreen.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.fingerprint, color: CyberTheme.neonGreen, size: 28),
                  ),
                  const SizedBox(width: 16),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SUFFICIENT ENTROPY ACCUMULATED (≥ 512 BITS)',
                          style: TextStyle(
                            color: CyberTheme.neonGreen,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'You can now finalize and extract the seed with OsRng injection to generate your post-quantum identity.',
                          style: TextStyle(color: CyberTheme.textPrimary, fontSize: 11),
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
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: Text(_isForging ? 'FORGING...' : 'FORGE IDENTITY'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CyberTheme.neonGreen,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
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
