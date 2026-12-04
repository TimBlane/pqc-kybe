import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Lightweight persistent preferences stored in the OS standard user config directory:
/// - Linux/macOS: `$XDG_CONFIG_HOME/pqc_kybe/settings.json` or `~/.config/pqc_kybe/settings.json`
/// - Windows: `%APPDATA%\pqc_kybe\settings.json`
/// - Android: app private `filesDir/settings.json` (resolved via `init()`)
class AppPreferences {
  AppPreferences._();
  static final AppPreferences instance = AppPreferences._();

  static const String _keyLanguage = 'language';
  static const String _keyKnownKeystores = 'known_keystores';
  static const String _keyThemeMode = 'theme_mode';
  static const String _keyThemeSeed = 'theme_seed';
  static const MethodChannel _androidSafChannel =
      MethodChannel('io.github.timblane.pqckybe/android_saf');

  Map<String, dynamic>? _cache;
  String? _testConfigDir;
  String? _testSystemLang;
  String? _androidConfigDir;

  /// Resolves writable private app storage on Android where POSIX `HOME` /
  /// `XDG_CONFIG_HOME` variables are not set.
  Future<void> init() async {
    if (_testConfigDir != null || !Platform.isAndroid || _androidConfigDir != null) {
      return;
    }
    try {
      final vaultDir = await _androidSafChannel.invokeMethod<String>('getAppVaultDir');
      if (vaultDir != null && vaultDir.trim().isNotEmpty) {
        _androidConfigDir = Directory(vaultDir.trim()).parent.path;
        _cache = null;
      }
    } catch (_) {
      // Ignore if platform channel is unavailable (e.g. unit tests).
    }
  }

  @visibleForTesting
  void configureForTest({String? configDir, String? systemLang}) {
    _cache = null;
    _testConfigDir = configDir;
    _testSystemLang = systemLang;
    _androidConfigDir = null;
  }

  File _resolveConfigFile() {
    if (_testConfigDir != null) {
      return File('$_testConfigDir${Platform.pathSeparator}settings.json');
    }
    if (Platform.isAndroid && _androidConfigDir != null) {
      return File('$_androidConfigDir${Platform.pathSeparator}settings.json');
    }
    String baseDir;
    if (Platform.isWindows) {
      baseDir = Platform.environment['APPDATA'] ?? Directory.current.path;
    } else {
      final xdg = Platform.environment['XDG_CONFIG_HOME'];
      if (xdg != null && xdg.trim().isNotEmpty) {
        baseDir = xdg.trim();
      } else {
        final home = Platform.environment['HOME'] ?? Directory.current.path;
        baseDir = '$home${Platform.pathSeparator}.config';
      }
    }
    final sep = Platform.pathSeparator;
    return File('$baseDir${sep}pqc_kybe${sep}settings.json');
  }

  Map<String, dynamic> _readAll() {
    if (_cache != null) return _cache!;
    try {
      final file = _resolveConfigFile();
      if (file.existsSync()) {
        final raw = file.readAsStringSync();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _cache = decoded;
          return _cache!;
        }
      }
    } catch (_) {
      // Ignore corrupt or inaccessible config file
    }
    _cache = <String, dynamic>{};
    return _cache!;
  }

  void _writeAll(Map<String, dynamic> data) {
    _cache = data;
    try {
      final file = _resolveConfigFile();
      if (!file.parent.existsSync()) {
        file.parent.createSync(recursive: true);
      }
      file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(data));
    } catch (_) {
      // Non-fatal in sandboxed or read-only test environments
    }
  }

  /// Detects the operating system language ('zh' or 'en').
  static String detectSystemLanguageCode() {
    try {
      final locale = WidgetsBinding.instance.platformDispatcher.locale;
      if (locale.languageCode.toLowerCase().startsWith('zh')) {
        return 'zh';
      }
    } catch (_) {}
    try {
      final envLang = (Platform.environment['LC_ALL'] ??
              Platform.environment['LC_MESSAGES'] ??
              Platform.environment['LANGUAGE'] ??
              Platform.environment['LANG'] ??
              Platform.localeName)
          .toLowerCase();
      if (envLang.startsWith('zh')) {
        return 'zh';
      }
    } catch (_) {}
    return 'en';
  }

  /// Returns the persisted language if set; otherwise detects system language once
  /// on first launch and saves it so future launches respect user overrides.
  String getOrInitLanguage() {
    final data = _readAll();
    final saved = data[_keyLanguage];
    if (saved == 'zh' || saved == 'en') {
      return saved as String;
    }

    // First launch: detect OS locale and persist
    final detected = _testSystemLang ?? detectSystemLanguageCode();
    data[_keyLanguage] = detected;
    _writeAll(data);
    return detected;
  }

  void saveLanguage(String langCode) {
    final data = Map<String, dynamic>.from(_readAll());
    data[_keyLanguage] = langCode;
    _writeAll(data);
  }

  /// Loads only keystore paths that still physically exist on disk.
  List<String> loadExistingKeystores() {
    final data = _readAll();
    final raw = data[_keyKnownKeystores];
    if (raw is! List) return <String>[];

    final existing = <String>[];
    for (final item in raw) {
      if (item is String && item.trim().isNotEmpty && File(item).existsSync()) {
        existing.add(item);
      }
    }
    return existing;
  }

  void saveKnownKeystores(List<String> paths) {
    final data = Map<String, dynamic>.from(_readAll());
    data[_keyKnownKeystores] = paths;
    _writeAll(data);
  }

  /// Returns persisted theme mode ('system', 'light', or 'dark'); defaults to
  /// 'system' on first launch and writes it so subsequent launches stay consistent.
  String getOrInitThemeMode() {
    final data = _readAll();
    final saved = data[_keyThemeMode];
    if (saved == 'system' || saved == 'light' || saved == 'dark') {
      return saved as String;
    }
    final next = Map<String, dynamic>.from(data)..[_keyThemeMode] = 'system';
    _writeAll(next);
    return 'system';
  }

  void saveThemeMode(String modeName) {
    final data = Map<String, dynamic>.from(_readAll());
    data[_keyThemeMode] = modeName;
    _writeAll(data);
  }

  /// Returns persisted seed color preset name if valid, otherwise initializes to [defaultSeedName].
  String getOrInitThemeSeed(String defaultSeedName, Iterable<String> validNames) {
    final data = _readAll();
    final saved = data[_keyThemeSeed];
    if (saved is String && validNames.contains(saved)) {
      return saved;
    }
    final next = Map<String, dynamic>.from(data)..[_keyThemeSeed] = defaultSeedName;
    _writeAll(next);
    return defaultSeedName;
  }

  void saveThemeSeed(String seedName) {
    final data = Map<String, dynamic>.from(_readAll());
    data[_keyThemeSeed] = seedName;
    _writeAll(data);
  }
}
