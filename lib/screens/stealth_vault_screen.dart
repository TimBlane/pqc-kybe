import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pqc_kybe/services/file_dialog_helper.dart';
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
  final _msgPlaintextController = TextEditingController();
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
  final _fileInputController = TextEditingController();
  final _fileOutputController = TextEditingController();
  final _fileDecryptInputController = TextEditingController();
  final _fileDecryptOutputController = TextEditingController();
  final _fileKeystoreController = TextEditingController();
  final _filePasswordController = TextEditingController();
  final _fileKeyfilePathController = TextEditingController();
  bool _hasCustomEncryptOutput = false;
  bool _hasCustomDecryptOutput = false;
  String? _lastSyncedPkHex;
  String? _lastSyncedKeystorePath;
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
      final ksPath = widget.identityState.keystorePath ?? '';
      FileDialogHelper.registerKnownPath(ksPath);
      final displayKs = FileDialogHelper.displayLabelFor(ksPath);
      final lastDisplayKs = _lastSyncedKeystorePath == null
          ? null
          : FileDialogHelper.displayLabelFor(_lastSyncedKeystorePath!);
      if (_msgRecipientPkController.text.isEmpty || _msgRecipientPkController.text == _lastSyncedPkHex) {
        _msgRecipientPkController.text = pkHex;
      }
      if (_msgDecryptKeystoreController.text.isEmpty ||
          _msgDecryptKeystoreController.text == _lastSyncedKeystorePath ||
          _msgDecryptKeystoreController.text == lastDisplayKs) {
        _msgDecryptKeystoreController.text = displayKs;
      }
      if (_fileKeystoreController.text.isEmpty ||
          _fileKeystoreController.text == _lastSyncedKeystorePath ||
          _fileKeystoreController.text == lastDisplayKs) {
        _fileKeystoreController.text = displayKs;
      }
      _lastSyncedPkHex = pkHex;
      _lastSyncedKeystorePath = ksPath;
    }
  }

  static String _suggestRestoredPath(String encryptedPath) {
    if (encryptedPath.endsWith('.dat') && encryptedPath.length > 4) {
      return encryptedPath.substring(0, encryptedPath.length - 4);
    }
    return '$encryptedPath.restored';
  }

  Future<void> _pickMsgDecryptKeystore() async {
    final picked = await FileDialogHelper.pickKeystoreOpen(
      currentPath: _msgDecryptKeystoreController.text,
    );
    if (picked != null && mounted) {
      setState(() => _msgDecryptKeystoreController.text = picked);
    }
  }

  Future<void> _pickKeyfileInto(TextEditingController controller) async {
    final picked = await FileDialogHelper.pickKeyfileOpen(
      currentPath: controller.text,
    );
    if (picked == null || !mounted) return;
    final status = FileDialogHelper.validateKeyfile(picked);
    if (status != KeyfileValidationResult.valid) {
      _showToast(widget.localeState.keyfileErrorMessage(status));
      return;
    }
    setState(() => controller.text = picked);
  }

  Future<void> _pickMsgDecryptKeyfile() => _pickKeyfileInto(_msgKeyfilePathController);

  Future<void> _pickFileEncryptInput() async {
    final picked = await FileDialogHelper.pickAnyInputFile(
      currentPath: _fileInputController.text,
    );
    if (picked != null && mounted) {
      setState(() {
        _fileInputController.text = picked;
        if (!_hasCustomEncryptOutput || _fileOutputController.text.trim().isEmpty) {
          final suggested = FileDialogHelper.suggestEncryptedOutputPath(picked);
          if (suggested != null) {
            _fileOutputController.text = suggested;
          }
        }
      });
    }
  }

  Future<void> _pickFileEncryptOutput() async {
    final inPath = _fileInputController.text.trim();
    final suggested = inPath.isNotEmpty
        ? '${inPath.split(RegExp(r'[/\\]')).last}.dat'
        : 'encrypted_vault.dat';
    final picked = await FileDialogHelper.pickStealthContainerSave(
      currentPath: _fileOutputController.text.isNotEmpty ? _fileOutputController.text : inPath,
      suggestedName: suggested,
    );
    if (picked != null && mounted) {
      setState(() {
        _fileOutputController.text = picked;
        _hasCustomEncryptOutput = true;
      });
    }
  }

  Future<void> _pickFileDecryptInput() async {
    final picked = await FileDialogHelper.pickStealthContainerOpen(
      currentPath: _fileDecryptInputController.text,
    );
    if (picked != null && mounted) {
      setState(() {
        _fileDecryptInputController.text = picked;
        if (!_hasCustomDecryptOutput || _fileDecryptOutputController.text.trim().isEmpty) {
          final suggested = FileDialogHelper.suggestRestoredOutputPath(picked);
          if (suggested != null) {
            _fileDecryptOutputController.text = suggested;
          }
        }
      });
    }
  }

  Future<void> _pickFileDecryptOutput() async {
    final inPath = _fileDecryptInputController.text.trim();
    final suggestedPath = inPath.isNotEmpty ? _suggestRestoredPath(inPath) : 'restored_output';
    final suggestedName = suggestedPath.split(RegExp(r'[/\\]')).last;
    final picked = await FileDialogHelper.pickRestoredOutputSave(
      currentPath: _fileDecryptOutputController.text.isNotEmpty
          ? _fileDecryptOutputController.text
          : inPath,
      suggestedName: suggestedName,
    );
    if (picked != null && mounted) {
      setState(() {
        _fileDecryptOutputController.text = picked;
        _hasCustomDecryptOutput = true;
      });
    }
  }

  Future<void> _pickFileDecryptKeystore() async {
    final picked = await FileDialogHelper.pickKeystoreOpen(
      currentPath: _fileKeystoreController.text,
    );
    if (picked != null && mounted) {
      setState(() => _fileKeystoreController.text = picked);
    }
  }

  Future<void> _pickFileDecryptKeyfile() => _pickKeyfileInto(_fileKeyfilePathController);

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
    final keystorePath = FileDialogHelper.resolveReadablePath(
      _msgDecryptKeystoreController.text,
      knownPaths: widget.identityState.knownKeystores,
    );
    final password = _msgDecryptPasswordController.text;

    if (ctInput.isEmpty || keystorePath.isEmpty || password.isEmpty) {
      _showToast(widget.localeState.isZh ? '请填写密文、密钥库路径与口令' : 'Please fill all fields');
      return;
    }
    if (!File(keystorePath).existsSync()) {
      _showToast(widget.localeState.keystoreNotFound);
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

    String? keyfilePath;
    if (_msgUseKeyfile) {
      final kfPath = _msgKeyfilePathController.text.trim();
      final kfStatus = FileDialogHelper.validateKeyfile(kfPath);
      if (kfStatus != KeyfileValidationResult.valid) {
        _showToast(widget.localeState.keyfileErrorMessage(kfStatus));
        return;
      }
      keyfilePath = FileDialogHelper.resolveReadablePath(kfPath);
    }

    setState(() => _isDecryptingText = true);
    final sw = Stopwatch()..start();
    try {
      _msgDecryptPasswordController.clear();

      final decryptedBytes = await decryptBytes(
        keystorePath: keystorePath,
        password: utf8.encode(password),
        keyfilePath: keyfilePath,
        ciphertext: ctBytes,
      );
      sw.stop();

      final recovered = utf8.decode(decryptedBytes);
      setState(() {
        _msgDecryptedPlaintext = recovered;
      });

      _showToast(widget.localeState.isZh
          ? '解密成功，完整性认证通过，耗时 ${sw.elapsedMilliseconds} ms'
          : 'Decrypted & integrity verified in ${sw.elapsedMilliseconds} ms');
    } catch (e) {
      final msg = e.toString();
      final isKeyfileErr = msg.contains('Invalid keyfile');
      final isUnlockErr = msg.contains('unlock keystore') || msg.contains('InvalidPassword');
      _showToast(isKeyfileErr
          ? widget.localeState.keyfileInvalidFormat
          : widget.localeState.isZh
              ? (isUnlockErr ? '密钥库解锁失败：口令不正确或文件损坏' : '解密失败：密文损坏或格式无效')
              : (isUnlockErr ? 'Failed to unlock keystore: incorrect password' : 'Decryption failed: corrupted or invalid ciphertext'));
    } finally {
      if (mounted) setState(() => _isDecryptingText = false);
    }
  }

  Future<void> _handleEncryptFile() async {
    final inPath = FileDialogHelper.resolveReadablePath(_fileInputController.text);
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

    if (inPath.isEmpty || !File(inPath).existsSync()) {
      _showToast(widget.localeState.sourceFileNotFound);
      return;
    }

    var targetOutPath = outPath;
    if (targetOutPath.isEmpty) {
      final picked = await FileDialogHelper.pickStealthContainerSave(
        currentPath: inPath,
        suggestedName: '${inPath.split(RegExp(r'[/\\]')).last}.dat',
      );
      if (picked == null || picked.trim().isEmpty) return;
      targetOutPath = picked.trim();
      if (mounted) {
        setState(() {
          _fileOutputController.text = targetOutPath;
          _hasCustomEncryptOutput = true;
        });
      }
    }

    setState(() => _isEncryptingFile = true);
    final sw = Stopwatch()..start();
    try {
      targetOutPath = await FileDialogHelper.resolveWritablePath(targetOutPath);
      await encryptFile(
        recipientPublicKeyBytes: pkBytes,
        inputPath: inPath,
        outputPath: targetOutPath,
      );
      await FileDialogHelper.finalizeSavedFile(targetOutPath);
      sw.stop();

      final outFile = File(targetOutPath);
      final size = outFile.existsSync() ? outFile.lengthSync() : 0;

      Uint8List? header;
      if (outFile.existsSync() && size >= 32) {
        final raf = outFile.openSync(mode: FileMode.read);
        header = raf.readSync(32);
        raf.closeSync();
      }

      setState(() {
        final outDisplay = FileDialogHelper.displayLabelFor(targetOutPath);
        _fileSampleHeaderBytes = header;
        _fileEncryptStatus = widget.localeState.isZh
            ? '✅ 加密成功，耗时 ${sw.elapsedMilliseconds} ms ($size 字节)\n文件头: 随机盐盲化封装，无特征魔数\n完整性: 分块认证保护'
            : '✅ Encrypted in ${sw.elapsedMilliseconds} ms ($size bytes)\nHeader: Random salt blinded, zero magic bytes\nIntegrity: Authenticated stream chunks';
        _fileDecryptInputController.text = outDisplay;
        if (!_hasCustomDecryptOutput || _fileDecryptOutputController.text.trim().isEmpty) {
          final suggested = FileDialogHelper.suggestRestoredOutputPath(outDisplay);
          if (suggested != null) {
            _fileDecryptOutputController.text = suggested;
          }
        }
      });
    } catch (e) {
      setState(() => _fileEncryptStatus = '❌ File encryption failed: $e');
    } finally {
      if (mounted) setState(() => _isEncryptingFile = false);
    }
  }

  Future<void> _handleDecryptFile() async {
    final inPath = FileDialogHelper.resolveReadablePath(_fileDecryptInputController.text);
    final outPath = _fileDecryptOutputController.text.trim();
    final keystorePath = FileDialogHelper.resolveReadablePath(
      _fileKeystoreController.text,
      knownPaths: widget.identityState.knownKeystores,
    );
    final password = _filePasswordController.text;

    if (inPath.isEmpty || !File(inPath).existsSync()) {
      _showToast(widget.localeState.encryptedFileNotFound);
      return;
    }
    if (keystorePath.isEmpty || !File(keystorePath).existsSync()) {
      _showToast(widget.localeState.keystoreNotFound);
      return;
    }
    if (password.isEmpty) {
      _showToast(widget.localeState.passwordEmpty);
      return;
    }

    var targetOutPath = outPath;
    if (targetOutPath.isEmpty) {
      final suggested = _suggestRestoredPath(inPath).split(RegExp(r'[/\\]')).last;
      final picked = await FileDialogHelper.pickRestoredOutputSave(
        currentPath: inPath,
        suggestedName: suggested,
      );
      if (picked == null || picked.trim().isEmpty) return;
      targetOutPath = picked.trim();
      if (mounted) {
        setState(() {
          _fileDecryptOutputController.text = targetOutPath;
          _hasCustomDecryptOutput = true;
        });
      }
    }

    String? keyfilePath;
    if (_fileUseKeyfile) {
      final kfPath = _fileKeyfilePathController.text.trim();
      final kfStatus = FileDialogHelper.validateKeyfile(kfPath);
      if (kfStatus != KeyfileValidationResult.valid) {
        _showToast(widget.localeState.keyfileErrorMessage(kfStatus));
        return;
      }
      keyfilePath = FileDialogHelper.resolveReadablePath(kfPath);
    }

    setState(() => _isDecryptingFile = true);
    final sw = Stopwatch()..start();
    try {
      _filePasswordController.clear();
      targetOutPath = await FileDialogHelper.resolveWritablePath(targetOutPath);

      await decryptFile(
        keystorePath: keystorePath,
        password: utf8.encode(password),
        keyfilePath: keyfilePath,
        inputPath: inPath,
        outputPath: targetOutPath,
      );
      await FileDialogHelper.finalizeSavedFile(targetOutPath);
      sw.stop();

      final outFile = File(targetOutPath);
      final size = outFile.existsSync() ? outFile.lengthSync() : 0;

      setState(() {
        _fileDecryptStatus = widget.localeState.isZh
            ? '✅ 完整性认证通过并还原成功，耗时 ${sw.elapsedMilliseconds} ms ($size 字节)\n全部分块次序与防截断校验通过。'
            : '✅ Integrity verified & restored in ${sw.elapsedMilliseconds} ms ($size bytes)\nChunk order & anti-truncation checks passed.';
      });
    } catch (e) {
      final msg = e.toString();
      final isKeyfileErr = msg.contains('Invalid keyfile');
      final isUnlockErr = msg.contains('unlock keystore') || msg.contains('InvalidPassword');
      setState(() => _fileDecryptStatus = isKeyfileErr
          ? '❌ ${widget.localeState.keyfileInvalidFormat}'
          : widget.localeState.isZh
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(Icons.lock_rounded, size: 18, color: colorScheme.primary),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              l10n.hybridKemEncryptTitle,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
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
                    suffixIcon: plaintext.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () => setState(() => _msgPlaintextController.clear()),
                          )
                        : null,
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
                    Expanded(
                      child: Text(
                        l10n.hybridKemDecryptTitle,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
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
                TextField(
                  controller: _msgDecryptKeystoreController,
                  decoration: InputDecoration(
                    labelText: l10n.keystoreSelectFile,
                    hintText: l10n.loadPathHint,
                    prefixIcon: const Icon(Icons.key_outlined, size: 18),
                    suffixIcon: IconButton(
                      tooltip: l10n.browseFile,
                      icon: const Icon(Icons.file_open_outlined, size: 18),
                      onPressed: _pickMsgDecryptKeystore,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _msgDecryptPasswordController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: l10n.unlockPassword,
                    prefixIcon: const Icon(Icons.password_rounded, size: 18),
                  ),
                ),
                if (widget.identityState.knownKeystores.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: widget.identityState.knownKeystores.map((path) {
                      final display = FileDialogHelper.displayLabelFor(path);
                      final isSelected =
                          FileDialogHelper.resolveReadablePath(_msgDecryptKeystoreController.text) ==
                                  path ||
                              _msgDecryptKeystoreController.text == display;
                      return ActionChip(
                        avatar: const Icon(Icons.history_rounded, size: 14),
                        label: Text(
                          display,
                          style: M3Theme.mono(
                            context,
                            fontSize: 10,
                            color: isSelected ? colorScheme.primary : null,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                        backgroundColor: isSelected ? colorScheme.primaryContainer : null,
                        onPressed: () =>
                            setState(() => _msgDecryptKeystoreController.text = display),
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
                      hintText: l10n.keyfilePathHint,
                      prefixIcon: const Icon(Icons.vpn_key_rounded, size: 18),
                      suffixIcon: IconButton(
                        tooltip: l10n.browseFile,
                        icon: const Icon(Icons.file_open_outlined, size: 18),
                        onPressed: _pickMsgDecryptKeyfile,
                      ),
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
                            Expanded(
                              child: Text(
                                l10n.poly1305Confirmed,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: colorScheme.primary,
                                ),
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
                    Expanded(
                      child: Text(
                        l10n.streamEncryptTitle,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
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
                    hintText: l10n.sourceFileHint,
                    prefixIcon: const Icon(Icons.upload_file_rounded, size: 18),
                    suffixIcon: IconButton(
                      tooltip: l10n.browseFile,
                      icon: const Icon(Icons.file_open_outlined, size: 18),
                      onPressed: _pickFileEncryptInput,
                    ),
                  ),
                  onChanged: (val) {
                    final trimmed = val.trim();
                    if (trimmed.isNotEmpty && !_hasCustomEncryptOutput) {
                      _fileOutputController.text = '$trimmed.dat';
                    }
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _fileOutputController,
                  onChanged: (val) => _hasCustomEncryptOutput = val.trim().isNotEmpty,
                  decoration: InputDecoration(
                    labelText: l10n.targetStealthFile,
                    hintText: l10n.targetStealthHint,
                    prefixIcon: const Icon(Icons.file_download_outlined, size: 18),
                    suffixIcon: IconButton(
                      tooltip: l10n.chooseSaveLocation,
                      icon: const Icon(Icons.save_as_outlined, size: 18),
                      onPressed: _pickFileEncryptOutput,
                    ),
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
                    Expanded(
                      child: Text(
                        l10n.streamDecryptTitle,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _fileDecryptInputController,
                  onChanged: (val) {
                    final trimmed = val.trim();
                    if (trimmed.isNotEmpty && !_hasCustomDecryptOutput) {
                      _fileDecryptOutputController.text = _suggestRestoredPath(trimmed);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: l10n.encryptedContainerFile,
                    hintText: l10n.encryptedContainerHint,
                    prefixIcon: const Icon(Icons.file_present_rounded, size: 18),
                    suffixIcon: IconButton(
                      tooltip: l10n.browseFile,
                      icon: const Icon(Icons.file_open_outlined, size: 18),
                      onPressed: _pickFileDecryptInput,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _fileDecryptOutputController,
                  onChanged: (val) => _hasCustomDecryptOutput = val.trim().isNotEmpty,
                  decoration: InputDecoration(
                    labelText: l10n.restoredOutputFile,
                    hintText: l10n.restoredOutputHint,
                    prefixIcon: const Icon(Icons.output_rounded, size: 18),
                    suffixIcon: IconButton(
                      tooltip: l10n.chooseSaveLocation,
                      icon: const Icon(Icons.save_as_outlined, size: 18),
                      onPressed: _pickFileDecryptOutput,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _fileKeystoreController,
                  decoration: InputDecoration(
                    labelText: l10n.keystoreSelectFile,
                    hintText: l10n.loadPathHint,
                    prefixIcon: const Icon(Icons.key_rounded, size: 18),
                    suffixIcon: IconButton(
                      tooltip: l10n.browseFile,
                      icon: const Icon(Icons.file_open_outlined, size: 18),
                      onPressed: _pickFileDecryptKeystore,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _filePasswordController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: l10n.masterPassword,
                    prefixIcon: const Icon(Icons.lock_outline, size: 18),
                  ),
                ),
                if (widget.identityState.knownKeystores.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: widget.identityState.knownKeystores.map((path) {
                      final display = FileDialogHelper.displayLabelFor(path);
                      final isSelected =
                          FileDialogHelper.resolveReadablePath(_fileKeystoreController.text) ==
                                  path ||
                              _fileKeystoreController.text == display;
                      return ActionChip(
                        avatar: const Icon(Icons.history_rounded, size: 14),
                        label: Text(
                          display,
                          style: M3Theme.mono(
                            context,
                            fontSize: 10,
                            color: isSelected ? colorScheme.primary : null,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                        backgroundColor: isSelected ? colorScheme.primaryContainer : null,
                        onPressed: () => setState(() => _fileKeystoreController.text = display),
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
                      hintText: l10n.keyfilePathHint,
                      prefixIcon: const Icon(Icons.vpn_key_rounded, size: 18),
                      suffixIcon: IconButton(
                        tooltip: l10n.browseFile,
                        icon: const Icon(Icons.file_open_outlined, size: 18),
                        onPressed: _pickFileDecryptKeyfile,
                      ),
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
            _buildSpecRow(context, 'KEM', 'ML-KEM-1024 + X25519'),
            _buildSpecRow(context, 'KDF', 'HKDF-SHA3-256'),
            _buildSpecRow(context, 'AEAD', 'XChaCha20-Poly1305'),
            _buildSpecRow(context, 'STREAM', 'Authenticated Stream Chunks'),
            _buildSpecRow(context, 'AAD', '[chunk_idx: u64 LE || is_final: u8]'),
            _buildSpecRow(context, 'HEADER', '32B Blinded Salt'),
            _buildSpecRow(context, 'KEYSTORE', 'Argon2id'),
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
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: M3Theme.mono(
                context,
                fontSize: 11,
                color: colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
