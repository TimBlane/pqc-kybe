import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pqc_kybe/src/rust/api/pqc_api.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/theme/cyber_theme.dart';
import 'package:pqc_kybe/widgets/holographic_keycard.dart';
import 'package:pqc_kybe/widgets/precision_card.dart';
import 'package:pqc_kybe/widgets/stealth_header_inspector.dart';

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
  Uint8List? _msgCiphertextRawBytes;
  String? _msgEncryptedResultBase64;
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
  Uint8List? _fileSampleHeaderBytes;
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

      setState(() {
        _msgCiphertextRawBytes = ciphertext;
        _msgEncryptedResultBase64 = b64;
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

      _showToast('Decrypted & Poly1305 tag verified in ${sw.elapsedMilliseconds} ms');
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
      inFile.writeAsStringSync('Post-quantum confidential payload encrypted by PQC-Kybe.');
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

      // Read first 32 bytes for inspector if available
      Uint8List? header;
      if (outFile.existsSync() && size >= 32) {
        final raf = outFile.openSync(mode: FileMode.read);
        header = raf.readSync(32);
        raf.closeSync();
      }

      setState(() {
        _fileSampleHeaderBytes = header;
        _fileEncryptStatus =
            '✅ Encrypted in ${sw.elapsedMilliseconds} ms ($size bytes)\nHeader: 32B Salt + 1600B Blinded HybridCiphertext\nAEAD: 64KB Chunks with AAD [chunk_idx || is_final]';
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
            '✅ Poly1305 AEAD authenticated & restored in ${sw.elapsedMilliseconds} ms ($size bytes)\nFull chunk order & anti-truncation verified.';
      });
    } catch (e) {
      setState(() => _fileDecryptStatus = '❌ File decryption failed: $e');
    } finally {
      if (mounted) setState(() => _isDecryptingFile = false);
    }
  }

  void _showToast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF0F172A),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 960;

        if (isWide) {
          // Bento Grid Layout: 380px Left Sidebar + Flexible Main Content
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left Column: Keycard & Security Specs
                SizedBox(
                  width: 380,
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        HolographicKeycard(
                          identityState: widget.identityState,
                          onLoadKeystore: () {},
                        ),
                        const SizedBox(height: 16),
                        _buildSecurityArchitectureCard(),
                      ],
                    ),
                  ),
                ),

                const SizedBox(width: 20),

                // Right Column: Vault Tabs & Actions
                Expanded(
                  child: Column(
                    children: [
                      _buildTabBarHeader(),
                      const SizedBox(height: 14),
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
                  ),
                ),
              ],
            ),
          );
        } else {
          // Stacked Responsive Layout for smaller widths
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HolographicKeycard(
                  identityState: widget.identityState,
                ),
                const SizedBox(height: 16),
                _buildTabBarHeader(),
                const SizedBox(height: 16),
                SizedBox(
                  height: 640,
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildTextVaultView(),
                      _buildFileVaultView(),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _buildSecurityArchitectureCard(),
              ],
            ),
          );
        }
      },
    );
  }

  Widget _buildTabBarHeader() {
    return PrecisionGlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: TabBar(
        controller: _tabController,
        indicator: BoxDecoration(
          color: CyberTheme.neonCyan.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: CyberTheme.neonCyan.withValues(alpha: 0.5),
            width: 1,
          ),
        ),
        labelColor: CyberTheme.neonCyan,
        unselectedLabelColor: CyberTheme.textMuted,
        labelStyle: const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 12,
          letterSpacing: 0.8,
          fontFamily: 'monospace',
        ),
        tabs: const [
          Tab(
            icon: Icon(Icons.code_rounded, size: 16),
            text: 'MODE A: INSTANT MEMORY / TEXT VAULT',
          ),
          Tab(
            icon: Icon(Icons.folder_zip_outlined, size: 16),
            text: 'MODE B: 64KB CHUNKED FILE STREAM VAULT',
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // Mode A Widget Builder: Text
  // =========================================================================

  Widget _buildTextVaultView() {
    final plaintext = _msgPlaintextController.text;
    final b64Len = _msgEncryptedResultBase64?.length ?? 0;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Section 1: Encrypt Card
          PrecisionGlassCard(
            variant: PrecisionCardVariant.active,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.lock_rounded, size: 16, color: CyberTheme.neonCyan),
                        SizedBox(width: 8),
                        Text(
                          'HYBRID KEM ENCRYPTION',
                          style: TextStyle(
                            color: CyberTheme.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '${plaintext.length} chars / ${utf8.encode(plaintext).length} bytes',
                      style: TextStyle(
                        color: CyberTheme.textMuted.withValues(alpha: 0.8),
                        fontSize: 10,
                        fontFamily: 'monospace',
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _msgPlaintextController,
                  maxLines: 3,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Plaintext Secret Payload',
                    hintText: 'Enter secret text to seal...',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _msgRecipientPkController,
                  decoration: InputDecoration(
                    labelText: 'Recipient Hybrid Public Key (1600 Bytes Hex)',
                    hintText: '0x...',
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.paste_rounded, size: 16),
                      tooltip: 'Paste from clipboard',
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
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                        )
                      : const Icon(Icons.lock_rounded, size: 16),
                  label: Text(_isEncryptingText ? 'ENCRYPTING...' : 'ENCRYPT DATA'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CyberTheme.neonCyan,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    textStyle: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.6),
                  ),
                ),
                if (_msgEncryptedResultBase64 != null) ...[
                  const SizedBox(height: 16),
                  StealthHeaderInspector(
                    headerBytes: _msgCiphertextRawBytes?.sublist(0, 32),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: CyberTheme.bgObsidian,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: CyberTheme.borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'CIPHERTEXT (BASE64: $b64Len CHARS):',
                              style: TextStyle(
                                color: CyberTheme.textMuted.withValues(alpha: 0.8),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.6,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                            InkWell(
                              onTap: () {
                                Clipboard.setData(ClipboardData(text: _msgEncryptedResultBase64!));
                                _showToast('Base64 ciphertext copied');
                              },
                              child: const Row(
                                children: [
                                  Icon(Icons.copy_rounded, size: 12, color: CyberTheme.neonCyan),
                                  SizedBox(width: 4),
                                  Text(
                                    'COPY',
                                    style: TextStyle(
                                      color: CyberTheme.neonCyan,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        SelectableText(
                          _msgEncryptedResultBase64!,
                          maxLines: 4,
                          style: const TextStyle(
                            color: CyberTheme.textPrimary,
                            fontSize: 10,
                            fontFamily: 'monospace',
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Section 2: Decrypt Card
          PrecisionGlassCard(
            variant: PrecisionCardVariant.normal,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.lock_open_rounded, size: 16, color: CyberTheme.quantumPurple),
                    SizedBox(width: 8),
                    Text(
                      'HYBRID KEM DECRYPTION & AEAD VERIFY',
                      style: TextStyle(
                        color: CyberTheme.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _msgCiphertextController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Ciphertext Payload (Base64 or Hex)',
                    hintText: 'Paste ciphertext...',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _msgDecryptKeystoreController,
                        decoration: const InputDecoration(
                          labelText: 'Keystore File (.kybe)',
                          prefixIcon: Icon(Icons.file_present_outlined, size: 16),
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
                          prefixIcon: Icon(Icons.password_rounded, size: 16),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _isDecryptingText ? null : _handleDecryptBytes,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CyberTheme.quantumPurple,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    textStyle: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.6),
                  ),
                  icon: _isDecryptingText
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.lock_open_rounded, size: 16),
                  label: Text(_isDecryptingText ? 'DECRYPTING...' : 'DECRYPT & VALIDATE AEAD'),
                ),
                if (_msgDecryptedPlaintext != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF061410),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: CyberTheme.neonGreen.withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.verified_user_rounded, color: CyberTheme.neonGreen, size: 14),
                            SizedBox(width: 6),
                            Text(
                              'POLY1305 AUTHENTICATION CONFIRMED (0-TAMPERING)',
                              style: TextStyle(
                                color: CyberTheme.neonGreen,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          _msgDecryptedPlaintext!,
                          style: const TextStyle(
                            color: CyberTheme.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Section 1: Stream Encrypt File
          PrecisionGlassCard(
            variant: PrecisionCardVariant.active,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.enhanced_encryption_rounded, size: 16, color: CyberTheme.neonCyan),
                    SizedBox(width: 8),
                    Text(
                      'LARGE FILE STREAM ENCRYPTION (STEALTH .DAT)',
                      style: TextStyle(
                        color: CyberTheme.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Encrypts arbitrary files in 64KB authenticated chunks. The container header has no fixed magic bytes and binds chunk sequence index into Poly1305 AAD to prevent truncation attacks.',
                  style: TextStyle(color: CyberTheme.textSecondary, fontSize: 11, height: 1.3),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _fileInputController,
                  decoration: const InputDecoration(
                    labelText: 'Source File Path',
                    prefixIcon: Icon(Icons.upload_file_rounded, size: 16),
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
                    prefixIcon: Icon(Icons.file_download_outlined, size: 16),
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _isEncryptingFile ? null : _handleEncryptFile,
                  icon: _isEncryptingFile
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                        )
                      : const Icon(Icons.enhanced_encryption_rounded, size: 16),
                  label: Text(_isEncryptingFile ? 'STREAMING...' : 'ENCRYPT FILE STREAM'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CyberTheme.neonCyan,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    textStyle: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.6),
                  ),
                ),
                if (_fileSampleHeaderBytes != null) ...[
                  const SizedBox(height: 14),
                  StealthHeaderInspector(
                    headerBytes: _fileSampleHeaderBytes,
                    title: 'STEALTH CONTAINER FILE HEADER (32 BYTES)',
                  ),
                ],
                if (_fileEncryptStatus != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: CyberTheme.bgObsidian,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: CyberTheme.borderSubtle),
                    ),
                    child: Text(
                      _fileEncryptStatus!,
                      style: const TextStyle(
                        color: CyberTheme.neonCyan,
                        fontSize: 11,
                        fontFamily: 'monospace',
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Section 2: Stream Decrypt File
          PrecisionGlassCard(
            variant: PrecisionCardVariant.normal,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.no_encryption_rounded, size: 16, color: CyberTheme.quantumPurple),
                    SizedBox(width: 8),
                    Text(
                      'LARGE FILE STREAM DECRYPTION & ANTI-TRUNCATION VERIFY',
                      style: TextStyle(
                        color: CyberTheme.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _fileDecryptInputController,
                  decoration: const InputDecoration(
                    labelText: 'Encrypted Container File (.dat)',
                    prefixIcon: Icon(Icons.file_present_rounded, size: 16),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _fileDecryptOutputController,
                  decoration: const InputDecoration(
                    labelText: 'Restored Output File Path',
                    prefixIcon: Icon(Icons.output_rounded, size: 16),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _fileKeystoreController,
                        decoration: const InputDecoration(
                          labelText: 'Keystore File (.kybe)',
                          prefixIcon: Icon(Icons.key_rounded, size: 16),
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
                          prefixIcon: Icon(Icons.lock_outline, size: 16),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _isDecryptingFile ? null : _handleDecryptFile,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CyberTheme.quantumPurple,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    textStyle: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.6),
                  ),
                  icon: _isDecryptingFile
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.no_encryption_rounded, size: 16),
                  label: Text(_isDecryptingFile ? 'STREAM DECRYPTING...' : 'DECRYPT FILE & VERIFY'),
                ),
                if (_fileDecryptStatus != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: CyberTheme.bgObsidian,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: CyberTheme.borderSubtle),
                    ),
                    child: Text(
                      _fileDecryptStatus!,
                      style: const TextStyle(
                        color: CyberTheme.neonGreen,
                        fontSize: 11,
                        fontFamily: 'monospace',
                        fontFeatures: [FontFeature.tabularFigures()],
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

  Widget _buildSecurityArchitectureCard() {
    return PrecisionGlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.shield_outlined, size: 14, color: CyberTheme.neonCyan),
              SizedBox(width: 8),
              Text(
                'SECURITY ARCHITECTURE',
                style: TextStyle(
                  color: CyberTheme.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildSpecRow('KEM', 'ML-KEM-1024 + X25519 (Hybrid)'),
          _buildSpecRow('KDF', 'HKDF-SHA3-256 (32B Session Key)'),
          _buildSpecRow('AEAD', 'XChaCha20Poly1305 (24B Nonce)'),
          _buildSpecRow('CHUNK', '64 KB Authenticated Chunks'),
          _buildSpecRow('AAD', '[chunk_idx: u64 LE || is_final: u8]'),
          _buildSpecRow('HEADER', '32B Blinded Salt (Zero Magic Bytes)'),
          _buildSpecRow('KEYSTORE', 'Argon2id (m=64MB, t=3, p=4)'),
        ],
      ),
    );
  }

  Widget _buildSpecRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: CyberTheme.textMuted.withValues(alpha: 0.8),
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              fontFamily: 'monospace',
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: CyberTheme.textSecondary,
              fontSize: 10,
              fontWeight: FontWeight.w600,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}
