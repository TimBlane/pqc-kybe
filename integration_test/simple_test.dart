import 'package:flutter_test/flutter_test.dart';
import 'package:pqc_kybe/main.dart';
import 'package:pqc_kybe/src/rust/frb_generated.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => await RustLib.init());
  testWidgets('App starts with cyber UI', (WidgetTester tester) async {
    await tester.pumpWidget(PqcKybeApp(identityState: IdentityState()));
    expect(find.text('PQC-KYBE'), findsOneWidget);
  });
}

