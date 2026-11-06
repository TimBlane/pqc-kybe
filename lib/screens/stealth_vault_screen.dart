import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pqc_kybe/src/rust/api/pqc_api.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/theme/cyber_theme.dart';
import 'package:pqc_kybe/widgets/cyber_card.dart';

class StealthVaultScreen extends StatefulWidget {
  final IdentityState identityState;

  const StealthVaultScreen({super.key, required this.identityState});

  @override
  State<StealthVaultScreen> createState() => _StealthVaultScreenState();
}

class _StealthVaultScreenState extends State<StealthVaultScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  // Mode A: Text State
  final _msgPlaintextController = TextEditingController(
    text: 'Confidential Post-Quantum Payload: Target coordinates 48.8584° N, 2.2945° E.',
  );
  final _msgRecipientPkController = TextEditingController();
  final _msgCiphertextController = TextEditingController();
  final _msgDecryptKeystoreController = TextEditingController();
  final _msgDecryptPasswordController = TextEditingController();
  String? _msgEncryptedResultBase64;
  String? _msgBlindHeaderSaltHex;
  String? _msgDecryptedPlaintext;
  bool _isEncryptingText = false;
  bool _isDecryptingText = false;

  // Mode B: File State
  final _fileInputController = TextEditingController(text: 'test_document.txt');
  final _fileOutputController = TextEditingController(text: 'test_document.txt.dat');
  final _fileDecryptInputController = TextEditingController(text: 'test_document.txt.dat');
  final _fileDecryptOutputController = TextEditingController(text: 'test_document_restored.txt');
  final _fileKeystoreController = TextEditingController();
  final _filePasswordController = TextEditingController();
  String? _fileEncryptStatus;
  String? _fileDecryptStatus;
  bool _isEncryptingFile = false;
  bool _isDecryptingFile = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _syncWithIdentity();
  }

  void _syncWithIdentity() {
    if (widget.identityState.hasIdentity) {
      final pkHex = IdentityState.bytesToHex(widget.identityState.publicKeyBytes!);
      _msgRecipientPkController.text = pkHex;
      _msgDecryptKeystoreController.text = widget.identityState.keystorePath ?? '';
      _fileKeystoreController.text = widget.identityState.keystorePath ?? '';
    }
  }

  @override
  void didUpdateWidget(covariant StealthVaultScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncWithIdentity();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _msgPlaintextController.dispose();
    _msgRecipientPkController.dispose();
    _msgCiphertextController.dispose();
    _msgDecryptKeystoreController.dispose();
    _msgDecryptPasswordController.dispose();
    _fileInputController.dispose();
    _fileOutputController.dispose();
    _fileDecryptInputController.dispose();
    _fileDecryptOutputController.dispose();
    _fileKeystoreController.dispose();
    _filePasswordController.dispose();
    super.dispose();
  }

  // =========================================================================
  // Mode A Handlers: Memory / Text
  // =========================================================================

  Future<void> _handleEncryptBytes() async {
    final plaintext = _msgPlaintextController.text;
    final pkHex = _msgRecipientPkController.text.trim();

    if (plaintext.isEmpty) {
      _showToast('Plaintext cannot be empty');
      return;
    }

    Uint8List? pkBytes;
    if (pkHex.isNotEmpty) {
      pkBytes = IdentityState.hexToBytes(pkHex);
    } else if (widget.identityState.hasIdentity) {
      pkBytes = widget.identityState.publicKeyBytes;
    }

    if (pkBytes == null || pkBytes.length != 1600) {
      _showToast('Invalid Recipient Public Key: expected 1600 bytes');
      return;
    }

    setState(() => _isEncryptingText = true);
    final sw = Stopwatch()..start();
    try {
      final ciphertext = await encryptBytes(
        recipientPublicKeyBytes: pkBytes,
        plaintext: utf8.encode(plaintext),
      );
      sw.stop();

      final b64 = base64Encode(ciphertext);
      final saltHex = IdentityState.bytesToHex(ciphertext.sublist(0, 32));

      setState(() {
        _msgEncryptedResultBase64 = b64;
        _msgBlindHeaderSaltHex = saltHex;
        _msgCiphertextController.text = b64;
      });

      _showToast('Encrypted in ${sw.elapsedMilliseconds} ms (${ciphertext.length} bytes)');
    } catch (e) {
      _showToast('Encryption failed: $e');
    } finally {
      if (mounted) setState(() => _isEncryptingText = false);
    }
  }

  Future<void> _handleDecryptBytes() async {
    final ctInput = _msgCiphertextController.text.trim();
    final keystorePath = _msgDecryptKeystoreController.text.trim();
    final password = _msgDecryptPasswordController.text;

    if (ctInput.isEmpty) {
      _showToast('Ciphertext cannot be empty');
      return;
    }
    if (keystorePath.isEmpty) {
      _showToast('Please specify a keystore path');
      return;
    }
    if (password.isEmpty) {
      _showToast('Please enter keystore password');
      return;
    }

    Uint8List? ctBytes;
    try {
      ctBytes = base64Decode(ctInput);
    } catch (_) {
      ctBytes = IdentityState.hexToBytes(ctInput);
    }

    if (ctBytes == null || ctBytes.length < 1632) {
      _showToast('Invalid ciphertext length: minimum 1632 bytes required');
      return;
    }

    setState(() => _isDecryptingText = true);
    final sw = Stopwatch()..start();
    try {
      final pwBytes = utf8.encode(password);
      _msgDecryptPasswordController.clear(); // Zeroize Dart text immediately

      final decryptedBytes = await decryptBytes(
        keystorePath: keystorePath,
        password: pwBytes,
        ciphertext: ctBytes,
      );
      sw.stop();

      final recovered = utf8.decode(decryptedBytes);
      setState(() {
        _msgDecryptedPlaintext = recovered;
      });

      _showToast('Decrypted in ${sw.elapsedMilliseconds} ms');
    } catch (e) {
      _showToast('Decryption failed (Password incorrect or AEAD tag mismatch): $e');
    } finally {
      if (mounted) setState(() => _isDecryptingText = false);
    }
  }

  // =========================================================================
  // Mode B Handlers: File Stream
  // =========================================================================

  Future<void> _handleEncryptFile() async {
    final inPath = _fileInputController.text.trim();
    final outPath = _fileOutputController.text.trim();
    final pkHex = _msgRecipientPkController.text.trim();

    Uint8List? pkBytes;
    if (pkHex.isNotEmpty) {
      pkBytes = IdentityState.hexToBytes(pkHex);
    } else if (widget.identityState.hasIdentity) {
      pkBytes = widget.identityState.publicKeyBytes;
    }

    if (pkBytes == null || pkBytes.length != 1600) {
      _showToast('Invalid recipient public key (1600B expected)');
      return;
    }

    final inFile = File(inPath);
    if (!inFile.existsSync()) {
      // Auto create sample file if not existing
      inFile.writeAsStringSync('Post-quantum confidential file contents generated by PQC-Kybe.');
    }

    setState(() => _isEncryptingFile = true);
    final sw = Stopwatch()..start();
    try {
      await encryptFile(
        recipientPublicKeyBytes: pkBytes,
        inputPath: inPath,
        outputPath: outPath,
      );
      sw.stop();

      final outFile = File(outPath);
      final size = outFile.existsSync() ? outFile.lengthSync() : 0;

      setState(() {
        _fileEncryptStatus =
            '✅ Encrypted successfully in ${sw.elapsedMilliseconds} ms ($size bytes)\nHeader: 32B Salt + 1600B Masked HybridCiphertext\nChunk AEAD: 64KB per chunk with strict index & final-chunk AAD';
        _fileDecryptInputController.text = outPath;
      });
    } catch (e) {
      setState(() => _fileEncryptStatus = '❌ File encryption failed: $e');
    } finally {
      if (mounted) setState(() => _isEncryptingFile = false);
    }
  }

  Future<void> _handleDecryptFile() async {
    final inPath = _fileDecryptInputController.text.trim();
    final outPath = _fileDecryptOutputController.text.trim();
    final keystorePath = _fileKeystoreController.text.trim();
    final password = _filePasswordController.text;

    if (!File(inPath).existsSync()) {
      _showToast('Encrypted source file not found: $inPath');
      return;
    }
    if (keystorePath.isEmpty || password.isEmpty) {
      _showToast('Keystore path and password required');
      return;
    }

    setState(() => _isDecryptingFile = true);
    final sw = Stopwatch()..start();
    try {
      final pwBytes = utf8.encode(password);
      _filePasswordController.clear(); // Zeroize Dart text

      await decryptFile(
        keystorePath: keystorePath,
        password: pwBytes,
        inputPath: inPath,
        outputPath: outPath,
      );
      sw.stop();

      final outFile = File(outPath);
      final size = outFile.existsSync() ? outFile.lengthSync() : 0;

      setState(() {
        _fileDecryptStatus =
            '✅ Authenticated & decrypted in ${sw.elapsedMilliseconds} ms ($size bytes)\nPoly1305 AEAD tags verified: Integrity, sequence & anti-truncation confirmed.';
      });
    } catch (e) {
      setState(() => _fileDecryptStatus = '❌ File decryption failed: $e');
    } finally {
      if (mounted) setState(() => _isDecryptingFile = false);
    }
  }

  void _showToast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Tab Header
        Container(
          color: CyberTheme.surfaceDark,
          child: TabBar(
            controller: _tabController,
            indicatorColor: CyberTheme.neonCyan,
            indicatorWeight: 3,
            labelColor: CyberTheme.neonCyan,
            unselectedLabelColor: CyberTheme.textMuted,
            labelStyle: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              letterSpacing: 0.8,
              fontFamily: 'monospace',
            ),
            tabs: const [
              Tab(
                icon: Icon(Icons.code_rounded, size: 18),
                text: 'MEMORY / TEXT VAULT',
              ),
              Tab(
                icon: Icon(Icons.folder_zip_outlined, size: 18),
                text: 'STREAM FILE VAULT (.DAT)',
              ),
            ],
          ),
        ),

        // Tab Views
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildTextVaultView(),
              _buildFileVaultView(),
            ],
          ),
        ),
      ],
    );
  }

  // =========================================================================
  // Mode A Widget Builder: Text
  // =========================================================================

  Widget _buildTextVaultView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Section 1: Encrypt
          CyberCard(
            title: 'HYBRID KEM ENCRYPT (X25519 + ML-KEM-1024)',
            borderColor: CyberTheme.neonCyan.withValues(alpha: 0.4),
            trailing: widget.identityState.hasIdentity
                ? const CyberBadge(label: 'CURRENT RECIPIENT SET', color: CyberTheme.neonGreen)
                : const CyberBadge(label: 'CUSTOM RECIPIENT', color: CyberTheme.amberWarning),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _msgPlaintextController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Plaintext Message',
                    hintText: 'Enter secret text to encrypt...',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _msgRecipientPkController,
                  decoration: InputDecoration(
                    labelText: 'Recipient Public Key (1600 Bytes Hex)',
                    hintText: '0x...',
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.paste_rounded, size: 18),
                      onPressed: () async {
                        final data = await Clipboard.getData('text/plain');
                        if (data?.text != null) {
                          _msgRecipientPkController.text = data!.text!.trim();
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _isEncryptingText ? null : _handleEncryptBytes,
                  icon: _isEncryptingText
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.lock_rounded, size: 18),
                  label: Text(_isEncryptingText ? 'ENCRYPTING...' : 'ENCRYPT DATA'),
                ),
                if (_msgEncryptedResultBase64 != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF080D15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: CyberTheme.borderDark),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'BLIND HEADER SALT (FIRST 32B NOISE):',
                              style: TextStyle(color: CyberTheme.textMuted, fontSize: 11),
                            ),
                            IconButton(
                              icon: const Icon(Icons.copy_rounded, size: 16, color: CyberTheme.neonCyan),
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: _msgEncryptedResultBase64!));
                                _showToast('Ciphertext copied to clipboard');
                              },
                            ),
                          ],
                        ),
                        Text(
                          _msgBlindHeaderSaltHex ?? '',
                          style: const TextStyle(
                            color: CyberTheme.neonCyan,
                            fontSize: 11,
                            fontFamily: 'monospace',
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'CIPHERTEXT (BASE64):',
                          style: TextStyle(color: CyberTheme.textMuted, fontSize: 11),
                        ),
                        SelectableText(
                          _msgEncryptedResultBase64!,
                          maxLines: 4,
                          style: const TextStyle(
                            color: CyberTheme.textPrimary,
                            fontSize: 11,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Section 2: Decrypt
          CyberCard(
            title: 'HYBRID KEM DECRYPT & VERIFY',
            borderColor: CyberTheme.quantumPurple.withValues(alpha: 0.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _msgCiphertextController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Ciphertext (Base64 or Hex)',
                    hintText: 'Paste ciphertext...',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _msgDecryptKeystoreController,
                        decoration: const InputDecoration(
                          labelText: 'Keystore File (.kybe)',
                          prefixIcon: Icon(Icons.file_present_outlined, size: 18),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _msgDecryptPasswordController,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Unlock Password',
                          prefixIcon: Icon(Icons.password_rounded, size: 18),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _isDecryptingText ? null : _handleDecryptBytes,
                  style: ElevatedButton.styleFrom(backgroundColor: CyberTheme.quantumPurple),
                  icon: _isDecryptingText
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.lock_open_rounded, size: 18),
                  label: Text(_isDecryptingText ? 'DECRYPTING...' : 'DECRYPT & VALIDATE TAG'),
                ),
                if (_msgDecryptedPlaintext != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF08120F),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: CyberTheme.neonGreen.withValues(alpha: 0.5)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.verified_user_rounded, color: CyberTheme.neonGreen, size: 16),
                            SizedBox(width: 6),
                            Text(
                              'POLY1305 AUTHENTICATION VERIFIED:',
                              style: TextStyle(
                                color: CyberTheme.neonGreen,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        SelectableText(
                          _msgDecryptedPlaintext!,
                          style: const TextStyle(
                            color: CyberTheme.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // Mode B Widget Builder: File Stream
  // =========================================================================

  Widget _buildFileVaultView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Section 1: Stream Encrypt File
          CyberCard(
            title: 'LARGE FILE STREAM ENCRYPT (STEALTH .DAT CONTAINER)',
            borderColor: CyberTheme.neonCyan.withValues(alpha: 0.4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Encrypts arbitrary files in 64KB authenticated chunks. The output file has no fixed magic headers and binds chunk sequence index into AAD.',
                  style: TextStyle(color: CyberTheme.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _fileInputController,
                  decoration: const InputDecoration(
                    labelText: 'Source File Path',
                    prefixIcon: Icon(Icons.upload_file_rounded, size: 18),
                  ),
                  onChanged: (val) {
                    if (val.isNotEmpty) {
                      _fileOutputController.text = '$val.dat';
                    }
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _fileOutputController,
                  decoration: const InputDecoration(
                    labelText: 'Target Stealth File (.dat)',
                    prefixIcon: Icon(Icons.file_download_outlined, size: 18),
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _isEncryptingFile ? null : _handleEncryptFile,
                  icon: _isEncryptingFile
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.enhanced_encryption_rounded, size: 18),
                  label: Text(_isEncryptingFile ? 'STREAMING...' : 'ENCRYPT FILE STREAM'),
                ),
                if (_fileEncryptStatus != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF090E17),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: CyberTheme.borderDark),
                    ),
                    child: Text(
                      _fileEncryptStatus!,
                      style: const TextStyle(
                        color: CyberTheme.neonCyan,
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Section 2: Stream Decrypt File
          CyberCard(
            title: 'LARGE FILE STREAM DECRYPT & ANTI-TRUNCATION VERIFY',
            borderColor: CyberTheme.quantumPurple.withValues(alpha: 0.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _fileDecryptInputController,
                  decoration: const InputDecoration(
                    labelText: 'Encrypted Container File (.dat)',
                    prefixIcon: Icon(Icons.file_present_rounded, size: 18),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _fileDecryptOutputController,
                  decoration: const InputDecoration(
                    labelText: 'Restored Output File Path',
                    prefixIcon: Icon(Icons.output_rounded, size: 18),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _fileKeystoreController,
                        decoration: const InputDecoration(
                          labelText: 'Keystore File (.kybe)',
                          prefixIcon: Icon(Icons.key_rounded, size: 18),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _filePasswordController,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Master Password',
                          prefixIcon: Icon(Icons.lock_outline, size: 18),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _isDecryptingFile ? null : _handleDecryptFile,
                  style: ElevatedButton.styleFrom(backgroundColor: CyberTheme.quantumPurple),
                  icon: _isDecryptingFile
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.no_encryption_rounded, size: 18),
                  label: Text(_isDecryptingFile ? 'STREAM DECRYPTING...' : 'DECRYPT FILE & VERIFY'),
                ),
                if (_fileDecryptStatus != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF090E17),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: CyberTheme.borderDark),
                    ),
                    child: Text(
                      _fileDecryptStatus!,
                      style: const TextStyle(
                        color: CyberTheme.neonGreen,
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
