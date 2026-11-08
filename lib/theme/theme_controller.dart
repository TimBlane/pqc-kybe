import 'package:flutter/material.dart';

enum SeedColorPreset {
  quantumTeal(Color(0xFF006A60), '量子青', 'Quantum Teal'),
  deepIndigo(Color(0xFF3F51B5), '深空靛蓝', 'Deep Indigo'),
  amethystGrid(Color(0xFF6750A4), '紫晶格', 'Amethyst Grid'),
  tacticalForest(Color(0xFF2E6C40), '战术森绿', 'Tactical Forest');

  final Color color;
  final String labelZh;
  final String labelEn;

  const SeedColorPreset(this.color, this.labelZh, this.labelEn);

  String label(bool isZh) => isZh ? labelZh : labelEn;
}

class ThemeController extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.system;
  SeedColorPreset _currentSeed = SeedColorPreset.quantumTeal;

  ThemeMode get themeMode => _themeMode;
  SeedColorPreset get currentSeed => _currentSeed;
  Color get seedColor => _currentSeed.color;

  bool isDarkMode(BuildContext context) {
    if (_themeMode == ThemeMode.dark) return true;
    if (_themeMode == ThemeMode.light) return false;
    return MediaQuery.platformBrightnessOf(context) == Brightness.dark;
  }

  void setThemeMode(ThemeMode mode) {
    if (_themeMode != mode) {
      _themeMode = mode;
      notifyListeners();
    }
  }

  void setSeedPreset(SeedColorPreset preset) {
    if (_currentSeed != preset) {
      _currentSeed = preset;
      notifyListeners();
    }
  }

  void cycleThemeMode() {
    switch (_themeMode) {
      case ThemeMode.system:
        _themeMode = ThemeMode.light;
        break;
      case ThemeMode.light:
        _themeMode = ThemeMode.dark;
        break;
      case ThemeMode.dark:
        _themeMode = ThemeMode.system;
        break;
    }
    notifyListeners();
  }
}
