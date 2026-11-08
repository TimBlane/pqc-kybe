import 'package:flutter/material.dart';
import 'package:pqc_kybe/screens/home_screen.dart';
import 'package:pqc_kybe/src/rust/frb_generated.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/cyber_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize flutter_rust_bridge native FFI library
  await RustLib.init();

  final identityState = IdentityState();
  final localeState = LocaleState();

  runApp(PqcKybeApp(
    identityState: identityState,
    localeState: localeState,
  ));
}

class PqcKybeApp extends StatefulWidget {
  final IdentityState identityState;
  final LocaleState? localeState;

  const PqcKybeApp({
    super.key,
    required this.identityState,
    this.localeState,
  });

  @override
  State<PqcKybeApp> createState() => _PqcKybeAppState();
}

class _PqcKybeAppState extends State<PqcKybeApp> {
  late final LocaleState _localeState;

  @override
  void initState() {
    super.initState();
    _localeState = widget.localeState ?? LocaleState();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _localeState,
      builder: (context, _) {
        return MaterialApp(
          title: _localeState.isZh
              ? 'PQC-Kybe: 物理熵混合后量子密码学工作台'
              : 'PQC-Kybe: Physical-Entropy Hybrid Post-Quantum Crypto Workstation',
          debugShowCheckedModeBanner: false,
          theme: CyberTheme.themeData,
          home: HomeScreen(
            identityState: widget.identityState,
            localeState: _localeState,
          ),
        );
      },
    );
  }
}
