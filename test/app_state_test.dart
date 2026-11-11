import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pqc_kybe/services/app_preferences.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/state/locale_state.dart';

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
}
