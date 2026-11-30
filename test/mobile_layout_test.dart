import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pqc_kybe/screens/stealth_vault_screen.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/widgets/hex_matrix_display.dart';
import 'package:pqc_kybe/widgets/lattice_canvas.dart';
import 'package:pqc_kybe/widgets/stealth_header_inspector.dart';

void main() {
  testWidgets('HexMatrixDisplay renders cleanly at 360px width without overflow', (tester) async {
    final l10n = LocaleState(initialLanguage: AppLanguage.zh, persistChanges: false);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: HexMatrixDisplay(
                visualDigestHex: '0123456789abcdef' * 4,
                accumulatedBits: 1280.0,
                progress: 1.0,
                isReady: true,
                localeState: l10n,
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('100.0%'), findsOneWidget);
    expect(find.textContaining('512.0 / 512.0 bits'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Dragging inside LatticeEntropyCanvas does not scroll parent SingleChildScrollView', (tester) async {
    final l10n = LocaleState(initialLanguage: AppLanguage.zh, persistChanges: false);
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            height: 600,
            child: SingleChildScrollView(
              controller: scrollController,
              child: Column(
                children: [
                  SizedBox(
                    height: 320,
                    child: LatticeEntropyCanvas(
                      onEntropyUpdate: (_) {},
                      isReady: false,
                      localeState: l10n,
                    ),
                  ),
                  const SizedBox(height: 800),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final canvasCenter = tester.getCenter(find.byType(LatticeEntropyCanvas));
    final gesture = await tester.startGesture(
      canvasCenter,
      kind: PointerDeviceKind.touch,
    );
    await gesture.moveBy(const Offset(0, -140));
    await gesture.moveBy(const Offset(25, -80));
    await gesture.up();
    await tester.pump();

    expect(scrollController.offset, 0.0);
  });

  test('Updated localization wording removes overly absolute claims and jargon', () {
    final zh = LocaleState(initialLanguage: AppLanguage.zh, persistChanges: false);
    final en = LocaleState(initialLanguage: AppLanguage.en, persistChanges: false);

    expect(zh.schemeStrongDesc, '纯记忆口令模式。无需外部物理文件，强制要求 12 位以上密码组合。');
    expect(zh.keyfileCreatedToast, 'key文件已保存:');
    expect(zh.schemeKeyfileDesc, isNot(contains('绝对无法')));
    expect(en.schemeKeyfileDesc, isNot(contains('Impossible to crack')));
    expect(zh.streamEncryptDesc, isNot(contains('彻底免疫')));
    expect(zh.zeroPlaintextPolicy, isNot(contains('UTF-8')));
    expect(zh.poly1305Confirmed.toLowerCase(), isNot(contains('poly1305')));
    expect(en.poly1305Confirmed.toLowerCase(), isNot(contains('poly1305')));
  });

  testWidgets('StealthHeaderInspector renders cleanly at 360px width without overflow', (tester) async {
    for (final lang in [AppLanguage.zh, AppLanguage.en]) {
      final l10n = LocaleState(initialLanguage: lang, persistChanges: false);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: StealthHeaderInspector(
                  headerBytes: List<int>.generate(32, (i) => (i * 37) & 0xff),
                  localeState: l10n,
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('StealthVaultScreen renders cleanly at 360px width in memory and file modes', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final identityState = IdentityState(loadPersisted: false);
    final l10n = LocaleState(initialLanguage: AppLanguage.zh, persistChanges: false);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StealthVaultScreen(
            identityState: identityState,
            localeState: l10n,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Switch to File Stream mode and verify zero layout overflow there too.
    await tester.tap(find.text(l10n.tabModeB));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
