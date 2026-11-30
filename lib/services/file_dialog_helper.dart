import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

/// Validation outcomes for dedicated 32-byte `.key` Keyfile inputs.
enum KeyfileValidationResult {
  valid,
  emptyOrMissing,
  invalidExtension,
  invalidSize,
}

class _PendingAndroidSafSave {
  final String uri;
  final String displayName;

  const _PendingAndroidSafSave({
    required this.uri,
    required this.displayName,
  });
}

/// Unified wrapper around native OS file open/save dialogs via `file_selector`
/// and Android SAF (`ACTION_CREATE_DOCUMENT`) export bridging.
class FileDialogHelper {
  static const int keyfileSizeBytes = 32;
  static const MethodChannel _androidSafChannel = MethodChannel('io.github.timblane.pqckybe/android_saf');
  static final Map<String, _PendingAndroidSafSave> _pendingSafSaves = {};
  static final Map<String, String> _androidDisplayNames = {};
  static const XTypeGroup kybeGroup = XTypeGroup(
    label: 'PQC-Kybe Keystore (.kybe)',
    extensions: <String>['kybe'],
  );

  static const XTypeGroup keyfileGroup = XTypeGroup(
    label: 'Keyfile (.key)',
    extensions: <String>['key'],
  );

  static const XTypeGroup stealthDatGroup = XTypeGroup(
    label: 'Stealth Container (.dat)',
    extensions: <String>['dat'],
  );

  static const XTypeGroup allFilesGroup = XTypeGroup(
    label: 'All Files',
  );

  static String? _parentDirIfExists(String? currentPath) {
    if (currentPath == null || currentPath.trim().isEmpty) return null;
    try {
      final f = File(currentPath.trim());
      final dir = f.parent;
      if (dir.path.isNotEmpty && dir.path != '.' && dir.existsSync()) {
        return dir.path;
      }
    } catch (_) {}
    return null;
  }

  static String _basenameOrDefault(String? currentPath, String fallback) {
    if (currentPath == null || currentPath.trim().isEmpty) return fallback;
    try {
      final name = currentPath.trim().split(RegExp(r'[/\\]')).last;
      if (name.isNotEmpty) return name;
    } catch (_) {}
    return fallback;
  }

  /// Opens native OS file chooser to pick an existing `.kybe` keystore.
  static Future<String?> pickKeystoreOpen({String? currentPath}) async {
    final file = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[kybeGroup, allFilesGroup],
      initialDirectory: _parentDirIfExists(currentPath),
    );
    return file?.path;
  }

  static Future<String> _getAndroidVaultDir() async {
    final dir = await _androidSafChannel.invokeMethod<String>('getAppVaultDir');
    if (dir == null || dir.trim().isEmpty) {
      return Directory.systemTemp.path;
    }
    return dir;
  }

  static String _sanitizeFileName(String rawName, String fallback) {
    final base = rawName.trim().split(RegExp(r'[/\\]')).last.trim();
    return base.isEmpty ? fallback : base;
  }

  static String _ensureExtension(String path, String? ext) {
    if (ext == null || ext.isEmpty) return path;
    return path.toLowerCase().endsWith(ext.toLowerCase()) ? path : '$path$ext';
  }

  /// Resolves user-entered or relative paths on Android into the writable app
  /// vault directory when POSIX writes to `/storage/emulated/` would fail.
  static Future<String> resolveWritablePath(String rawPath) async {
    final trimmed = rawPath.trim();
    if (!Platform.isAndroid || trimmed.isEmpty) return trimmed;
    final looksRelative = !trimmed.startsWith('/');
    final pointsToSharedStorage =
        trimmed.startsWith('/storage/') || trimmed.startsWith('/sdcard/');
    if (!looksRelative && !pointsToSharedStorage) return trimmed;
    final vaultDir = await _getAndroidVaultDir();
    final safeName = _sanitizeFileName(trimmed, 'output.bin');
    return '$vaultDir/$safeName';
  }

  /// Exports a staged Android file to the SAF URI picked via `ACTION_CREATE_DOCUMENT`.
  static Future<void> finalizeSavedFile(String localPath) async {
    if (!Platform.isAndroid) return;
    final pending = _pendingSafSaves.remove(localPath);
    if (pending == null) return;
    await _androidSafChannel.invokeMethod<bool>(
      'writeLocalFileToUri',
      <String, String>{
        'localPath': localPath,
        'uriString': pending.uri,
      },
    );
  }

  /// Human-readable file label for toasts (shows SAF display name on Android).
  static String displayLabelFor(String localPath) {
    return _androidDisplayNames[localPath] ?? localPath;
  }

  static Future<String?> _pickSavePath({
    required List<XTypeGroup> acceptedTypeGroups,
    String? initialDirectory,
    required String suggestedName,
    String? requiredExtension,
  }) async {
    if (Platform.isAndroid) {
      final safResult = await _androidSafChannel.invokeMapMethod<String, dynamic>(
        'createDocument',
        <String, String>{
          'suggestedName': suggestedName,
          'mimeType': '*/*',
        },
      );
      if (safResult == null) return null;
      final uri = (safResult['uri'] as String?)?.trim() ?? '';
      if (uri.isEmpty) return null;
      final displayName = _sanitizeFileName(
        (safResult['displayName'] as String?) ?? suggestedName,
        suggestedName,
      );
      final vaultDir = await _getAndroidVaultDir();
      final localFileName = _ensureExtension(displayName, requiredExtension);
      final localPath = '$vaultDir/$localFileName';
      _pendingSafSaves[localPath] = _PendingAndroidSafSave(
        uri: uri,
        displayName: displayName,
      );
      _androidDisplayNames[localPath] = displayName;
      return localPath;
    }

    final loc = await getSaveLocation(
      acceptedTypeGroups: acceptedTypeGroups,
      initialDirectory: initialDirectory,
      suggestedName: suggestedName,
    );
    if (loc == null) return null;
    final p = loc.path.trim();
    if (p.isEmpty) return null;
    return _ensureExtension(p, requiredExtension);
  }

  /// Opens native OS save dialog to choose save path for a `.kybe` keystore.
  static Future<String?> pickKeystoreSave({
    String? currentPath,
    required String suggestedName,
  }) async {
    return _pickSavePath(
      acceptedTypeGroups: const <XTypeGroup>[kybeGroup, allFilesGroup],
      initialDirectory: _parentDirIfExists(currentPath),
      suggestedName: _basenameOrDefault(currentPath, suggestedName),
      requiredExtension: '.kybe',
    );
  }

  /// Opens native OS file chooser to pick an app-generated `.key` Keyfile (32 bytes).
  static Future<String?> pickKeyfileOpen({String? currentPath}) async {
    final file = await openFile(
      acceptedTypeGroups: Platform.isAndroid
          ? const <XTypeGroup>[keyfileGroup, allFilesGroup]
          : const <XTypeGroup>[keyfileGroup],
      initialDirectory: _parentDirIfExists(currentPath),
    );
    return file?.path;
  }

  /// Opens native OS save dialog to export/save a newly generated `.key` file.
  static Future<String?> pickKeyfileSave({
    String? currentPath,
    required String suggestedName,
  }) async {
    return _pickSavePath(
      acceptedTypeGroups: const <XTypeGroup>[keyfileGroup],
      initialDirectory: _parentDirIfExists(currentPath),
      suggestedName: _basenameOrDefault(currentPath, suggestedName),
      requiredExtension: '.key',
    );
  }

  /// Validates that [path] points to an existing 32-byte `.key` file generated by this app.
  static KeyfileValidationResult validateKeyfile(String path) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return KeyfileValidationResult.emptyOrMissing;
    if (!trimmed.toLowerCase().endsWith('.key')) {
      return KeyfileValidationResult.invalidExtension;
    }
    try {
      final file = File(trimmed);
      if (!file.existsSync()) return KeyfileValidationResult.emptyOrMissing;
      if (file.lengthSync() != keyfileSizeBytes) {
        return KeyfileValidationResult.invalidSize;
      }
      return KeyfileValidationResult.valid;
    } catch (_) {
      return KeyfileValidationResult.emptyOrMissing;
    }
  }

  /// Opens native OS file chooser to select any input file for encryption.
  static Future<String?> pickAnyInputFile({String? currentPath}) async {
    final file = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[allFilesGroup],
      initialDirectory: _parentDirIfExists(currentPath),
    );
    return file?.path;
  }

  /// Opens native OS file chooser to select an encrypted `.dat` container.
  static Future<String?> pickStealthContainerOpen({String? currentPath}) async {
    final file = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[stealthDatGroup, allFilesGroup],
      initialDirectory: _parentDirIfExists(currentPath),
    );
    return file?.path;
  }

  /// Opens native OS save dialog for encrypted `.dat` container output.
  static Future<String?> pickStealthContainerSave({
    String? currentPath,
    required String suggestedName,
  }) async {
    return _pickSavePath(
      acceptedTypeGroups: const <XTypeGroup>[stealthDatGroup, allFilesGroup],
      initialDirectory: _parentDirIfExists(currentPath),
      suggestedName: _basenameOrDefault(currentPath, suggestedName),
    );
  }

  /// Opens native OS save dialog for restored decrypted output file.
  static Future<String?> pickRestoredOutputSave({
    String? currentPath,
    required String suggestedName,
  }) async {
    return _pickSavePath(
      acceptedTypeGroups: const <XTypeGroup>[allFilesGroup],
      initialDirectory: _parentDirIfExists(currentPath),
      suggestedName: _basenameOrDefault(currentPath, suggestedName),
    );
  }
}
