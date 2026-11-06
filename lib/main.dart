import 'package:flutter/material.dart';
import 'package:pqc_kybe/screens/home_screen.dart';
import 'package:pqc_kybe/src/rust/frb_generated.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/theme/cyber_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize flutter_rust_bridge native FFI library
  await RustLib.init();

  final identityState = IdentityState();

  runApp(PqcKybeApp(identityState: identityState));
}

class PqcKybeApp extends StatelessWidget {
  final IdentityState identityState;

  const PqcKybeApp({super.key, required this.identityState});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PQC-Kybe: Physical-Entropy Hybrid Post-Quantum Crypto App',
      debugShowCheckedModeBanner: false,
      theme: CyberTheme.themeData,
      home: HomeScreen(identityState: identityState),
    );
  }
}
