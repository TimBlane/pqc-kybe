import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:pqc_kybe/services/app_preferences.dart';
import 'package:pqc_kybe/services/file_dialog_helper.dart';
import 'package:pqc_kybe/src/rust/api/pqc_api.dart';

/// Global state manager for active user identity / keystore session.
class IdentityState extends ChangeNotifier {
  PublicKeyInfo? _currentIdentity;
  String? _keystorePath;
  final Set<String> _knownKeystores = <String>{};
  final bool _persistKeystores;

  IdentityState({bool loadPersisted = true}) : _persistKeystores = loadPersisted {
    if (loadPersisted) {
      final loaded = AppPreferences.instance.loadExistingKeystores();
      _knownKeystores.addAll(loaded);
      for (final path in loaded) {
        FileDialogHelper.registerKnownPath(path);
      }
    }
  }

  PublicKeyInfo? get currentIdentity => _currentIdentity;
  String? get keystorePath => _keystorePath;
  bool get hasIdentity => _currentIdentity != null;

  /// Returns only keystore paths that actually exist on disk.
  List<String> get knownKeystores =>
      _knownKeystores.where((p) => File(p).existsSync()).toList();

  Uint8List? get publicKeyBytes => _currentIdentity?.publicKeyBytes;

  String get fullFingerprint => _currentIdentity?.fingerprintHex ?? '';

  String get abbreviatedFingerprint {
    if (_currentIdentity == null) return 'No Identity';
    final fp = _currentIdentity!.fingerprintHex;
    if (fp.length <= 16) return fp;
    return '0x${fp.substring(0, 8)}...${fp.substring(fp.length - 8)}';
  }

  void addKnownKeystore(String path) {
    final trimmed = path.trim();
    if (trimmed.isNotEmpty && File(trimmed).existsSync() && !_knownKeystores.contains(trimmed)) {
      _knownKeystores.add(trimmed);
      FileDialogHelper.registerKnownPath(trimmed);
      if (_persistKeystores) {
        AppPreferences.instance.saveKnownKeystores(knownKeystores);
      }
      notifyListeners();
    }
  }

  void removeKnownKeystore(String path) {
    if (_knownKeystores.remove(path)) {
      if (_persistKeystores) {
        AppPreferences.instance.saveKnownKeystores(knownKeystores);
      }
      notifyListeners();
    }
  }

  void setIdentity(PublicKeyInfo identity, String path) {
    _currentIdentity = identity;
    _keystorePath = path;
    addKnownKeystore(path);
    notifyListeners();
  }

  void lockIdentity() {
    _currentIdentity = null;
    _keystorePath = null;
    notifyListeners();
  }

  static String bytesToHex(List<int> bytes) {
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static Uint8List? hexToBytes(String hex) {
    final clean = hex.replaceAll(RegExp(r'\s+'), '').toLowerCase();
    if (clean.length % 2 != 0) return null;
    final result = Uint8List(clean.length ~/ 2);
    for (int i = 0; i < clean.length; i += 2) {
      final byte = int.tryParse(clean.substring(i, i + 2), radix: 16);
      if (byte == null) return null;
      result[i ~/ 2] = byte;
    }
    return result;
  }
}
