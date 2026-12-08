import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pqc_kybe/services/app_preferences.dart';
import 'package:pqc_kybe/services/file_dialog_helper.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/theme_controller.dart';

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('pqc_kybe_state_test_');
    AppPreferences.instance.configureForTest(
      configDir: tempDir.path,
      systemLang: 'en',
    );
  });

  tearDown(() {
    AppPreferences.instance.configureForTest();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('LocaleState & AppPreferences persistence', () {
    test('detects system locale on first launch and keeps it on subsequent launches', () {
      AppPreferences.instance.configureForTest(
        configDir: tempDir.path,
        systemLang: 'zh',
      );

      final firstLaunch = LocaleState();
      expect(firstLaunch.language, AppLanguage.zh);
      expect(firstLaunch.isZh, isTrue);

      // Even if system locale reports 'en' on a later launch, saved 'zh' persists.
      AppPreferences.instance.configureForTest(
        configDir: tempDir.path,
        systemLang: 'en',
      );
      final secondLaunch = LocaleState();
      expect(secondLaunch.language, AppLanguage.zh);
      expect(secondLaunch.isZh, isTrue);
    });

    test('manual setLanguage and toggleLanguage persist and never revert to OS locale', () {
      AppPreferences.instance.configureForTest(
        configDir: tempDir.path,
        systemLang: 'zh',
      );

      final state = LocaleState();
      expect(state.language, AppLanguage.zh);

      state.setLanguage(AppLanguage.en);
      expect(state.language, AppLanguage.en);
      expect(state.isEn, isTrue);

      // Relaunch with OS still reporting 'zh' -> stays 'en'.
      AppPreferences.instance.configureForTest(
        configDir: tempDir.path,
        systemLang: 'zh',
      );
      final afterOverrideLaunch = LocaleState();
      expect(afterOverrideLaunch.language, AppLanguage.en);

      // Toggle back to 'zh' and verify persistence when OS reports 'en'.
      afterOverrideLaunch.toggleLanguage();
      expect(afterOverrideLaunch.language, AppLanguage.zh);

      AppPreferences.instance.configureForTest(
        configDir: tempDir.path,
        systemLang: 'en',
      );
      final afterToggleLaunch = LocaleState();
      expect(afterToggleLaunch.language, AppLanguage.zh);
    });
  });

  group('ThemeController & AppPreferences persistence', () {
    test('defaults to ThemeMode.system and quantumTeal on first launch and persists updates', () {
      final firstLaunch = ThemeController();
      expect(firstLaunch.themeMode, ThemeMode.system);
      expect(firstLaunch.currentSeed, SeedColorPreset.quantumTeal);

      firstLaunch.setThemeMode(ThemeMode.dark);
      firstLaunch.setSeedPreset(SeedColorPreset.amethystGrid);

      // Simulate fresh app restart reading from the same config directory.
      AppPreferences.instance.configureForTest(
        configDir: tempDir.path,
        systemLang: 'en',
      );
      final relaunched = ThemeController();
      expect(relaunched.themeMode, ThemeMode.dark);
      expect(relaunched.currentSeed, SeedColorPreset.amethystGrid);

      relaunched.cycleThemeMode();
      expect(relaunched.themeMode, ThemeMode.system);

      AppPreferences.instance.configureForTest(
        configDir: tempDir.path,
        systemLang: 'en',
      );
      final afterCycle = ThemeController();
      expect(afterCycle.themeMode, ThemeMode.system);
      expect(afterCycle.currentSeed, SeedColorPreset.amethystGrid);
    });
  });

  group('IdentityState known keystores', () {
    test('starts empty without phantom my_identity.kybe and rejects missing paths', () {
      final state = IdentityState(loadPersisted: false);
      expect(state.knownKeystores, isEmpty);
      expect(state.knownKeystores, isNot(contains('my_identity.kybe')));

      final missingPath = '${tempDir.path}${Platform.pathSeparator}nonexistent.kybe';
      state.addKnownKeystore(missingPath);
      expect(state.knownKeystores, isEmpty);
    });

    test('retains existing keystore files on disk and filters deleted ones on reload', () {
      final existingFile = File('${tempDir.path}${Platform.pathSeparator}real_vault.kybe');
      existingFile.writeAsStringSync('stub-keystore');

      final state = IdentityState();
      expect(state.knownKeystores, isEmpty);
      state.addKnownKeystore(existingFile.path);
      expect(state.knownKeystores, [existingFile.path]);

      // Reload from persisted settings while file still exists.
      final reloaded = IdentityState();
      expect(reloaded.knownKeystores, [existingFile.path]);

      // Delete the file from disk; next IdentityState load filters it out.
      existingFile.deleteSync();
      final afterDelete = IdentityState();
      expect(afterDelete.knownKeystores, isEmpty);
    });
  });

  group('UI localization strings', () {
    test('remove 64KB mentions and distinguish output vs select keystore labels', () {
      final chunkPattern = RegExp(r'64\s*kb', caseSensitive: false);

      for (final lang in [AppLanguage.en, AppLanguage.zh]) {
        final l10n = LocaleState(initialLanguage: lang, persistChanges: false);
        expect(l10n.tabModeB, isNot(matches(chunkPattern)));
        expect(l10n.streamEncryptDesc, isNot(matches(chunkPattern)));
        expect(l10n.keystoreOutputFile, isNot(matches(chunkPattern)));
        expect(l10n.keystoreSelectFile, isNot(matches(chunkPattern)));
        expect(l10n.keystoreOutputFile, isNotEmpty);
        expect(l10n.keystoreSelectFile, isNotEmpty);
        expect(l10n.keystoreOutputFile, isNot(equals(l10n.keystoreSelectFile)));
      }
    });
  });

  group('Strict 32-byte .key Keyfile validation', () {
    test('accepts 32-byte .key files and rejects non-.key or wrong-sized files', () {
      expect(FileDialogHelper.validateKeyfile(''), KeyfileValidationResult.emptyOrMissing);
      expect(
        FileDialogHelper.validateKeyfile('${tempDir.path}${Platform.pathSeparator}missing.key'),
        KeyfileValidationResult.emptyOrMissing,
      );

      final disguised = File('${tempDir.path}${Platform.pathSeparator}photo.png');
      disguised.writeAsBytesSync(List<int>.filled(32, 0xAA));
      expect(FileDialogHelper.validateKeyfile(disguised.path), KeyfileValidationResult.invalidExtension);

      for (final len in [0, 31, 33]) {
        final badKey = File('${tempDir.path}${Platform.pathSeparator}bad_$len.key');
        badKey.writeAsBytesSync(List<int>.filled(len, 0xBB));
        expect(FileDialogHelper.validateKeyfile(badKey.path), KeyfileValidationResult.invalidSize);
      }

      final validKey = File('${tempDir.path}${Platform.pathSeparator}valid.key');
      validKey.writeAsBytesSync(List<int>.filled(32, 0xCC));
      expect(FileDialogHelper.validateKeyfile(validKey.path), KeyfileValidationResult.valid);

      final upperKey = File('${tempDir.path}${Platform.pathSeparator}VALID.KEY');
      upperKey.writeAsBytesSync(List<int>.filled(32, 0xDD));
      expect(FileDialogHelper.validateKeyfile(upperKey.path), KeyfileValidationResult.valid);
    });

    test('maps validation failures to clear localized messages', () {
      for (final lang in [AppLanguage.en, AppLanguage.zh]) {
        final l10n = LocaleState(initialLanguage: lang, persistChanges: false);
        expect(l10n.keyfileErrorMessage(KeyfileValidationResult.emptyOrMissing), l10n.keyfileNotFound);
        expect(l10n.keyfileErrorMessage(KeyfileValidationResult.invalidExtension), l10n.keyfileInvalidFormat);
        expect(l10n.keyfileErrorMessage(KeyfileValidationResult.invalidSize), l10n.keyfileInvalidFormat);
      }
    });
  });

  group('Android restart path resolution & SAF output path helpers', () {
    test('resolves short basename back to persisted real path across simulated restart', () {
      FileDialogHelper.resetAndroidPathCacheForTest();
      addTearDown(FileDialogHelper.resetAndroidPathCacheForTest);

      final persistedFile = File('${tempDir.path}${Platform.pathSeparator}vault_id.kybe');
      persistedFile.writeAsStringSync('stub-keystore');

      // Simulate fresh app launch where _androidRealPaths cache starts empty,
      // yet UI fills the short display name from knownKeystores.
      final shortLabel = FileDialogHelper.displayLabelFor(
        persistedFile.path,
        isAndroidOverride: true,
      );
      expect(
        FileDialogHelper.resolveReadablePath(
          shortLabel,
          knownPaths: [persistedFile.path],
          isAndroidOverride: true,
        ),
        persistedFile.path,
      );

      // Registering known path directly also restores reverse mapping.
      FileDialogHelper.resetAndroidPathCacheForTest();
      FileDialogHelper.registerKnownPath(
        persistedFile.path,
        displayName: 'vault_id.kybe',
        isAndroidOverride: true,
      );
      expect(
        FileDialogHelper.resolveReadablePath('vault_id.kybe', isAndroidOverride: true),
        persistedFile.path,
      );
    });

    test('replaces source extension with .dat and suppresses Android auto-filled paths', () {
      expect(
        FileDialogHelper.suggestEncryptedOutputPath('report.pdf', isAndroidOverride: true),
        isNull,
      );
      expect(
        FileDialogHelper.suggestRestoredOutputPath('report.dat', isAndroidOverride: true),
        isNull,
      );
      expect(
        FileDialogHelper.suggestEncryptedOutputPath('/tmp/report.pdf', isAndroidOverride: false),
        '/tmp/report.dat',
      );
      expect(
        FileDialogHelper.suggestEncryptedOutputPath('C:\\Docs\\my.contract.pdf', isAndroidOverride: false),
        'C:\\Docs\\my.contract.dat',
      );
      expect(
        FileDialogHelper.suggestEncryptedOutputPath('/tmp/archive.tar.gz', isAndroidOverride: false),
        '/tmp/archive.dat',
      );
      expect(
        FileDialogHelper.suggestEncryptedOutputPath('/tmp/db.sql.gz', isAndroidOverride: false),
        '/tmp/db.dat',
      );
      expect(
        FileDialogHelper.suggestEncryptedOutputPath('/tmp/v1.2/README', isAndroidOverride: false),
        '/tmp/v1.2/README.dat',
      );
      expect(
        FileDialogHelper.suggestEncryptedOutputPath('/tmp/.env', isAndroidOverride: false),
        '/tmp/.env.dat',
      );
      expect(
        FileDialogHelper.suggestEncryptedOutputPath('/tmp/vault.dat', isAndroidOverride: false),
        '/tmp/vault.enc.dat',
      );
      expect(
        FileDialogHelper.suggestEncryptedFileName('/storage/emulated/0/Download/report.pdf'),
        'report.dat',
      );
      expect(
        FileDialogHelper.suggestEncryptedFileName(''),
        'encrypted_vault.dat',
      );
      expect(
        FileDialogHelper.suggestRestoredOutputPath('/tmp/report.dat', isAndroidOverride: false),
        '/tmp/report',
      );
      expect(
        FileDialogHelper.suggestRestoredOutputPath('/tmp/report.pdf.dat', isAndroidOverride: false),
        '/tmp/report.pdf',
      );
      expect(
        FileDialogHelper.suggestRestoredFileName('/tmp/report.dat'),
        'report',
      );
    });
  });
}
