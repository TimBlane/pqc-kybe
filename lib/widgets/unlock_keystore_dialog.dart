import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:pqc_kybe/services/file_dialog_helper.dart';
import 'package:pqc_kybe/src/rust/api/pqc_api.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/m3_theme.dart';

/// Opens a modal dialog to unlock an existing `.kybe` keystore and mount its
/// public identity into the current session.
Future<void> showUnlockKeystoreDialog(
  BuildContext context, {
  required IdentityState identityState,
  required LocaleState localeState,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _UnlockKeystoreDialog(
      identityState: identityState,
      localeState: localeState,
    ),
  );
}

class _UnlockKeystoreDialog extends StatefulWidget {
  final IdentityState identityState;
  final LocaleState localeState;

  const _UnlockKeystoreDialog({
    required this.identityState,
    required this.localeState,
  });

  @override
  State<_UnlockKeystoreDialog> createState() => _UnlockKeystoreDialogState();
}

class _UnlockKeystoreDialogState extends State<_UnlockKeystoreDialog> {
  late final TextEditingController _pathController;
  final _passwordController = TextEditingController();
  final _keyfileController = TextEditingController();
  bool _useKeyfile = false;
  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final existing = widget.identityState.knownKeystores;
    _pathController = TextEditingController(
      text: existing.isNotEmpty ? FileDialogHelper.displayLabelFor(existing.first) : '',
    );
  }

  @override
  void dispose() {
    _pathController.dispose();
    _passwordController.dispose();
    _keyfileController.dispose();
    super.dispose();
  }

  Future<void> _pickKeystore() async {
    final picked = await FileDialogHelper.pickKeystoreOpen(
      currentPath: _pathController.text,
    );
    if (picked != null && mounted) {
      setState(() {
        _pathController.text = picked;
        _errorText = null;
      });
    }
  }

  Future<void> _pickKeyfile() async {
    final picked = await FileDialogHelper.pickKeyfileOpen(
      currentPath: _keyfileController.text,
    );
    if (picked == null || !mounted) return;
    final validation = FileDialogHelper.validateKeyfile(picked);
    if (validation != KeyfileValidationResult.valid) {
      setState(() => _errorText = widget.localeState.keyfileErrorMessage(validation));
      return;
    }
    setState(() {
      _keyfileController.text = picked;
      _errorText = null;
    });
  }

  Future<void> _submitUnlock() async {
    final l10n = widget.localeState;
    final rawPath = _pathController.text.trim();
    final path = FileDialogHelper.resolveReadablePath(
      rawPath,
      knownPaths: widget.identityState.knownKeystores,
    );
    final pw = _passwordController.text;

    if (path.isEmpty) {
      setState(() => _errorText = l10n.specifyKeystorePath);
      return;
    }
    if (!File(path).existsSync()) {
      setState(() => _errorText = l10n.keystoreNotFound);
      return;
    }
    if (pw.isEmpty) {
      setState(() => _errorText = l10n.passwordEmpty);
      return;
    }

    String? keyfilePath;
    if (_useKeyfile) {
      final kfPath = _keyfileController.text.trim();
      final kfStatus = FileDialogHelper.validateKeyfile(kfPath);
      if (kfStatus != KeyfileValidationResult.valid) {
        setState(() => _errorText = l10n.keyfileErrorMessage(kfStatus));
        return;
      }
      keyfilePath = FileDialogHelper.resolveReadablePath(kfPath);
    }

    _passwordController.clear();
    setState(() {
      _isLoading = true;
      _errorText = null;
    });

    try {
      final info = await loadPublicKeyFromKeystore(
        keystorePath: path,
        password: utf8.encode(pw),
        keyfilePath: keyfilePath,
      );

      widget.identityState.setIdentity(info, path);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pop();
      messenger?.showSnackBar(
        SnackBar(
          content: Text('${l10n.identityUnlockedToast} ${widget.identityState.abbreviatedFingerprint}'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final isKeyfileErr = e.toString().contains('Invalid keyfile');
      setState(() {
        _errorText = isKeyfileErr
            ? l10n.keyfileInvalidFormat
            : (l10n.isZh
                ? '解锁失败：口令不正确或密钥库文件损坏'
                : 'Unlock failed: incorrect password or invalid keystore');
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = widget.localeState;

    return AlertDialog(
      backgroundColor: colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
      actionsPadding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.key_rounded, color: colorScheme.onPrimaryContainer, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              l10n.unlockExistingKeystore,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.isZh
                    ? '选择 .kybe 密钥库文件并输入口令，解锁后将自动挂载身份并同步至加解密面板。'
                    : 'Select a .kybe keystore and enter your password to unlock and mount your identity.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _pathController,
                onChanged: (_) {
                  if (_errorText != null) setState(() => _errorText = null);
                },
                decoration: InputDecoration(
                  labelText: l10n.keystoreSelectFile,
                  hintText: l10n.loadPathHint,
                  prefixIcon: const Icon(Icons.key_outlined, size: 18),
                  suffixIcon: IconButton(
                    tooltip: l10n.browseFile,
                    icon: const Icon(Icons.file_open_outlined, size: 18),
                    onPressed: _pickKeystore,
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
                        FileDialogHelper.resolveReadablePath(_pathController.text) == path ||
                            _pathController.text == display;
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
                      onPressed: () => setState(() {
                        FileDialogHelper.registerKnownPath(path, displayName: display);
                        _pathController.text = display;
                        _errorText = null;
                      }),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                onChanged: (_) {
                  if (_errorText != null) setState(() => _errorText = null);
                },
                onSubmitted: (_) {
                  if (!_isLoading) _submitUnlock();
                },
                decoration: InputDecoration(
                  labelText: l10n.unlockPassword,
                  prefixIcon: const Icon(Icons.lock_outline, size: 18),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      size: 18,
                    ),
                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _useKeyfile,
                title: Text(
                  l10n.useKeyfileOption,
                  style: theme.textTheme.labelMedium?.copyWith(color: colorScheme.onSurface),
                ),
                onChanged: (val) => setState(() {
                  _useKeyfile = val ?? false;
                  _errorText = null;
                }),
              ),
              if (_useKeyfile) ...[
                const SizedBox(height: 4),
                TextField(
                  controller: _keyfileController,
                  onChanged: (_) {
                    if (_errorText != null) setState(() => _errorText = null);
                  },
                  decoration: InputDecoration(
                    labelText: l10n.keyfilePathLabel,
                    hintText: l10n.keyfilePathHint,
                    prefixIcon: const Icon(Icons.vpn_key_rounded, size: 18),
                    suffixIcon: IconButton(
                      tooltip: l10n.browseFile,
                      icon: const Icon(Icons.file_open_outlined, size: 18),
                      onPressed: _pickKeyfile,
                    ),
                  ),
                ),
              ],
              if (_errorText != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline_rounded, size: 16, color: colorScheme.onErrorContainer),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorText!,
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onErrorContainer,
                            fontWeight: FontWeight.w500,
                          ),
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
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton.icon(
          onPressed: _isLoading ? null : _submitUnlock,
          icon: _isLoading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.lock_open_rounded, size: 18),
          label: Text(l10n.unlockAndLoad),
        ),
      ],
    );
  }
}
