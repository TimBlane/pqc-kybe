import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:pqc_kybe/services/file_dialog_helper.dart';
import 'package:pqc_kybe/src/rust/api/pqc_api.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/m3_theme.dart';
import 'package:pqc_kybe/widgets/hex_matrix_display.dart';
import 'package:pqc_kybe/widgets/holographic_keycard.dart';
import 'package:pqc_kybe/widgets/lattice_canvas.dart';

enum IdentityActionTab { forge, load }

enum ProtectionScheme {
  strongPassphrase, // 方案 A: 高强度口令 (≥12位)
  twoFactorKeyfile, // 方案 B: 双因子密钥文件 (口令 + Keyfile)
}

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

class _EntropyForgeScreenState extends State<EntropyForgeScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  EntropyStatus _status = const EntropyStatus(
    progress: 0.0,
    accumulatedBits: 0.0,
    visualDigestHex: '0000000000000000000000000000000000000000000000000000000000000000',
    isReady: false,
  );

  IdentityActionTab _activeActionTab = IdentityActionTab.forge;
  ProtectionScheme _activeScheme = ProtectionScheme.strongPassphrase;

  static String _generateTimestampedKeystoreName() {
    final now = DateTime.now();
    String pad2(int n) => n.toString().padLeft(2, '0');
    return 'identity_${now.year}${pad2(now.month)}${pad2(now.day)}_${pad2(now.hour)}${pad2(now.minute)}.kybe';
  }

  static String _generateTimestampedKeyfileName() {
    final now = DateTime.now();
    String pad2(int n) => n.toString().padLeft(2, '0');
    return 'pqc_keyfile_${now.year}${pad2(now.month)}${pad2(now.day)}_${pad2(now.hour)}${pad2(now.minute)}.key';
  }

  late final TextEditingController _forgePathController;
  bool _hasCustomForgePath = false;
  final _forgePasswordController = TextEditingController();
  final _forgeConfirmController = TextEditingController();
  final _forgeKeyfilePathController = TextEditingController();
  bool _forgeObscure = true;
  bool _isForging = false;

  late final TextEditingController _loadPathController;
  final _loadPasswordController = TextEditingController();
  final _loadKeyfilePathController = TextEditingController();
  bool _loadUseKeyfile = false;
  bool _loadObscure = true;
  bool _isLoadingKeystore = false;

  @override
  void initState() {
    super.initState();
    _forgePathController = TextEditingController();
    final existing = widget.identityState.knownKeystores;
    _loadPathController = TextEditingController(
      text: existing.isNotEmpty ? FileDialogHelper.displayLabelFor(existing.first) : '',
    );
    _initSession();
  }

  @override
  void dispose() {
    _forgePathController.dispose();
    _forgePasswordController.dispose();
    _forgeConfirmController.dispose();
    _forgeKeyfilePathController.dispose();
    _loadPathController.dispose();
    _loadPasswordController.dispose();
    _loadKeyfilePathController.dispose();
    super.dispose();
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

  void _onEntropyUpdate(EntropyStatus status) {
    if (mounted) {
      setState(() => _status = status);
    }
  }

  Future<void> _pickForgeSavePath() async {
    final picked = await FileDialogHelper.pickKeystoreSave(
      currentPath: _forgePathController.text,
      suggestedName: _generateTimestampedKeystoreName(),
    );
    if (picked != null && mounted) {
      setState(() {
        _forgePathController.text = picked;
        _hasCustomForgePath = true;
      });
    }
  }

  Future<void> _pickKeyfileInto(TextEditingController controller) async {
    final picked = await FileDialogHelper.pickKeyfileOpen(
      currentPath: controller.text,
    );
    if (picked == null || !mounted) return;
    final validation = FileDialogHelper.validateKeyfile(picked);
    if (validation != KeyfileValidationResult.valid) {
      _showToast(widget.localeState.keyfileErrorMessage(validation));
      return;
    }
    setState(() {
      controller.text = picked;
    });
  }

  Future<void> _pickForgeKeyfileOpen() => _pickKeyfileInto(_forgeKeyfilePathController);

  Future<void> _pickLoadKeystoreFile() async {
    final picked = await FileDialogHelper.pickKeystoreOpen(
      currentPath: _loadPathController.text,
    );
    if (picked != null && mounted) {
      setState(() {
        _loadPathController.text = picked;
      });
    }
  }

  Future<void> _pickLoadKeyfile() => _pickKeyfileInto(_loadKeyfilePathController);

  Future<void> _handleGenerateKeyfile() async {
    final l10n = widget.localeState;
    final picked = await FileDialogHelper.pickKeyfileSave(
      currentPath: _forgeKeyfilePathController.text,
      suggestedName: _generateTimestampedKeyfileName(),
    );
    if (picked == null || picked.trim().isEmpty) return;

    try {
      final writePath = await FileDialogHelper.resolveWritablePath(picked);
      await generateKeyfile(outputPath: writePath);
      await FileDialogHelper.finalizeSavedFile(writePath);
      if (!mounted) return;
      setState(() {
        _forgeKeyfilePathController.text = picked;
      });
      _showToast('${l10n.keyfileCreatedToast} ${FileDialogHelper.displayLabelFor(picked)}');
    } catch (e) {
      if (!mounted) return;
      _showToast('Keyfile creation failed: $e');
    }
  }

  Future<void> _handleForgeIdentity() async {
    final l10n = widget.localeState;
    final pw = _forgePasswordController.text;
    final confirm = _forgeConfirmController.text;

    if (pw.isEmpty) {
      _showToast(l10n.passwordEmpty);
      return;
    }
    if (pw != confirm) {
      _showToast(l10n.passwordsDoNotMatch);
      return;
    }

    // Protection Scheme Validation
    String? keyfilePath;
    if (_activeScheme == ProtectionScheme.strongPassphrase) {
      if (pw.length < 12) {
        _showToast(l10n.passwordTooShortSchemeA);
        return;
      }
    } else {
      if (pw.length < 6) {
        _showToast(l10n.passwordTooShortSchemeB);
        return;
      }
      final kfPath = _forgeKeyfilePathController.text.trim();
      final kfStatus = FileDialogHelper.validateKeyfile(kfPath);
      if (kfStatus != KeyfileValidationResult.valid) {
        _showToast(l10n.keyfileErrorMessage(kfStatus));
        return;
      }
      keyfilePath = FileDialogHelper.resolveReadablePath(kfPath);
    }

    // Keystore path resolution:
    // When the user explicitly picked or entered a keystore path, use it strictly and
    // NEVER auto-generate an extra output file. Otherwise open OS Save File dialog.
    String path = _forgePathController.text.trim();
    if (!_hasCustomForgePath && path.isEmpty) {
      final picked = await FileDialogHelper.pickKeystoreSave(
        suggestedName: _generateTimestampedKeystoreName(),
      );
      if (picked == null || picked.trim().isEmpty) {
        return;
      }
      path = picked.trim();
      if (mounted) {
        setState(() {
          _forgePathController.text = path;
          _hasCustomForgePath = true;
        });
      }
    }

    _forgePasswordController.clear();
    _forgeConfirmController.clear();

    setState(() => _isForging = true);
    try {
      final resolvedOutPath = await FileDialogHelper.resolveWritablePath(path);
      final info = await generateAndSaveIdentity(
        password: utf8.encode(pw),
        keyfilePath: keyfilePath,
        outputPath: resolvedOutPath,
      );
      await FileDialogHelper.finalizeSavedFile(resolvedOutPath);

      widget.identityState.setIdentity(info, resolvedOutPath);
      _initSession();

      if (!mounted) return;
      _showToast(l10n.identityForgedSuccess);
      setState(() {
        _forgePathController.clear();
        _hasCustomForgePath = false;
      });
    } catch (e) {
      if (!mounted) return;
      _showToast('Forge failed: $e');
    } finally {
      if (mounted) setState(() => _isForging = false);
    }
  }

  Future<void> _handleLoadKeystore() async {
    final l10n = widget.localeState;
    final rawPath = _loadPathController.text.trim();
    final path = FileDialogHelper.resolveReadablePath(rawPath);
    final pw = _loadPasswordController.text;

    if (path.isEmpty) {
      _showToast(l10n.specifyKeystorePath);
      return;
    }
    if (!File(path).existsSync()) {
      _showToast(l10n.keystoreNotFound);
      return;
    }
    if (pw.isEmpty) {
      _showToast(l10n.passwordEmpty);
      return;
    }

    String? keyfilePath;
    if (_loadUseKeyfile) {
      final kfPath = _loadKeyfilePathController.text.trim();
      final kfStatus = FileDialogHelper.validateKeyfile(kfPath);
      if (kfStatus != KeyfileValidationResult.valid) {
        _showToast(l10n.keyfileErrorMessage(kfStatus));
        return;
      }
      keyfilePath = FileDialogHelper.resolveReadablePath(kfPath);
    }

    _loadPasswordController.clear();
    setState(() => _isLoadingKeystore = true);

    try {
      final info = await loadPublicKeyFromKeystore(
        keystorePath: path,
        password: utf8.encode(pw),
        keyfilePath: keyfilePath,
      );

      widget.identityState.setIdentity(info, path);
      if (!mounted) return;
      _showToast('${l10n.identityUnlockedToast} ${widget.identityState.abbreviatedFingerprint}');
    } catch (e) {
      if (!mounted) return;
      final isKeyfileErr = e.toString().contains('Invalid keyfile');
      _showToast(isKeyfileErr
          ? l10n.keyfileInvalidFormat
          : (l10n.isZh
              ? '解锁失败：口令不正确或密钥库文件损坏'
              : 'Unlock failed: incorrect password or invalid keystore'));
    } finally {
      if (mounted) setState(() => _isLoadingKeystore = false);
    }
  }

  void _showToast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Widget _buildPasswordStrengthMeter(
    String pw,
    ColorScheme colorScheme,
    LocaleState l10n,
  ) {
    final len = pw.length;
    final double score;
    final Color color;
    final String label;

    if (len < 12) {
      score = (len / 12.0).clamp(0.0, 0.85);
      color = colorScheme.error;
      label = '${l10n.pwStrengthWeak} ($len/12)';
    } else if (len < 16) {
      score = 0.75;
      color = const Color(0xFFE6A23C);
      label = '${l10n.pwStrengthGood} ($len/16)';
    } else {
      score = 1.0;
      color = const Color(0xFF67C23A);
      label = '${l10n.pwStrengthStrong} (≥16)';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              '$len ${l10n.charsLabel.replaceAll('/', '').trim()}',
              style: M3Theme.mono(
                context,
                fontSize: 10,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: score,
            minHeight: 4,
            backgroundColor: colorScheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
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
          // Wide Screen Master-Detail Bento Grid (Safe from height overflow)
          return Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left Column: Interactive Canvas & Hex Matrix
                Expanded(
                  flex: 6,
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 340,
                          child: LatticeEntropyCanvas(
                            onEntropyUpdate: _onEntropyUpdate,
                            isReady: _status.isReady,
                            localeState: l10n,
                          ),
                        ),
                        const SizedBox(height: 14),
                        HexMatrixDisplay(
                          visualDigestHex: _status.visualDigestHex,
                          accumulatedBits: _status.accumulatedBits,
                          progress: _status.progress,
                          isReady: _status.isReady,
                          localeState: l10n,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(width: 20),

                // Right Column: Identity Card & Management Controls
                Expanded(
                  flex: 5,
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        HolographicKeycard(
                          identityState: widget.identityState,
                          localeState: l10n,
                        ),
                        const SizedBox(height: 14),
                        _buildIdentityManagementCard(context),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        } else {
          // Narrow Screen Flow
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 320,
                  child: LatticeEntropyCanvas(
                    onEntropyUpdate: _onEntropyUpdate,
                    isReady: _status.isReady,
                    localeState: l10n,
                  ),
                ),
                const SizedBox(height: 14),
                HexMatrixDisplay(
                  visualDigestHex: _status.visualDigestHex,
                  accumulatedBits: _status.accumulatedBits,
                  progress: _status.progress,
                  isReady: _status.isReady,
                  localeState: l10n,
                ),
                const SizedBox(height: 14),
                HolographicKeycard(
                  identityState: widget.identityState,
                  localeState: l10n,
                ),
                const SizedBox(height: 14),
                _buildIdentityManagementCard(context),
              ],
            ),
          );
        }
      },
    );
  }

  Widget _buildIdentityManagementCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = widget.localeState;

    return Card(
      color: colorScheme.surfaceContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Segmented Switcher: Forge vs Load
            SegmentedButton<IdentityActionTab>(
              segments: [
                ButtonSegment(
                  value: IdentityActionTab.forge,
                  label: Text(l10n.forgeIdentity),
                  icon: const Icon(Icons.auto_awesome_rounded),
                ),
                ButtonSegment(
                  value: IdentityActionTab.load,
                  label: Text(l10n.loadKeystore),
                  icon: const Icon(Icons.key_rounded),
                ),
              ],
              selected: {_activeActionTab},
              onSelectionChanged: (set) {
                setState(() => _activeActionTab = set.first);
              },
            ),

            const SizedBox(height: 16),

            // Tab A: Forge Form
            if (_activeActionTab == IdentityActionTab.forge) ...[
              // Protection Scheme Choice: Scheme A vs Scheme B
              Text(
                l10n.schemeLabel,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              SegmentedButton<ProtectionScheme>(
                segments: [
                  ButtonSegment(
                    value: ProtectionScheme.strongPassphrase,
                    label: Text(
                      l10n.isZh ? '方案 A: 高强度口令' : 'Scheme A: Passphrase',
                      style: const TextStyle(fontSize: 11),
                    ),
                    icon: const Icon(Icons.password_rounded, size: 16),
                  ),
                  ButtonSegment(
                    value: ProtectionScheme.twoFactorKeyfile,
                    label: Text(
                      l10n.isZh ? '方案 B: 双因子 Keyfile' : 'Scheme B: 2FA Keyfile',
                      style: const TextStyle(fontSize: 11),
                    ),
                    icon: const Icon(Icons.vpn_key_rounded, size: 16),
                  ),
                ],
                selected: {_activeScheme},
                onSelectionChanged: (set) {
                  setState(() => _activeScheme = set.first);
                },
              ),

              const SizedBox(height: 8),

              // Scheme Description Card
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.4)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _activeScheme == ProtectionScheme.strongPassphrase
                          ? Icons.shield_rounded
                          : Icons.security_rounded,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _activeScheme == ProtectionScheme.strongPassphrase
                            ? l10n.schemeStrongDesc
                            : l10n.schemeKeyfileDesc,
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurfaceVariant,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Keystore Output Path
              TextField(
                controller: _forgePathController,
                onChanged: (val) => setState(() => _hasCustomForgePath = val.trim().isNotEmpty),
                decoration: InputDecoration(
                  labelText: l10n.keystoreOutputFile,
                  hintText: l10n.forgePathHint,
                  prefixIcon: const Icon(Icons.save_outlined, size: 18),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_forgePathController.text.isNotEmpty)
                        IconButton(
                          tooltip: l10n.isZh ? '清空' : 'Clear',
                          icon: const Icon(Icons.close_rounded, size: 16),
                          onPressed: () {
                            setState(() {
                              _forgePathController.clear();
                              _hasCustomForgePath = false;
                            });
                          },
                        )
                      else
                        IconButton(
                          tooltip: l10n.autoGenerateName,
                          icon: const Icon(Icons.auto_fix_high_outlined, size: 18),
                          onPressed: () {
                            setState(() {
                              _forgePathController.text = _generateTimestampedKeystoreName();
                              _hasCustomForgePath = true;
                            });
                          },
                        ),
                      IconButton(
                        tooltip: l10n.chooseSaveLocation,
                        icon: const Icon(Icons.save_as_outlined, size: 18),
                        onPressed: _pickForgeSavePath,
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 10),

              // Password Field
              TextField(
                controller: _forgePasswordController,
                obscureText: _forgeObscure,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: _activeScheme == ProtectionScheme.strongPassphrase
                      ? '${l10n.masterPassword} (≥12位)'
                      : '${l10n.masterPassword} (≥6位)',
                  prefixIcon: const Icon(Icons.lock_outline, size: 18),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _forgeObscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      size: 18,
                    ),
                    onPressed: () => setState(() => _forgeObscure = !_forgeObscure),
                  ),
                ),
              ),

              // Live Password Strength Indicator for Scheme A
              if (_activeScheme == ProtectionScheme.strongPassphrase &&
                  _forgePasswordController.text.isNotEmpty)
                _buildPasswordStrengthMeter(
                  _forgePasswordController.text,
                  colorScheme,
                  l10n,
                ),

              const SizedBox(height: 10),

              // Confirm Password Field
              TextField(
                controller: _forgeConfirmController,
                obscureText: _forgeObscure,
                decoration: InputDecoration(
                  labelText: l10n.confirmPassword,
                  prefixIcon: const Icon(Icons.check_circle_outline, size: 18),
                ),
              ),

              // Keyfile Input Field for Scheme B
              if (_activeScheme == ProtectionScheme.twoFactorKeyfile) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _forgeKeyfilePathController,
                  decoration: InputDecoration(
                    labelText: l10n.keyfilePathLabel,
                    hintText: l10n.keyfilePathHint,
                    prefixIcon: const Icon(Icons.insert_drive_file_outlined, size: 18),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: l10n.browseFile,
                          icon: const Icon(Icons.file_open_outlined, size: 18),
                          onPressed: _pickForgeKeyfileOpen,
                        ),
                        IconButton(
                          tooltip: l10n.generateNewKeyfile,
                          icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                          onPressed: _handleGenerateKeyfile,
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 12),

              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.lock_clock_outlined, size: 16, color: colorScheme.onSecondaryContainer),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.zeroPlaintextPolicy,
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSecondaryContainer,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              FilledButton.icon(
                onPressed: (_status.isReady && !_isForging) ? _handleForgeIdentity : null,
                icon: _isForging
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome_rounded, size: 18),
                label: Text(
                  _isForging
                      ? l10n.forging
                      : _status.isReady
                          ? l10n.forgeIdentity
                          : (l10n.isZh ? '物理熵不足 (需 ≥ 512 比特)' : 'AWAITING 512 BITS ENTROPY'),
                ),
              ),
            ] else ...[
              // Tab B: Load Form
              Text(
                l10n.isZh
                    ? '输入已保存的 .kybe 密钥库文件路径与口令，在当前会话中解锁并装载公钥。'
                    : 'Enter the .kybe keystore path and unlock password to mount your identity into this session.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _loadPathController,
                decoration: InputDecoration(
                  labelText: l10n.keystoreSelectFile,
                  hintText: l10n.loadPathHint,
                  prefixIcon: const Icon(Icons.key_outlined, size: 18),
                  suffixIcon: IconButton(
                    tooltip: l10n.browseFile,
                    icon: const Icon(Icons.file_open_outlined, size: 18),
                    onPressed: _pickLoadKeystoreFile,
                  ),
                ),
              ),
              if (widget.identityState.knownKeystores.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: widget.identityState.knownKeystores.map((path) {
                    final display = FileDialogHelper.displayLabelFor(path);
                    final isSelected =
                        FileDialogHelper.resolveReadablePath(_loadPathController.text) == path ||
                        _loadPathController.text == display;
                    return ActionChip(
                      avatar: const Icon(Icons.history_rounded, size: 14),
                      label: Text(
                        display,
                        style: M3Theme.mono(
                          context,
                          fontSize: 11,
                          color: isSelected ? colorScheme.primary : null,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                      backgroundColor: isSelected ? colorScheme.primaryContainer : null,
                      onPressed: () => setState(() => _loadPathController.text = display),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _loadPasswordController,
                obscureText: _loadObscure,
                decoration: InputDecoration(
                  labelText: l10n.unlockPassword,
                  prefixIcon: const Icon(Icons.lock_outline, size: 18),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _loadObscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      size: 18,
                    ),
                    onPressed: () => setState(() => _loadObscure = !_loadObscure),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              // Keyfile Checkbox for Scheme B Keystores
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _loadUseKeyfile,
                title: Text(
                  l10n.useKeyfileOption,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurface,
                  ),
                ),
                onChanged: (val) => setState(() => _loadUseKeyfile = val ?? false),
              ),
              if (_loadUseKeyfile) ...[
                const SizedBox(height: 4),
                TextField(
                  controller: _loadKeyfilePathController,
                  decoration: InputDecoration(
                    labelText: l10n.keyfilePathLabel,
                    hintText: l10n.keyfilePathHint,
                    prefixIcon: const Icon(Icons.vpn_key_rounded, size: 18),
                    suffixIcon: IconButton(
                      tooltip: l10n.browseFile,
                      icon: const Icon(Icons.file_open_outlined, size: 18),
                      onPressed: _pickLoadKeyfile,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.tonalIcon(
                onPressed: _isLoadingKeystore ? null : _handleLoadKeystore,
                icon: _isLoadingKeystore
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.key_rounded, size: 18),
                label: Text(l10n.unlockAndLoad),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
