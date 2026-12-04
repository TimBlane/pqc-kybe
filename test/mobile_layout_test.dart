import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pqc_kybe/screens/home_screen.dart';
import 'package:pqc_kybe/screens/stealth_vault_screen.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/theme_controller.dart';
import 'package:pqc_kybe/widgets/hex_matrix_display.dart';
import 'package:pqc_kybe/widgets/holographic_keycard.dart';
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
    expect(zh.poly1305Confirmed.toLowerCase(), isNot(contains('poly1305')));
    expect(en.poly1305Confirmed.toLowerCase(), isNot(contains('poly1305')));
    expect(zh.tabEntropy, '密钥生成');
    expect(en.tabEntropy, 'GENERATE KEY');
    expect(zh.tabVault, '加密与解密');
    expect(en.tabVault, 'ENCRYPT & DECRYPT');
    expect(zh.tabModeA, '文字加解密');
    expect(en.tabModeA, 'TEXT');
    expect(zh.tabModeB, '文件加解密');
    expect(en.tabModeB, 'FILE');
    expect(zh.masterPasswordWithMin(12), '主保护口令 (≥12位)');
    expect(en.masterPasswordWithMin(12), 'Master Protection Password (≥12 chars)');
    expect(en.masterPasswordWithMin(6), 'Master Protection Password (≥6 chars)');
    expect(zh.forgeIdentity, '生成密钥库');
  });

  testWidgets('HolographicKeycard unlock button opens shared unlock dialog cleanly at 360px', (tester) async {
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
          body: HolographicKeycard(
            identityState: identityState,
            localeState: l10n,
          ),
        ),
      ),
    );

    await tester.tap(find.text(l10n.unlockExistingKeystore));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text(l10n.unlockAndLoad), findsOneWidget);
    expect(tester.takeException(), isNull);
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
    expect(find.textContaining('48.8584'), findsNothing);
    expect(find.text(l10n.plaintextHint), findsOneWidget);

    // Switch to File Stream mode and verify zero layout overflow there too.
    await tester.tap(find.text(l10n.tabModeB));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Mobile AppBar appearance menu switches theme mode and seed color at 360px', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final identityState = IdentityState(loadPersisted: false);
    final l10n = LocaleState(initialLanguage: AppLanguage.zh, persistChanges: false);
    final themeController = ThemeController(persistChanges: false);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          identityState: identityState,
          localeState: l10n,
          themeController: themeController,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(themeController.themeMode, ThemeMode.system);

    await tester.tap(find.byTooltip(l10n.appearanceSettings));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(l10n.themeModeSystem), findsOneWidget);
    expect(find.text(l10n.themeModeDark), findsOneWidget);
    expect(find.text(SeedColorPreset.deepIndigo.label(true)), findsOneWidget);

    await tester.tap(find.text(l10n.themeModeDark));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(themeController.themeMode, ThemeMode.dark);

    await tester.tap(find.byTooltip(l10n.appearanceSettings));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text(SeedColorPreset.deepIndigo.label(true)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(themeController.currentSeed, SeedColorPreset.deepIndigo);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Desktop NavigationRail keeps identical width between zh and en', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final identityState = IdentityState(loadPersisted: false);
    final l10n = LocaleState(initialLanguage: AppLanguage.zh, persistChanges: false);
    final themeController = ThemeController(persistChanges: false);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          identityState: identityState,
          localeState: l10n,
          themeController: themeController,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final zhRailWidth = tester.getSize(find.byType(NavigationRail)).width;

    l10n.setLanguage(AppLanguage.en);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final enRailWidth = tester.getSize(find.byType(NavigationRail)).width;

    expect(zhRailWidth, equals(enRailWidth));
    expect(tester.takeException(), isNull);
  });
}
