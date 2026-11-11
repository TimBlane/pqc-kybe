import 'dart:io';
import 'package:file_selector/file_selector.dart';

/// Unified wrapper around native OS file open/save dialogs via `file_selector`.
class FileDialogHelper {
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

  /// Opens native OS save dialog to choose save path for a `.kybe` keystore.
  static Future<String?> pickKeystoreSave({
    String? currentPath,
    required String suggestedName,
  }) async {
    final loc = await getSaveLocation(
      acceptedTypeGroups: const <XTypeGroup>[kybeGroup, allFilesGroup],
      initialDirectory: _parentDirIfExists(currentPath),
      suggestedName: _basenameOrDefault(currentPath, suggestedName),
    );
    if (loc == null) return null;
    final p = loc.path.trim();
    if (p.isEmpty) return null;
    return p.endsWith('.kybe') ? p : '$p.kybe';
  }

  /// Opens native OS file chooser to pick any physical file as a Keyfile.
  static Future<String?> pickKeyfileOpen({String? currentPath}) async {
    final file = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[keyfileGroup, allFilesGroup],
      initialDirectory: _parentDirIfExists(currentPath),
    );
    return file?.path;
  }

  /// Opens native OS save dialog to export/save a newly generated `.key` file.
  static Future<String?> pickKeyfileSave({
    String? currentPath,
    required String suggestedName,
  }) async {
    final loc = await getSaveLocation(
      acceptedTypeGroups: const <XTypeGroup>[keyfileGroup, allFilesGroup],
      initialDirectory: _parentDirIfExists(currentPath),
      suggestedName: _basenameOrDefault(currentPath, suggestedName),
    );
    if (loc == null) return null;
    final p = loc.path.trim();
    if (p.isEmpty) return null;
    return p.endsWith('.key') ? p : '$p.key';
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
    final loc = await getSaveLocation(
      acceptedTypeGroups: const <XTypeGroup>[stealthDatGroup, allFilesGroup],
      initialDirectory: _parentDirIfExists(currentPath),
      suggestedName: _basenameOrDefault(currentPath, suggestedName),
    );
    return loc?.path;
  }

  /// Opens native OS save dialog for restored decrypted output file.
  static Future<String?> pickRestoredOutputSave({
    String? currentPath,
    required String suggestedName,
  }) async {
    final loc = await getSaveLocation(
      acceptedTypeGroups: const <XTypeGroup>[allFilesGroup],
      initialDirectory: _parentDirIfExists(currentPath),
      suggestedName: _basenameOrDefault(currentPath, suggestedName),
    );
    return loc?.path;
  }
}
