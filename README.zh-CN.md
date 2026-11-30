<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/icons/pqc_kybe_dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="assets/icons/pqc_kybe_light.svg">
  <img alt="PQC-Kybe Logo" src="assets/icons/pqc_kybe_dark.svg" width="96" height="96">
</picture>

# PQC-Kybe

**物理熵驱动的混合后量子加密与密钥库套件**

[English](README.md) | [简体中文](README.zh-CN.md)

[![Flutter](https://img.shields.io/badge/Flutter-Desktop%20(Linux)-02569B?logo=flutter&logoColor=white)](#构建与运行linux)
[![Rust](https://img.shields.io/badge/Core-Pure%20Rust%202021-DEA584?logo=rust&logoColor=black)](#技术栈)
[![PQC](https://img.shields.io/badge/KEM-ML--KEM--1024%20%2B%20X25519-006A60)](#密码学设计)
[![License](https://img.shields.io/badge/License-Apache--2.0-blue.svg)](LICENSE)

</div>

---

## 项目简介

**PQC-Kybe** 是一款跨层设计的桌面端安全应用，将 **Material Design 3 Flutter 界面** 与通过 [`flutter_rust_bridge`](https://github.com/fzyzcjy/flutter_rust_bridge) 桥接的 **纯 Rust 密码学核心** 结合在一起。

应用通过物理交互熵池与系统 CSPRNG 混合生成混合后量子身份密钥（`X25519` + NIST FIPS 203 `ML-KEM-1024`），使用 Argon2id 加密持久化 `.kybe` 密钥库（可选配严格的 32 字节 `.key` 双因子密钥文件），并通过**隐匿盲文件头**与**分块认证的 `XChaCha20-Poly1305` 流**加密消息与文件。

> **状态与安全提示**  
> 本项目尚未经过独立第三方密码学安全审计。在未完成充分审查前，请勿直接用于高风险或强合规要求的生产环境。

---

## 核心特性

- **物理熵锻造池（Physical Entropy Forge）**
  - 交互式晶格画布持续采集指针/触控坐标、微秒级时间戳、压感与运动传感输入，并吸收至 Rust 侧的 `Shake256` 海绵池（`EntropyPool`）。
  - 差分最小熵估算器基于一阶与二阶运动差分评估熵增量，并对机械直线或匀速轨迹施加惩罚，直至达到 512 bit 保守阈值。
  - 定型阶段强制混入来自 `OsRng`（Linux 下对应 `getrandom(2)`）的 64 字节真随机熵，挤压出 96 字节 `LockedSeed`，并通过 `libc::mlock`（尽力锁定）与析构 `Zeroize` 进行内存保护。
- **混合后量子密钥封装（Hybrid KEM）**
  - 将经典 **X25519**（32 字节公钥）与后量子 **ML-KEM-1024**（1568 字节封装公钥）组合为 1600 字节的 `HybridPublicKey` 与 1600 字节的 `HybridCiphertext`。
  - 通过 **HKDF-SHA3-256** 混合 `ss_classical || ss_pqc`，并采用 RFC 9180 HPKE 风格的上下文转录绑定（`SHA3-256("PQC-Kybe-Hybrid-Transcript-v1" || recipient_pk || ciphertext)`）派生会话密钥。
- **高强度 `.kybe` 密钥库与 `.key` 双因子绑定**
  - 1768 字节的密钥库信封使用 **Argon2id** + **XChaCha20-Poly1305**（`AAD = PQC-Kybe-Keystore-v1`）加密 96 字节种子与 1600 字节公钥。
  - 支持“纯口令保护”与“口令 + 32 字节 `.key` 密钥文件”双因子保护，二者通过域分离且带长度前缀的 SHA3-256（`PQC-Kybe-Keyfile-Bind-v1`）绑定；同时支持密钥库备份导出。
- **隐匿盲文件头与分块流式 AEAD**
  - **无明文魔数（Zero Magic Bytes）**：加密 `.dat` 文件头固定 1632 字节，由 32 字节随机盐和经 `Shake256(header_salt || "header_mask")` 异或掩码后的 1600 字节 `HybridCiphertext` 组成。
  - **64 KiB 分块流式认证加密**：每个分块均使用 `XChaCha20-Poly1305`、唯一的 24 字节分块 Nonce（`header_salt[0..16] || chunk_index_le`）及 9 字节 AAD（`chunk_index_le || is_final`），严格防御重排、拼接与截断攻击。
- **零泄漏 FFI 边界与 Material 3 界面**
  - 原始种子、私钥、对称会话密钥及 `.key` 文件字节始终驻留在 Rust 内存并在用后清零，不跨 FFI 暴露给 Dart 堆。
  - 支持 **English / 简体中文** 实时切换、浅色 / 深色 / 跟随系统主题与 4 套 Material You 种子配色、本地内置离线字体（`Inter`、`Noto Sans SC`、`JetBrains Mono NL`）以及隐匿文件头检测器。

---

## 密码学设计

| 模块 | 算法 / 格式 | 说明 |
| --- | --- | --- |
| 熵海绵池 | `Shake256` + `OsRng` (64 B) | 512 bit 最小熵阈值，输出 96 B `LockedSeed` |
| 经典 KEM | `X25519` (`x25519-dalek`) | 32 B 公钥 / 32 B 临时公钥 |
| 后量子 KEM | `ML-KEM-1024` (`ml-kem`, FIPS 203) | 1568 B 封装公钥 / 1568 B 密文 |
| 密钥组合器 | `HKDF-SHA3-256` | 盐值 `PQC-Kybe-Hybrid-KEM-v1`，带上下文绑定 `info` |
| 密钥库 KDF 与 AEAD | `Argon2id` + `XChaCha20-Poly1305` | 1768 B `.kybe` 信封（`AAD = PQC-Kybe-Keystore-v1`） |
| 可选密钥文件 | 严格 32 B `.key` 文件 | 通过 `PQC-Kybe-Keyfile-Bind-v1 \|\| len(pw) \|\| pw \|\| len(kf) \|\| kf` 绑定 |
| 文件头盲化 | `Shake256(salt \|\| "header_mask")` | 32 B 随机盐 + 1600 B 异或掩码后的 `HybridCiphertext` |
| 载荷流式 AEAD | `XChaCha20-Poly1305`（64 KiB 分块） | 每块附带 16 B Poly1305 标签；AAD 为 `[chunk_index_u64_le \|\| is_final_u8]` |

---

## 技术栈

- **前端框架**：Flutter / Dart（`sdk: ^3.13.7`）、Material Design 3、`file_selector`
- **FFI 桥接**：`flutter_rust_bridge`（`2.14.0-beta.2`）
- **后端核心**：纯 Rust（`edition = "2021"`，无 C/C++ 密码库依赖）
  - 核心 Crate：`ml-kem`、`x25519-dalek`、`chacha20poly1305`、`sha3`、`argon2`、`hkdf`、`rand_core`、`zeroize`、`libc`

---

## 目录结构

```text
.
├── assets/
│   ├── fonts/               # 离线字体：Inter、Noto Sans SC、JetBrains Mono NL
│   └── icons/               # 深/浅双主题 SVG / PNG / ICO 图标资源
├── lib/
│   ├── main.dart            # 应用入口、FFI 初始化、多语言与主题配置
│   ├── screens/             # 主界面、熵锻造室、隐匿保险库页面
│   ├── services/            # 偏好持久化与原生文件选择器
│   ├── state/               # 身份密钥库与语言状态管理
│   ├── theme/               # Material 3 配色方案与主题控制器
│   ├── widgets/             # 晶格画布、全息密钥卡、文件头检测器与品牌徽标
│   └── src/rust/            # flutter_rust_bridge 自动生成的 Dart 绑定
├── linux/                   # Linux GTK Runner、桌面入口与 CMake 构建配置
├── rust/
│   ├── Cargo.toml
│   ├── src/
│   │   ├── api/             # 暴露给 FFI 的同步与异步接口
│   │   └── crypto/          # entropy.rs、hybrid_kem.rs、container.rs
│   └── tests/               # Rust 密码学与端到端 API 测试套件
├── rust_builder/            # Flutter Cargokit 构建集成
└── test/                    # Flutter 状态、本地化与组件测试
```

---

## 构建与运行（Linux）

当前仓库已配置并以 **Linux 桌面端**（`linux/`）作为主要目标平台。

### 环境依赖

- **Flutter SDK**（Dart `^3.13.7`）
- **Rust 工具链**（`cargo`、`rustc`）
- **Linux 桌面构建工具**（Clang、CMake、Ninja、`pkg-config`、GTK 3 开发头文件）

### 常用命令

```bash
# 1. 安装 Dart/Flutter 依赖
flutter pub get

# 2. 运行静态分析与 Flutter 单元/组件测试
flutter analyze
flutter test

# 3. 运行 Rust 密码学与完整工作流测试
cargo test --manifest-path rust/Cargo.toml

# 4. 启动 Linux 桌面端调试
flutter run -d linux

# 或构建 Linux 调试安装包
flutter build linux --debug
```

---

## 平台支持现状

- **Linux 桌面端**：已支持并持续验证（含 WSL2 + WSLg 环境），支持打包 `.tar.gz` 与 `.deb`。
- **Windows / macOS / Android**：已配置对应平台 Runner 工程与 GitHub Actions 自动打包流程（`.exe` 安装向导 / `.zip`、`.dmg`、`.apk`），全平台统一应用标识为 `io.github.timblane.pqckybe`。
- **iOS**：暂未生成对应平台的 Runner 目录。

---

## 开源协议

本项目采用 [Apache License 2.0](LICENSE) 协议开源。
