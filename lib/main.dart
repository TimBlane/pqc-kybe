import 'package:flutter/material.dart';
import 'package:pqc_kybe/screens/home_screen.dart';
import 'package:pqc_kybe/services/app_preferences.dart';
import 'package:pqc_kybe/src/rust/frb_generated.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/m3_theme.dart';
import 'package:pqc_kybe/theme/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize flutter_rust_bridge native FFI library and persistent storage
  await RustLib.init();
  await AppPreferences.instance.init();

  final identityState = IdentityState();
  final localeState = LocaleState();
  final themeController = ThemeController();

  runApp(PqcKybeApp(
    identityState: identityState,
    localeState: localeState,
    themeController: themeController,
  ));
}

class PqcKybeApp extends StatefulWidget {
  final IdentityState identityState;
  final LocaleState? localeState;
  final ThemeController? themeController;

  const PqcKybeApp({
    super.key,
    required this.identityState,
    this.localeState,
    this.themeController,
  });

  @override
  State<PqcKybeApp> createState() => _PqcKybeAppState();
}

class _PqcKybeAppState extends State<PqcKybeApp> {
  late final LocaleState _localeState;
  late final ThemeController _themeController;

  @override
  void initState() {
    super.initState();
    _localeState = widget.localeState ?? LocaleState();
    _themeController = widget.themeController ?? ThemeController();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_localeState, _themeController]),
      builder: (context, _) {
        return MaterialApp(
          title: _localeState.isZh
              ? 'PQC-Kybe: 后量子安全与隐私中心'
              : 'PQC-Kybe: Post-Quantum Security & Privacy Hub',
          debugShowCheckedModeBanner: false,
          theme: M3Theme.lightTheme(_themeController.seedColor),
          darkTheme: M3Theme.darkTheme(_themeController.seedColor),
          themeMode: _themeController.themeMode,
          home: HomeScreen(
            identityState: widget.identityState,
            localeState: _localeState,
            themeController: _themeController,
          ),
        );
      },
    );
  }
}
