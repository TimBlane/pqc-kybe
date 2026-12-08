import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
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
  static final Map<String, String> _androidRealPaths = {};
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
    return _pickOpenPath(
      acceptedTypeGroups: const <XTypeGroup>[kybeGroup, allFilesGroup],
      initialDirectory: _parentDirIfExists(currentPath),
    );
  }

  static void _registerAndroidPath(String realPath, String displayName) {
    final cleanReal = realPath.trim();
    final cleanDisplay = _sanitizeFileName(displayName, cleanReal);
    if (cleanReal.isEmpty || cleanDisplay.isEmpty) return;
    _androidDisplayNames[cleanReal] = cleanDisplay;
    _androidRealPaths[cleanDisplay] = cleanReal;
  }

  /// Registers a persisted internal path (e.g. a known keystore across app restarts)
  /// so its short Android UI label resolves back to the real file path.
  static void registerKnownPath(
    String realPath, {
    String? displayName,
    bool? isAndroidOverride,
  }) {
    final isAndroid = isAndroidOverride ?? Platform.isAndroid;
    if (!isAndroid) return;
    final cleanReal = realPath.trim();
    if (cleanReal.isEmpty) return;
    final label = displayName ?? displayLabelFor(cleanReal, isAndroidOverride: isAndroid);
    _registerAndroidPath(cleanReal, label);
  }

  @visibleForTesting
  static void resetAndroidPathCacheForTest() {
    _pendingSafSaves.clear();
    _androidDisplayNames.clear();
    _androidRealPaths.clear();
  }

  static Future<String?> _pickOpenPath({
    required List<XTypeGroup> acceptedTypeGroups,
    String? initialDirectory,
  }) async {
    final file = await openFile(
      acceptedTypeGroups: acceptedTypeGroups,
      initialDirectory: initialDirectory,
    );
    if (file == null) return null;
    if (Platform.isAndroid) {
      final displayName = _sanitizeFileName(
        file.name.isNotEmpty ? file.name : file.path,
        file.path,
      );
      _registerAndroidPath(file.path, displayName);
      return displayName;
    }
    return file.path;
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

  /// Resolves a displayed filename or real path back to an existing local path
  /// readable by Dart/Rust (transparently mapping Android cached/SAF names).
  static String resolveReadablePath(
    String input, {
    Iterable<String> knownPaths = const <String>[],
    bool? isAndroidOverride,
  }) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return trimmed;
    final isAndroid = isAndroidOverride ?? Platform.isAndroid;
    if (!isAndroid) return trimmed;
    final mapped = _androidRealPaths[trimmed];
    if (mapped != null) return mapped;
    for (final candidate in knownPaths) {
      final cleanCandidate = candidate.trim();
      if (cleanCandidate.isEmpty) continue;
      if (displayLabelFor(cleanCandidate, isAndroidOverride: true) == trimmed &&
          File(cleanCandidate).existsSync()) {
        _registerAndroidPath(cleanCandidate, trimmed);
        return cleanCandidate;
      }
    }
    return trimmed;
  }

  /// Resolves user-entered or relative paths on Android into the writable app
  /// vault directory when POSIX writes to `/storage/emulated/` would fail.
  static Future<String> resolveWritablePath(String rawPath) async {
    final trimmed = rawPath.trim();
    if (!Platform.isAndroid || trimmed.isEmpty) return trimmed;
    final mapped = _androidRealPaths[trimmed];
    if (mapped != null && _pendingSafSaves.containsKey(mapped)) {
      return mapped;
    }
    final looksRelative = !trimmed.startsWith('/');
    final pointsToSharedStorage =
        trimmed.startsWith('/storage/') || trimmed.startsWith('/sdcard/');
    if (!looksRelative && !pointsToSharedStorage) return trimmed;
    final vaultDir = await _getAndroidVaultDir();
    final safeName = _sanitizeFileName(trimmed, 'output.bin');
    final resolved = '$vaultDir/$safeName';
    _registerAndroidPath(resolved, safeName);
    return resolved;
  }

  /// Exports a staged Android file to the SAF URI picked via `ACTION_CREATE_DOCUMENT`.
  static Future<void> finalizeSavedFile(String localPath) async {
    if (!Platform.isAndroid) return;
    final resolved = resolveReadablePath(localPath);
    final pending = _pendingSafSaves.remove(resolved) ?? _pendingSafSaves.remove(localPath);
    if (pending == null) return;
    final sourcePath = File(resolved).existsSync() ? resolved : localPath;
    await _androidSafChannel.invokeMethod<bool>(
      'writeLocalFileToUri',
      <String, String>{
        'localPath': sourcePath,
        'uriString': pending.uri,
      },
    );
  }

  /// Human-readable file label for UI display (hides Android internal sandbox dirs).
  static String displayLabelFor(String localPath, {bool? isAndroidOverride}) {
    final trimmed = localPath.trim();
    if (trimmed.isEmpty) return trimmed;
    final registered = _androidDisplayNames[trimmed];
    if (registered != null) return registered;
    final isAndroid = isAndroidOverride ?? Platform.isAndroid;
    if (isAndroid &&
        (trimmed.startsWith('/data/user/') || trimmed.startsWith('/data/data/'))) {
      return _sanitizeFileName(trimmed, trimmed);
    }
    return trimmed;
  }

  static const List<String> _compoundExtensions = <String>[
    '.tar.gz',
    '.tar.bz2',
    '.tar.bz',
    '.tar.xz',
    '.tar.zst',
    '.tar.lz',
    '.tar.lzma',
    '.tar.lz4',
    '.tar.z',
    '.cpio.gz',
    '.sql.gz',
    '.csv.gz',
    '.json.gz',
    '.xml.gz',
    '.log.gz',
  ];

  static String _replaceExtensionWithDat(String path) {
    final lastSlash = path.lastIndexOf('/');
    final lastBackslash = path.lastIndexOf('\\');
    final lastSep = lastSlash > lastBackslash ? lastSlash : lastBackslash;
    final fileName = path.substring(lastSep + 1);
    final lowerFileName = fileName.toLowerCase();
    for (final compoundExt in _compoundExtensions) {
      if (lowerFileName.endsWith(compoundExt) &&
          fileName.length > compoundExt.length) {
        final stem = path.substring(0, path.length - compoundExt.length);
        return '$stem.dat';
      }
    }
    final lastDot = path.lastIndexOf('.');
    final hasExtension = lastDot > lastSep + 1;
    final stem = hasExtension ? path.substring(0, lastDot) : path;
    final ext = hasExtension ? path.substring(lastDot) : '';
    if (ext.toLowerCase() == '.dat') {
      return '$stem.enc.dat';
    }
    return '$stem.dat';
  }

  /// Auto-fills an adjacent encrypted `.dat` output path on desktop platforms
  /// while replacing the original extension so the source format isn't exposed.
  /// Returns `null` on Android so save actions prompt `ACTION_CREATE_DOCUMENT` (SAF)
  /// instead of silently writing only to the internal sandbox directory.
  static String? suggestEncryptedOutputPath(
    String inputPath, {
    bool? isAndroidOverride,
  }) {
    final isAndroid = isAndroidOverride ?? Platform.isAndroid;
    if (isAndroid) return null;
    final trimmed = inputPath.trim();
    if (trimmed.isEmpty) return null;
    return _replaceExtensionWithDat(trimmed);
  }

  /// Suggests a default encrypted container filename (without original extension).
  static String suggestEncryptedFileName(String inputPath) {
    final trimmed = inputPath.trim();
    if (trimmed.isEmpty) return 'encrypted_vault.dat';
    final fileName = trimmed.split(RegExp(r'[/\\]')).last;
    if (fileName.isEmpty) return 'encrypted_vault.dat';
    return _replaceExtensionWithDat(fileName);
  }

  /// Auto-fills a restored output path on desktop platforms.
  /// Returns `null` on Android so decryption prompts `ACTION_CREATE_DOCUMENT` (SAF).
  static String? suggestRestoredOutputPath(
    String encryptedPath, {
    bool? isAndroidOverride,
  }) {
    final isAndroid = isAndroidOverride ?? Platform.isAndroid;
    if (isAndroid) return null;
    final trimmed = encryptedPath.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.toLowerCase().endsWith('.dat') && trimmed.length > 4) {
      return trimmed.substring(0, trimmed.length - 4);
    }
    return '$trimmed.restored';
  }

  /// Suggests a default restored filename for native Save dialogs.
  static String suggestRestoredFileName(String encryptedPath) {
    final trimmed = encryptedPath.trim();
    if (trimmed.isEmpty) return 'restored_output';
    final fileName = trimmed.split(RegExp(r'[/\\]')).last;
    if (fileName.isEmpty) return 'restored_output';
    if (fileName.toLowerCase().endsWith('.dat') && fileName.length > 4) {
      return fileName.substring(0, fileName.length - 4);
    }
    return '$fileName.restored';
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
        displayName: localFileName,
      );
      _registerAndroidPath(localPath, localFileName);
      return localFileName;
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
    return _pickOpenPath(
      acceptedTypeGroups: Platform.isAndroid
          ? const <XTypeGroup>[keyfileGroup, allFilesGroup]
          : const <XTypeGroup>[keyfileGroup],
      initialDirectory: _parentDirIfExists(currentPath),
    );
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
    final resolved = resolveReadablePath(path);
    if (resolved.isEmpty) return KeyfileValidationResult.emptyOrMissing;
    if (!resolved.toLowerCase().endsWith('.key')) {
      return KeyfileValidationResult.invalidExtension;
    }
    try {
      final file = File(resolved);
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
    return _pickOpenPath(
      acceptedTypeGroups: const <XTypeGroup>[allFilesGroup],
      initialDirectory: _parentDirIfExists(currentPath),
    );
  }

  /// Opens native OS file chooser to select an encrypted `.dat` container.
  static Future<String?> pickStealthContainerOpen({String? currentPath}) async {
    return _pickOpenPath(
      acceptedTypeGroups: const <XTypeGroup>[stealthDatGroup, allFilesGroup],
      initialDirectory: _parentDirIfExists(currentPath),
    );
  }

  /// Opens native OS save dialog for encrypted `.dat` container output.
  static Future<String?> pickStealthContainerSave({
    String? currentPath,
    String? fallbackDirPath,
    required String suggestedName,
  }) async {
    return _pickSavePath(
      acceptedTypeGroups: const <XTypeGroup>[stealthDatGroup, allFilesGroup],
      initialDirectory:
          _parentDirIfExists(currentPath) ?? _parentDirIfExists(fallbackDirPath),
      suggestedName: _basenameOrDefault(currentPath, suggestedName),
    );
  }

  /// Opens native OS save dialog for restored decrypted output file.
  static Future<String?> pickRestoredOutputSave({
    String? currentPath,
    String? fallbackDirPath,
    required String suggestedName,
  }) async {
    return _pickSavePath(
      acceptedTypeGroups: const <XTypeGroup>[allFilesGroup],
      initialDirectory:
          _parentDirIfExists(currentPath) ?? _parentDirIfExists(fallbackDirPath),
      suggestedName: _basenameOrDefault(currentPath, suggestedName),
    );
  }
}
