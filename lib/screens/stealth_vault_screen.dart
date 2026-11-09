import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pqc_kybe/src/rust/api/pqc_api.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/m3_theme.dart';
import 'package:pqc_kybe/widgets/holographic_keycard.dart';
import 'package:pqc_kybe/widgets/stealth_header_inspector.dart';

enum VaultMode { memoryText, fileStream }

class StealthVaultScreen extends StatefulWidget {
  final IdentityState identityState;
  final LocaleState localeState;

  const StealthVaultScreen({
    super.key,
    required this.identityState,
    required this.localeState,
  });

  @override
  State<StealthVaultScreen> createState() => _StealthVaultScreenState();
}

class _StealthVaultScreenState extends State<StealthVaultScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  VaultMode _activeMode = VaultMode.memoryText;

  // Mode A: Text State
  final _msgPlaintextController = TextEditingController(
    text: 'Confidential Post-Quantum Payload: Target coordinates 48.8584° N, 2.2945° E.',
  );
  final _msgRecipientPkController = TextEditingController();
  final _msgCiphertextController = TextEditingController();
  final _msgDecryptKeystoreController = TextEditingController();
  final _msgDecryptPasswordController = TextEditingController();
  final _msgKeyfilePathController = TextEditingController();
  bool _msgUseKeyfile = false;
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
  final _fileKeyfilePathController = TextEditingController();
  bool _fileUseKeyfile = false;
  Uint8List? _fileSampleHeaderBytes;
  String? _fileEncryptStatus;
  String? _fileDecryptStatus;
  bool _isEncryptingFile = false;
  bool _isDecryptingFile = false;

  @override
  void initState() {
    super.initState();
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
    _msgPlaintextController.dispose();
    _msgRecipientPkController.dispose();
    _msgCiphertextController.dispose();
    _msgDecryptKeystoreController.dispose();
    _msgDecryptPasswordController.dispose();
    _msgKeyfilePathController.dispose();
    _fileInputController.dispose();
    _fileOutputController.dispose();
    _fileDecryptInputController.dispose();
    _fileDecryptOutputController.dispose();
    _fileKeystoreController.dispose();
    _filePasswordController.dispose();
    _fileKeyfilePathController.dispose();
    super.dispose();
  }

  Future<void> _handleEncryptBytes() async {
    final plaintext = _msgPlaintextController.text;
    final pkHex = _msgRecipientPkController.text.trim();

    if (plaintext.isEmpty) {
      _showToast(widget.localeState.isZh ? '明文内容不能为空' : 'Plaintext cannot be empty');
      return;
    }

    Uint8List? pkBytes;
    if (pkHex.isNotEmpty) {
      pkBytes = IdentityState.hexToBytes(pkHex);
    } else if (widget.identityState.hasIdentity) {
      pkBytes = widget.identityState.publicKeyBytes;
    }

    if (pkBytes == null || pkBytes.length != 1600) {
      _showToast(widget.localeState.isZh
          ? '接收方公钥格式无效'
          : 'Invalid recipient public key format');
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

      _showToast(widget.localeState.isZh
          ? '加密完成，耗时 ${sw.elapsedMilliseconds} ms (${ciphertext.length} 字节)'
          : 'Encrypted in ${sw.elapsedMilliseconds} ms (${ciphertext.length} bytes)');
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

    if (ctInput.isEmpty || keystorePath.isEmpty || password.isEmpty) {
      _showToast(widget.localeState.isZh ? '请填写密文、密钥库路径与口令' : 'Please fill all fields');
      return;
    }

    Uint8List? ctBytes;
    try {
      ctBytes = base64Decode(ctInput);
    } catch (_) {
      ctBytes = IdentityState.hexToBytes(ctInput);
    }

    if (ctBytes == null || ctBytes.length < 1632) {
      _showToast(widget.localeState.isZh
          ? '密文格式无效'
          : 'Invalid ciphertext format');
      return;
    }

    setState(() => _isDecryptingText = true);
    final sw = Stopwatch()..start();
    try {
      List<int> effectivePw = utf8.encode(password);
      if (_msgUseKeyfile) {
        final kfPath = _msgKeyfilePathController.text.trim();
        if (kfPath.isEmpty || !File(kfPath).existsSync()) {
          _showToast(widget.localeState.keyfileNotFound);
          return;
        }
        effectivePw = [...effectivePw, ...File(kfPath).readAsBytesSync()];
      }
      _msgDecryptPasswordController.clear();

      final decryptedBytes = await decryptBytes(
        keystorePath: keystorePath,
        password: effectivePw,
        ciphertext: ctBytes,
      );
      sw.stop();

      final recovered = utf8.decode(decryptedBytes);
      setState(() {
        _msgDecryptedPlaintext = recovered;
      });

      _showToast(widget.localeState.isZh
          ? '解密成功，Poly1305 验签通过，耗时 ${sw.elapsedMilliseconds} ms'
          : 'Decrypted & Poly1305 tag verified in ${sw.elapsedMilliseconds} ms');
    } catch (e) {
      final msg = e.toString();
      final isUnlockErr = msg.contains('unlock keystore') || msg.contains('InvalidPassword');
      _showToast(widget.localeState.isZh
          ? (isUnlockErr ? '密钥库解锁失败：口令不正确或文件损坏' : '解密失败：密文损坏或格式无效')
          : (isUnlockErr ? 'Failed to unlock keystore: incorrect password' : 'Decryption failed: corrupted or invalid ciphertext'));
    } finally {
      if (mounted) setState(() => _isDecryptingText = false);
    }
  }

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
      _showToast(widget.localeState.isZh
          ? '接收方公钥格式无效'
          : 'Invalid recipient public key format');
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

      Uint8List? header;
      if (outFile.existsSync() && size >= 32) {
        final raf = outFile.openSync(mode: FileMode.read);
        header = raf.readSync(32);
        raf.closeSync();
      }

      setState(() {
        _fileSampleHeaderBytes = header;
        _fileEncryptStatus = widget.localeState.isZh
            ? '✅ 加密成功，耗时 ${sw.elapsedMilliseconds} ms ($size 字节)\n文件头: 32B Salt + 1600B 盲化密文\nAEAD: 64KB 分块，严格绑定 [chunk_idx || is_final] AAD'
            : '✅ Encrypted in ${sw.elapsedMilliseconds} ms ($size bytes)\nHeader: 32B Salt + 1600B Blinded HybridCiphertext\nAEAD: 64KB Chunks with AAD [chunk_idx || is_final]';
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

    if (!File(inPath).existsSync() || keystorePath.isEmpty || password.isEmpty) {
      _showToast(widget.localeState.isZh ? '请检查文件路径与口令' : 'Please check input file and password');
      return;
    }

    setState(() => _isDecryptingFile = true);
    final sw = Stopwatch()..start();
    try {
      List<int> effectivePw = utf8.encode(password);
      if (_fileUseKeyfile) {
        final kfPath = _fileKeyfilePathController.text.trim();
        if (kfPath.isEmpty || !File(kfPath).existsSync()) {
          _showToast(widget.localeState.keyfileNotFound);
          return;
        }
        effectivePw = [...effectivePw, ...File(kfPath).readAsBytesSync()];
      }
      _filePasswordController.clear();

      await decryptFile(
        keystorePath: keystorePath,
        password: effectivePw,
        inputPath: inPath,
        outputPath: outPath,
      );
      sw.stop();

      final outFile = File(outPath);
      final size = outFile.existsSync() ? outFile.lengthSync() : 0;

      setState(() {
        _fileDecryptStatus = widget.localeState.isZh
            ? '✅ Poly1305 AEAD 认证还原成功，耗时 ${sw.elapsedMilliseconds} ms ($size 字节)\n全部分块次序与防截断校验全部通过。'
            : '✅ Poly1305 AEAD authenticated & restored in ${sw.elapsedMilliseconds} ms ($size bytes)\nFull chunk order & anti-truncation verified.';
      });
    } catch (e) {
      final msg = e.toString();
      final isUnlockErr = msg.contains('unlock keystore') || msg.contains('InvalidPassword');
      setState(() => _fileDecryptStatus = widget.localeState.isZh
          ? (isUnlockErr ? '❌ 密钥库解锁失败：口令不正确或文件损坏' : '❌ 文件解密失败：密文损坏或格式无效')
          : (isUnlockErr ? '❌ Failed to unlock keystore: incorrect password' : '❌ File decryption failed: corrupted or invalid ciphertext'));
    } finally {
      if (mounted) setState(() => _isDecryptingFile = false);
    }
  }

  void _showToast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = widget.localeState;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 920;

        if (isWide) {
          // Bento Master-Detail Layout
          return Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left Column: Keycard & Security Architecture
                SizedBox(
                  width: 380,
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        HolographicKeycard(
                          identityState: widget.identityState,
                          localeState: l10n,
                        ),
                        const SizedBox(height: 16),
                        _buildSecurityArchitectureCard(context),
                      ],
                    ),
                  ),
                ),

                const SizedBox(width: 20),

                // Right Column: Active Vault Form
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildModeSwitcher(context),
                        const SizedBox(height: 16),
                        _activeMode == VaultMode.memoryText
                            ? _buildTextVaultCard(context)
                            : _buildFileVaultCard(context),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        } else {
          // Narrow Screen Single Column Flow
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HolographicKeycard(
                  identityState: widget.identityState,
                  localeState: l10n,
                ),
                const SizedBox(height: 16),
                _buildModeSwitcher(context),
                const SizedBox(height: 16),
                _activeMode == VaultMode.memoryText
                    ? _buildTextVaultCard(context)
                    : _buildFileVaultCard(context),
                const SizedBox(height: 16),
                _buildSecurityArchitectureCard(context),
              ],
            ),
          );
        }
      },
    );
  }

  Widget _buildModeSwitcher(BuildContext context) {
    final l10n = widget.localeState;

    return SegmentedButton<VaultMode>(
      segments: [
        ButtonSegment(
          value: VaultMode.memoryText,
          icon: const Icon(Icons.code_rounded, size: 16),
          label: Text(l10n.tabModeA),
        ),
        ButtonSegment(
          value: VaultMode.fileStream,
          icon: const Icon(Icons.folder_zip_outlined, size: 16),
          label: Text(l10n.tabModeB),
        ),
      ],
      selected: {_activeMode},
      onSelectionChanged: (set) {
        setState(() => _activeMode = set.first);
      },
    );
  }

  Widget _buildTextVaultCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = widget.localeState;
    final plaintext = _msgPlaintextController.text;
    final b64Len = _msgEncryptedResultBase64?.length ?? 0;

    return Column(
      children: [
        // Encrypt Card
        Card(
          color: colorScheme.surfaceContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.lock_rounded, size: 18, color: colorScheme.primary),
                        const SizedBox(width: 8),
                        Text(
                          l10n.hybridKemEncryptTitle,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '${plaintext.length} ${l10n.charsLabel} ${utf8.encode(plaintext).length} ${l10n.bytesLabel}',
                      style: M3Theme.mono(
                        context,
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _msgPlaintextController,
                  maxLines: 3,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: l10n.plaintextLabel,
                    hintText: l10n.plaintextHint,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _msgRecipientPkController,
                  decoration: InputDecoration(
                    labelText: l10n.recipientPkLabel,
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
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _isEncryptingText ? null : _handleEncryptBytes,
                  icon: _isEncryptingText
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.lock_rounded, size: 18),
                  label: Text(_isEncryptingText ? l10n.encrypting : l10n.encryptData),
                ),
                if (_msgEncryptedResultBase64 != null) ...[
                  const SizedBox(height: 16),
                  StealthHeaderInspector(
                    headerBytes: _msgCiphertextRawBytes?.sublist(0, 32),
                    localeState: l10n,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${l10n.ciphertextBase64} $b64Len CHARS):',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            InkWell(
                              onTap: () {
                                Clipboard.setData(ClipboardData(text: _msgEncryptedResultBase64!));
                                _showToast('Base64 copied');
                              },
                              child: Row(
                                children: [
                                  Icon(Icons.copy_rounded, size: 12, color: colorScheme.primary),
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
                          ],
                        ),
                        const SizedBox(height: 6),
                        SelectableText(
                          _msgEncryptedResultBase64!,
                          maxLines: 4,
                          style: M3Theme.mono(context, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        const SizedBox(height: 16),

        // Decrypt Card
        Card(
          color: colorScheme.surfaceContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.lock_open_rounded, size: 18, color: colorScheme.secondary),
                    const SizedBox(width: 8),
                    Text(
                      l10n.hybridKemDecryptTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _msgCiphertextController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: l10n.ciphertextPayloadLabel,
                    hintText: l10n.ciphertextPayloadHint,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _msgDecryptKeystoreController,
                        decoration: InputDecoration(
                          labelText: l10n.keystoreOutputFile,
                          prefixIcon: const Icon(Icons.file_present_outlined, size: 18),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _msgDecryptPasswordController,
                        obscureText: true,
                        decoration: InputDecoration(
                          labelText: l10n.unlockPassword,
                          prefixIcon: const Icon(Icons.password_rounded, size: 18),
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.identityState.knownKeystores.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: widget.identityState.knownKeystores.map((path) {
                      final isSelected = _msgDecryptKeystoreController.text == path;
                      return ActionChip(
                        avatar: const Icon(Icons.history_rounded, size: 14),
                        label: Text(
                          path,
                          style: M3Theme.mono(
                            context,
                            fontSize: 10,
                            color: isSelected ? colorScheme.primary : null,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                        backgroundColor: isSelected ? colorScheme.primaryContainer : null,
                        onPressed: () => setState(() => _msgDecryptKeystoreController.text = path),
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 4),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _msgUseKeyfile,
                  title: Text(
                    l10n.useKeyfileOption,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                  ),
                  onChanged: (val) => setState(() => _msgUseKeyfile = val ?? false),
                ),
                if (_msgUseKeyfile) ...[
                  const SizedBox(height: 4),
                  TextField(
                    controller: _msgKeyfilePathController,
                    decoration: InputDecoration(
                      labelText: l10n.keyfilePathLabel,
                      prefixIcon: const Icon(Icons.vpn_key_rounded, size: 18),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton.tonalIcon(
                  onPressed: _isDecryptingText ? null : _handleDecryptBytes,
                  icon: _isDecryptingText
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.lock_open_rounded, size: 18),
                  label: Text(_isDecryptingText ? l10n.decrypting : l10n.decryptData),
                ),
                if (_msgDecryptedPlaintext != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: colorScheme.primary.withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.verified_user_rounded, color: colorScheme.primary, size: 16),
                            const SizedBox(width: 6),
                            Text(
                              l10n.poly1305Confirmed,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          _msgDecryptedPlaintext!,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurface,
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
        ),
      ],
    );
  }

  Widget _buildFileVaultCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = widget.localeState;

    return Column(
      children: [
        // Stream Encrypt Card
        Card(
          color: colorScheme.surfaceContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.enhanced_encryption_rounded, size: 18, color: colorScheme.primary),
                    const SizedBox(width: 8),
                    Text(
                      l10n.streamEncryptTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.streamEncryptDesc,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _fileInputController,
                  decoration: InputDecoration(
                    labelText: l10n.sourceFilePath,
                    prefixIcon: const Icon(Icons.upload_file_rounded, size: 18),
                  ),
                  onChanged: (val) {
                    if (val.isNotEmpty) {
                      _fileOutputController.text = '$val.dat';
                    }
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _fileOutputController,
                  decoration: InputDecoration(
                    labelText: l10n.targetStealthFile,
                    prefixIcon: const Icon(Icons.file_download_outlined, size: 18),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _isEncryptingFile ? null : _handleEncryptFile,
                  icon: _isEncryptingFile
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.enhanced_encryption_rounded, size: 18),
                  label: Text(_isEncryptingFile ? l10n.streaming : l10n.encryptFileStream),
                ),
                if (_fileSampleHeaderBytes != null) ...[
                  const SizedBox(height: 16),
                  StealthHeaderInspector(
                    headerBytes: _fileSampleHeaderBytes,
                    localeState: l10n,
                  ),
                ],
                if (_fileEncryptStatus != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _fileEncryptStatus!,
                      style: M3Theme.mono(context, fontSize: 11),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        const SizedBox(height: 16),

        // Stream Decrypt Card
        Card(
          color: colorScheme.surfaceContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.no_encryption_rounded, size: 18, color: colorScheme.secondary),
                    const SizedBox(width: 8),
                    Text(
                      l10n.streamDecryptTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _fileDecryptInputController,
                  decoration: InputDecoration(
                    labelText: l10n.encryptedContainerFile,
                    prefixIcon: const Icon(Icons.file_present_rounded, size: 18),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _fileDecryptOutputController,
                  decoration: InputDecoration(
                    labelText: l10n.restoredOutputFile,
                    prefixIcon: const Icon(Icons.output_rounded, size: 18),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _fileKeystoreController,
                        decoration: InputDecoration(
                          labelText: l10n.keystoreOutputFile,
                          prefixIcon: const Icon(Icons.key_rounded, size: 18),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _filePasswordController,
                        obscureText: true,
                        decoration: InputDecoration(
                          labelText: l10n.masterPassword,
                          prefixIcon: const Icon(Icons.lock_outline, size: 18),
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.identityState.knownKeystores.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: widget.identityState.knownKeystores.map((path) {
                      final isSelected = _fileKeystoreController.text == path;
                      return ActionChip(
                        avatar: const Icon(Icons.history_rounded, size: 14),
                        label: Text(
                          path,
                          style: M3Theme.mono(
                            context,
                            fontSize: 10,
                            color: isSelected ? colorScheme.primary : null,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                        backgroundColor: isSelected ? colorScheme.primaryContainer : null,
                        onPressed: () => setState(() => _fileKeystoreController.text = path),
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 4),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _fileUseKeyfile,
                  title: Text(
                    l10n.useKeyfileOption,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                  ),
                  onChanged: (val) => setState(() => _fileUseKeyfile = val ?? false),
                ),
                if (_fileUseKeyfile) ...[
                  const SizedBox(height: 4),
                  TextField(
                    controller: _fileKeyfilePathController,
                    decoration: InputDecoration(
                      labelText: l10n.keyfilePathLabel,
                      prefixIcon: const Icon(Icons.vpn_key_rounded, size: 18),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton.tonalIcon(
                  onPressed: _isDecryptingFile ? null : _handleDecryptFile,
                  icon: _isDecryptingFile
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.no_encryption_rounded, size: 18),
                  label: Text(_isDecryptingFile ? l10n.streamDecrypting : l10n.decryptFileAndVerify),
                ),
                if (_fileDecryptStatus != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _fileDecryptStatus!,
                      style: M3Theme.mono(context, fontSize: 11),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSecurityArchitectureCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = widget.localeState;

    return Card(
      color: colorScheme.surfaceContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.shield_outlined, size: 18, color: colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  l10n.securityArchitecture,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _buildSpecRow(context, 'KEM', 'ML-KEM-1024 + X25519 (Hybrid)'),
            _buildSpecRow(context, 'KDF', 'HKDF-SHA3-256 (32B Session Key)'),
            _buildSpecRow(context, 'AEAD', 'XChaCha20Poly1305 (24B Nonce)'),
            _buildSpecRow(context, 'CHUNK', '64 KB Authenticated Chunks'),
            _buildSpecRow(context, 'AAD', '[chunk_idx: u64 LE || is_final: u8]'),
            _buildSpecRow(context, 'HEADER', '32B Blinded Salt (Zero Magic Bytes)'),
            _buildSpecRow(context, 'KEYSTORE', 'Argon2id (m=64MB, t=3, p=4)'),
          ],
        ),
      ),
    );
  }

  Widget _buildSpecRow(BuildContext context, String label, String value) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: M3Theme.mono(
              context,
              fontSize: 11,
              color: colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
