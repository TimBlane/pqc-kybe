import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:pqc_kybe/src/rust/api/pqc_api.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/m3_theme.dart';
import 'package:pqc_kybe/widgets/hex_matrix_display.dart';
import 'package:pqc_kybe/widgets/holographic_keycard.dart';
import 'package:pqc_kybe/widgets/lattice_canvas.dart';

enum IdentityActionTab { forge, load }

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

  static String _generateTimestampedKeystoreName() {
    final now = DateTime.now();
    String pad2(int n) => n.toString().padLeft(2, '0');
    return 'identity_${now.year}${pad2(now.month)}${pad2(now.day)}_${pad2(now.hour)}${pad2(now.minute)}.kybe';
  }

  late final TextEditingController _forgePathController;
  final _forgePasswordController = TextEditingController();
  final _forgeConfirmController = TextEditingController();
  bool _forgeObscure = true;
  bool _isForging = false;

  late final TextEditingController _loadPathController;
  final _loadPasswordController = TextEditingController();
  bool _loadObscure = true;
  bool _isLoadingKeystore = false;

  @override
  void initState() {
    super.initState();
    _forgePathController = TextEditingController(text: _generateTimestampedKeystoreName());
    final defaultLoad = widget.identityState.knownKeystores.isNotEmpty
        ? widget.identityState.knownKeystores.first
        : 'my_identity.kybe';
    _loadPathController = TextEditingController(text: defaultLoad);
    _initSession();
  }

  @override
  void dispose() {
    _forgePathController.dispose();
    _forgePasswordController.dispose();
    _forgeConfirmController.dispose();
    _loadPathController.dispose();
    _loadPasswordController.dispose();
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

  Future<void> _handleForgeIdentity() async {
    final l10n = widget.localeState;
    final path = _forgePathController.text.trim();
    final pw = _forgePasswordController.text;
    final confirm = _forgeConfirmController.text;

    if (path.isEmpty) {
      _showToast(l10n.specifyKeystorePath);
      return;
    }
    if (pw.isEmpty) {
      _showToast(l10n.passwordEmpty);
      return;
    }
    if (pw != confirm) {
      _showToast(l10n.passwordsDoNotMatch);
      return;
    }

    _forgePasswordController.clear();
    _forgeConfirmController.clear();

    setState(() => _isForging = true);
    try {
      final info = await generateAndSaveIdentity(
        password: utf8.encode(pw),
        outputPath: path,
      );

      widget.identityState.setIdentity(info, path);
      _initSession();

      if (!mounted) return;
      _showToast(l10n.identityForgedSuccess);
      // Auto refresh path to next timestamp for future identities
      setState(() {
        _forgePathController.text = _generateTimestampedKeystoreName();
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
    final path = _loadPathController.text.trim();
    final pw = _loadPasswordController.text;

    if (path.isEmpty || pw.isEmpty) {
      _showToast(l10n.passwordEmpty);
      return;
    }

    _loadPasswordController.clear();
    setState(() => _isLoadingKeystore = true);

    try {
      final info = await loadPublicKeyFromKeystore(
        keystorePath: path,
        password: utf8.encode(pw),
      );

      widget.identityState.setIdentity(info, path);
      if (!mounted) return;
      _showToast('${l10n.identityUnlockedToast} ${widget.identityState.abbreviatedFingerprint}');
    } catch (e) {
      if (!mounted) return;
      _showToast('Unlock failed: $e');
    } finally {
      if (mounted) setState(() => _isLoadingKeystore = false);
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
          // Wide Screen Master-Detail Bento Grid (Safe from height overflow)
          return Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left Column: Interactive Canvas & Hex Matrix in a safe scrollable column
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
              TextField(
                controller: _forgePathController,
                decoration: InputDecoration(
                  labelText: l10n.keystoreOutputFile,
                  prefixIcon: const Icon(Icons.save_outlined, size: 18),
                  suffixIcon: IconButton(
                    tooltip: l10n.isZh ? '生成新时间戳文件名' : 'Generate Timestamped Name',
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    onPressed: () {
                      setState(() {
                        _forgePathController.text = _generateTimestampedKeystoreName();
                      });
                    },
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _forgePasswordController,
                obscureText: _forgeObscure,
                decoration: InputDecoration(
                  labelText: l10n.masterPassword,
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
              const SizedBox(height: 10),
              TextField(
                controller: _forgeConfirmController,
                obscureText: _forgeObscure,
                decoration: InputDecoration(
                  labelText: l10n.confirmPassword,
                  prefixIcon: const Icon(Icons.check_circle_outline, size: 18),
                ),
              ),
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
                    Icon(Icons.shield_outlined, size: 16, color: colorScheme.onSecondaryContainer),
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
                  labelText: l10n.keystoreOutputFile,
                  prefixIcon: const Icon(Icons.file_open_outlined, size: 18),
                ),
              ),
              if (widget.identityState.knownKeystores.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: widget.identityState.knownKeystores.map((path) {
                    final isSelected = _loadPathController.text == path;
                    return ActionChip(
                      avatar: const Icon(Icons.history_rounded, size: 14),
                      label: Text(
                        path,
                        style: M3Theme.mono(
                          context,
                          fontSize: 11,
                          color: isSelected ? colorScheme.primary : null,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                      backgroundColor: isSelected ? colorScheme.primaryContainer : null,
                      onPressed: () => setState(() => _loadPathController.text = path),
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
