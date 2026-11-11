import 'package:flutter/material.dart';
import 'package:pqc_kybe/services/app_preferences.dart';
import 'package:pqc_kybe/services/file_dialog_helper.dart';

enum AppLanguage {
  en,
  zh,
}

class LocaleState extends ChangeNotifier {
  late AppLanguage _language;
  final bool persistChanges;

  LocaleState({AppLanguage? initialLanguage, this.persistChanges = true}) {
    if (initialLanguage != null) {
      _language = initialLanguage;
    } else {
      final code = AppPreferences.instance.getOrInitLanguage();
      _language = code == 'zh' ? AppLanguage.zh : AppLanguage.en;
    }
  }

  AppLanguage get language => _language;
  bool get isZh => _language == AppLanguage.zh;
  bool get isEn => _language == AppLanguage.en;

  void toggleLanguage() {
    _language = _language == AppLanguage.zh ? AppLanguage.en : AppLanguage.zh;
    if (persistChanges) {
      AppPreferences.instance.saveLanguage(_language == AppLanguage.zh ? 'zh' : 'en');
    }
    notifyListeners();
  }

  void setLanguage(AppLanguage lang) {
    if (_language != lang) {
      _language = lang;
      if (persistChanges) {
        AppPreferences.instance.saveLanguage(_language == AppLanguage.zh ? 'zh' : 'en');
      }
      notifyListeners();
    }
  }

  // =========================================================================
  // Localized Text Lookups
  // =========================================================================

  // Top Bar & App
  String get appTitle => 'PQC-KYBE';
  String get appSubtitle => isZh
      ? '后量子密码学工作台'
      : 'Post-Quantum Cryptographic Workstation';
  String get tabEntropy => isZh ? '物理熵池与身份锻造' : 'ENTROPY & FORGE';
  String get tabVault => isZh ? '隐蔽容器工作台' : 'STEALTH VAULT';
  String get noIdentityMounted => isZh ? '未加载后量子身份' : 'NO IDENTITY MOUNTED';
  String get locked => isZh ? '已锁定' : 'LOCKED';

  // Identity Enclave Dialog
  String get activeEnclaveSpec => isZh ? '活动身份安全区规格' : 'ACTIVE IDENTITY ENCLAVE SPEC';
  String get hardwareMemorySealed => isZh
      ? '物理内存已锁定 (ZeroizeOnDrop)'
      : 'Hardware Memory Sealed (ZeroizeOnDrop)';
  String get keystoreLocation => isZh ? '密钥库文件路径:' : 'Keystore File Location:';
  String get ramSessionOnly => isZh ? '仅内存会话' : 'RAM Session Only';
  String get fullFingerprintLabel => isZh
      ? '完整 SHA3-256 公钥指纹 (64 字符):'
      : 'Full SHA3-256 Fingerprint (64 Chars):';
  String get hybridPkLabel => isZh
      ? '后量子混合公钥 (1600 字节: 32B X25519 + 1568B ML-KEM-1024):'
      : 'Hybrid Public Key (1600 Bytes: 32B X25519 + 1568B ML-KEM-1024):';
  String get copy1600bPk => isZh ? '复制 1600B 完整公钥' : 'COPY 1600B PUBLIC KEY';
  String get close => isZh ? '关闭' : 'CLOSE';
  String get pkCopiedToast => isZh ? '公钥十六进制已复制到剪贴板' : 'Public key hex copied to clipboard';
  String get identityLockedToast => isZh ? '身份已锁定，内存私钥已彻底抹除' : 'Identity locked and zeroized';

  // Entropy Screen
  String get entropyScreenTitle => isZh
      ? '物理熵池与身份锻造台'
      : 'PHYSICAL ENTROPY SPONGE & FORGE';
  String get entropyScreenSubtitle => isZh
      ? '微秒级高频差分采样 (Shake256 海绵模型)'
      : 'Microsecond Differential Sampling (Shake256 Sponge)';
  String get resetPool => isZh ? '重置熵池' : 'RESET POOL';
  String get loadKeystore => isZh ? '加载密钥库' : 'LOAD KEYSTORE';
  String get swipeCanvasGuidance => isZh
      ? '滑动或移动光标以扰动格点晶格'
      : 'SWIPE OR MOVE POINTER TO DISTORT LATTICE NODES';
  String get canvasSubGuidance => isZh
      ? '采集微秒级时钟抖动与非线性坐标差分混入 Shake256'
      : 'Harvests microsecond jitter and non-linear differentials into Shake256';
  String get roboticMotionWarning => isZh
      ? '检测到机械匀速直线轨迹 (Δbits < 0.01)'
      : 'ROBOTIC / LINEAR TRAJECTORY DETECTED (Δbits < 0.01)';
  String get nonLinearTip => isZh
      ? '做无序变速曲线运动可最大化物理最小熵'
      : 'Non-linear speed & curvature maximize min-entropy';
  String get hexMatrixTitle => isZh
      ? '十六进制实时跳动摘要矩阵'
      : 'HEXADECIMAL VISUAL DIGEST MATRIX';
  String get hexMatrixSub => isZh
      ? 'Shake256 海绵状态 32 字节持续挤出摘要 (公开安全展示)'
      : 'Continuous 32-byte Shake256 sponge squeeze state (Safe to display)';
  String get accumulatedMinEntropy => isZh ? '累计物理最小熵' : 'ACCUMULATED MIN-ENTROPY';
  String get thresholdTarget => isZh ? '目标阈值: 512.0 比特' : 'THRESHOLD: 512.0 BITS';
  String get sufficientEntropy => isZh
      ? '物理熵累积充足 (≥ 512 比特)'
      : 'SUFFICIENT ENTROPY ACCUMULATED (≥ 512 BITS)';
  String get readyToForgeDesc => isZh
      ? '物理熵海绵已饱和。强制混入 64 字节系统 OsRng 随机熵并挤出确定性安全种子，以铸造后量子混合身份。'
      : 'The physical entropy sponge is saturated. Squeeze deterministic seed with OsRng injection to forge your ML-KEM-1024 + X25519 identity.';
  String get forgeIdentity => isZh ? '锻造后量子身份' : 'FORGE IDENTITY';
  String get forging => isZh ? '铸造中...' : 'FORGING...';

  // Forge Dialog
  String get forgeDialogTitle => isZh
      ? '锻造后量子混合身份'
      : 'FORGE POST-QUANTUM IDENTITY';
  String get forgeDialogSub => isZh
      ? 'ML-KEM-1024 + X25519 密钥库封装'
      : 'ML-KEM-1024 + X25519 Keystore Envelope';
  String get forgeDialogDesc => isZh
      ? '物理熵已达到 512 比特。安全种子将在 RAM 中由 mlock 锁定保护，强制混入 64 字节系统 OsRng，并使用 Argon2id + XChaCha20Poly1305 封印加密持久化。'
      : 'Physical entropy reached 512 bits. The seed will be locked in RAM with mlock, mixed with 64 bytes of OsRng, and sealed into an Argon2id + XChaCha20Poly1305 keystore envelope.';
  String get keystoreOutputFile => isZh
      ? '密钥库保存路径 (.kybe)'
      : 'Keystore Save Path (.kybe)';
  String get keystoreSelectFile => isZh
      ? '选择密钥库文件 (.kybe)'
      : 'Select Keystore File (.kybe)';
  String get browseFile => isZh ? '浏览选择文件' : 'Browse File';
  String get chooseSaveLocation => isZh ? '选择保存位置' : 'Choose Save Location';
  String get autoGenerateName => isZh ? '自动生成文件名' : 'Auto-generate Name';
  String get forgePathHint => isZh
      ? '选择保存位置，或由系统保存弹窗命名 (.kybe)'
      : 'Choose save path via dialog (.kybe)';
  String get loadPathHint => isZh
      ? '点击右侧图标选择已有 .kybe 密钥库文件'
      : 'Click icon to select an existing .kybe keystore';
  String get keyfilePathHint => isZh
      ? '生成或选择本应用专用的 32 字节 .key 文件'
      : 'Generate or select an app-generated 32-byte .key file';
  String get masterPassword => isZh ? '主保护口令' : 'Master Protection Password';
  String get confirmPassword => isZh ? '确认口令' : 'Confirm Password';
  String get zeroPlaintextPolicy => isZh
      ? '零明文留存规范：口令作为 UTF-8 字节直接发送至 Rust，并在内存中即刻被 Zeroize 清零抹除。'
      : 'Zero-Plaintext Policy: Passwords are sent directly as UTF-8 bytes to Rust and immediately zeroized in place.';
  String get cancel => isZh ? '取消' : 'CANCEL';
  String get passwordsDoNotMatch => isZh ? '两次输入的口令不一致' : 'Passwords do not match';
  String get passwordEmpty => isZh ? '口令不能为空' : 'Password cannot be empty';
  String get specifyKeystorePath => isZh ? '请先选择密钥库文件或保存路径' : 'Please select a keystore file or save path';
  String get keystoreNotFound => isZh ? '选择的密钥库文件不存在，请重新选择' : 'Selected keystore file does not exist';
  String get identityForgedSuccess => isZh ? '后量子身份铸造成功' : 'IDENTITY FORGED SUCCESSFULLY';

  // Protection Schemes & Keyfile
  String get schemeLabel => isZh ? '安全保护方案' : 'PROTECTION SCHEME';
  String get schemeStrongPassphrase => isZh ? '方案 A: 高强度口令 (≥12位)' : 'Scheme A: Strong Passphrase (≥12 chars)';
  String get schemeTwoFactorKeyfile => isZh ? '方案 B: 双因子密钥文件 (口令 + Keyfile)' : 'Scheme B: 2FA Keyfile (Password + Keyfile)';
  String get schemeStrongDesc => isZh
      ? '纯记忆口令模式。无需外部物理文件，强制要求 12 位以上高熵组合，完全依赖强大的 Argon2id 内存硬度防御离线暴力破解。'
      : 'Memory-only passphrase mode. No external file needed, strictly requires 12+ characters to defend against offline brute force with Argon2id memory hardness.';
  String get schemeKeyfileDesc => isZh
      ? '双因子物理隔离模式。口令可设为较短易记（≥6位），但必须绑定本应用生成的 32 字节 .key 密钥文件（如存放在 U 盘）。若缺失该 .key 文件，即使口令泄露也绝对无法破解。'
      : 'Two-factor physical isolation mode. Password can be shorter (≥6 chars), strictly bound to a 32-byte .key Keyfile generated by this app (e.g. stored on a USB drive). Impossible to crack without the .key file.';
  String get keyfilePathLabel => isZh ? 'Keyfile 密钥文件 (.key)' : 'Keyfile (.key)';
  String get generateNewKeyfile => isZh ? '生成新 Keyfile' : 'Generate New Keyfile';
  String get keyfileCreatedToast => isZh ? '32 字节高熵 Keyfile 已生成并保存:' : '32-byte high-entropy Keyfile generated:';
  String get keyfileNotFound => isZh ? '指定的 .key 密钥文件不存在，请核对路径' : '.key Keyfile not found at specified path';
  String get keyfileInvalidFormat => isZh
      ? '无效的 Keyfile：仅支持本应用生成的 32 字节 .key 文件'
      : 'Invalid Keyfile: only 32-byte .key files generated by this app are supported';
  String get keyfileRequired => isZh ? '方案 B 必须生成或选择本应用的 32 字节 .key 文件' : 'Scheme B requires a valid 32-byte .key Keyfile';

  String keyfileErrorMessage(KeyfileValidationResult result) {
    switch (result) {
      case KeyfileValidationResult.valid:
        return '';
      case KeyfileValidationResult.emptyOrMissing:
        return keyfileNotFound;
      case KeyfileValidationResult.invalidExtension:
      case KeyfileValidationResult.invalidSize:
        return keyfileInvalidFormat;
    }
  }
  String get passwordTooShortSchemeA => isZh ? '方案 A 强制要求口令长度至少为 12 位' : 'Scheme A requires at least 12 characters';
  String get passwordTooShortSchemeB => isZh ? '方案 B 口令长度至少为 6 位' : 'Scheme B requires at least 6 characters';
  String get useKeyfileOption => isZh ? '附加 Keyfile 密钥文件' : 'Attach Keyfile';
  String get pwStrengthWeak => isZh ? '弱 (不足 12 位)' : 'Weak (<12 chars)';
  String get pwStrengthGood => isZh ? '良好 (12-15 位)' : 'Good (12-15 chars)';
  String get pwStrengthStrong => isZh ? '极强 (≥16 位)' : 'Strong (≥16 chars)';

  // Keystore Backup Copy (Scene A)
  String get backupKeystore => isZh ? '另存为备份副本' : 'Backup Copy';
  String get backupDialogTitle => isZh ? '另存密钥库备份副本' : 'Save Keystore Backup Copy';
  String get backupTargetLocation => isZh ? '备份副本保存目标路径' : 'Backup Destination Path';
  String get createBackup => isZh ? '创建备份' : 'Create Backup';
  String get backupSuccessToast => isZh ? '密钥库副本已成功备份至:' : 'Keystore backup saved to:';
  String get sourceKeystoreNotFound => isZh ? '当前密钥库源文件不存在' : 'Current source keystore file not found';
  String get securedWithArgon2 => isZh
      ? '已通过 Argon2id + XChaCha20Poly1305 高强度封印保护'
      : 'Secured with Argon2id + XChaCha20Poly1305';
  String get savedKeystore => isZh ? '保存的密钥库:' : 'Saved Keystore:';
  String get activateInWorkstation => isZh ? '在工作台中激活' : 'ACTIVATE IN WORKSTATION';

  // Load Dialog
  String get loadKeystoreTitle => isZh ? '加载已有密钥库' : 'LOAD EXISTING KEYSTORE';
  String get unlockPassword => isZh ? '解锁口令' : 'Unlock Password';
  String get unlockAndLoad => isZh ? '解密并装载' : 'UNLOCK & LOAD';
  String get identityUnlockedToast => isZh ? '身份已成功解锁:' : 'Identity unlocked:';

  // Holographic Keycard
  String get cardTitle => isZh ? '后量子全息密钥卡' : 'PQC HARDWARE KEYCARD';
  String get activeEnclaveSession => isZh ? '硬件安全区活动会话' : 'ACTIVE ENCLAVE SESSION';
  String get noIdentityMountedCard => isZh ? '未挂载任何身份' : 'NO IDENTITY MOUNTED';
  String get sealedRam => isZh ? '物理内存锁定' : 'SEALED RAM';
  String get idleStatus => isZh ? '空闲待机' : 'IDLE';
  String get keystoreStorage => isZh ? '密钥库存储路径' : 'KEYSTORE STORAGE';
  String get sha3FingerprintTitle => isZh ? 'SHA3-256 身份公钥指纹' : 'SHA3-256 IDENTITY FINGERPRINT';
  String get copy => isZh ? '复制' : 'COPY';
  String get copy1600bPubKey => isZh ? '复制 1600B 完整公钥' : 'COPY 1600B PUBLIC KEY';
  String get unlockExistingKeystore => isZh ? '解锁已有密钥库' : 'UNLOCK EXISTING KEYSTORE';
  String get lockIdentitySession => isZh ? '锁定当前身份会话' : 'Lock Identity Session';
  String get fullPkHexCopied => isZh ? '完整 1600 字节公钥十六进制已复制' : 'Full 1600-byte Public Key Hex copied';
  String get fpCopied => isZh ? '公钥指纹已复制到剪贴板' : 'Fingerprint copied to clipboard';

  // Stealth Header Inspector
  String get inspectorTitle => isZh
      ? '隐蔽文件头伪随机白噪声检查器 (前 32 字节)'
      : 'STEALTH HEADER NOISE INSPECTOR (FIRST 32 BYTES)';
  String get zeroMagicBytes => isZh
      ? '已通过无特征魔数探测防御 (高强度抗取证伪随机)'
      : 'ZERO MAGIC BYTES DETECTED (HIGH-ENTROPY STEALTH)';
  String get awaitingCiphertext => isZh ? '等待密文数据生成' : 'AWAITING CIPHERTEXT';
  String get shannonEntropyLabel => isZh ? '经验香农熵: ' : 'SHANNON ENTROPY: ';
  String get uniformWhiteNoise => isZh ? '(高离散均匀白噪声)' : '(Uniform White Noise)';
  String get suboptimal => isZh ? '(分布异常)' : '(Sub-optimal)';
  String get formatBlinded => isZh
      ? '格式: 随机 SALT 盲化无指纹'
      : 'FORMAT: RANDOM SALT BLINDED';

  // Stealth Vault
  String get tabModeA => isZh
      ? '模式 A: 即时内存文本加解密'
      : 'MODE A: INSTANT MEMORY / TEXT VAULT';
  String get tabModeB => isZh
      ? '模式 B: 流式分块文件容器'
      : 'MODE B: STREAM CHUNKED FILE VAULT';
  String get hybridKemEncryptTitle => isZh
      ? '后量子混合 KEM 加密 (X25519 + ML-KEM-1024)'
      : 'HYBRID KEM ENCRYPTION';
  String get charsLabel => isZh ? '字符 /' : 'chars /';
  String get bytesLabel => isZh ? '字节' : 'bytes';
  String get plaintextLabel => isZh ? '机密明文载荷' : 'Plaintext Secret Payload';
  String get plaintextHint => isZh ? '输入需要加密保护的机密明文...' : 'Enter secret text to seal...';
  String get recipientPkLabel => isZh
      ? '接收方混合公钥 (1600 字节 Hex)'
      : 'Recipient Hybrid Public Key (1600 Bytes Hex)';
  String get encryptData => isZh ? '执行混合加密' : 'ENCRYPT DATA';
  String get encrypting => isZh ? '加密计算中...' : 'ENCRYPTING...';
  String get ciphertextBase64 => isZh ? '密文数据 (BASE64:' : 'CIPHERTEXT (BASE64:';
  String get hybridKemDecryptTitle => isZh
      ? '后量子混合 KEM 解密与 AEAD 验签'
      : 'HYBRID KEM DECRYPTION & AEAD VERIFY';
  String get ciphertextPayloadLabel => isZh
      ? '密文载荷 (Base64 或十六进制)'
      : 'Ciphertext Payload (Base64 or Hex)';
  String get ciphertextPayloadHint => isZh ? '粘贴密文数据...' : 'Paste ciphertext...';
  String get decryptData => isZh ? '解密数据并校验 AEAD 标签' : 'DECRYPT & VALIDATE AEAD';
  String get decrypting => isZh ? '解密计算中...' : 'DECRYPTING...';
  String get poly1305Confirmed => isZh
      ? 'POLY1305 AEAD 完整性认证通过 (0 篡改，数据真实完整)'
      : 'POLY1305 AUTHENTICATION CONFIRMED (0-TAMPERING)';

  // File Vault
  String get streamEncryptTitle => isZh
      ? '大文件流式隐蔽容器加密 (.DAT)'
      : 'LARGE FILE STREAM ENCRYPTION (STEALTH .DAT)';
  String get streamEncryptDesc => isZh
      ? '按连续认证分块对任意大小文件流式加密。容器头无任何固定魔数特征，并在每个分块的 Poly1305 AAD 中严格绑定分块序号与尾部标识，彻底免疫截断攻击。'
      : 'Encrypts arbitrary files in authenticated stream chunks. The container header has no fixed magic bytes and binds chunk sequence index into Poly1305 AAD to prevent truncation attacks.';
  String get sourceFilePath => isZh ? '源文件路径' : 'Source File Path';
  String get sourceFileHint => isZh ? '点击右侧图标选择需要加密的文件' : 'Click icon to select input file';
  String get targetStealthFile => isZh ? '目标隐蔽文件路径 (.dat)' : 'Target Stealth File (.dat)';
  String get targetStealthHint => isZh ? '选择加密容器输出保存位置' : 'Choose output save location (.dat)';
  String get sourceFileNotFound => isZh ? '源文件不存在，请先选择有效的本地文件' : 'Source file not found. Please select a valid file.';
  String get encryptedFileNotFound => isZh ? '隐蔽容器文件不存在，请先选择有效文件' : 'Encrypted container file not found.';
  String get encryptFileStream => isZh ? '流式加密文件' : 'ENCRYPT FILE STREAM';
  String get streaming => isZh ? '流式加密中...' : 'STREAMING...';
  String get streamDecryptTitle => isZh
      ? '大文件流式解密与防截断重排校验'
      : 'LARGE FILE STREAM DECRYPTION & ANTI-TRUNCATION VERIFY';
  String get encryptedContainerFile => isZh
      ? '已加密的隐蔽容器文件 (.dat)'
      : 'Encrypted Container File (.dat)';
  String get encryptedContainerHint => isZh ? '点击右侧图标选择 .dat 容器文件' : 'Click icon to select .dat container';
  String get restoredOutputFile => isZh ? '解密还原后的文件路径' : 'Restored Output File Path';
  String get restoredOutputHint => isZh ? '选择解密还原文件的保存位置' : 'Choose restored output file path';
  String get decryptFileAndVerify => isZh ? '解密文件并验签' : 'DECRYPT FILE & VERIFY';
  String get streamDecrypting => isZh ? '流式解密中...' : 'STREAM DECRYPTING...';

  // Security Specs
  String get securityArchitecture => isZh ? '后量子安全架构参数' : 'SECURITY ARCHITECTURE';
}
