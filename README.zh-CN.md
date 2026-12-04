<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/icons/pqc_kybe_dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="assets/icons/pqc_kybe_light.svg">
  <img alt="PQC-Kybe Logo" src="assets/icons/pqc_kybe_dark.svg" width="96" height="96">
</picture>

# PQC-Kybe

**基于物理熵源的混合后量子加密与密钥库套件**

[English](README.md) | [简体中文](README.zh-CN.md)

[![Flutter](https://img.shields.io/badge/Flutter-Linux%20%7C%20Android%20%7C%20Win%20%7C%20macOS-02569B?logo=flutter&logoColor=white)](#平台支持现状)
[![Rust](https://img.shields.io/badge/Core-Pure%20Rust%202021-DEA584?logo=rust&logoColor=black)](#技术栈)
[![PQC](https://img.shields.io/badge/KEM-ML--KEM--1024%20%2B%20X25519-006A60)](#密码学设计)
[![License](https://img.shields.io/badge/License-Apache--2.0-blue.svg)](LICENSE)

<br>

<img src="docs/screenshots/linux_zh.png" alt="PQC-Kybe Linux 桌面端 — 密钥生成界面" width="840">

<sub>Linux 桌面端界面：物理格基熵采集画布、Shake256 实时十六进制摘要矩阵、后量子全息密钥卡与 Argon2id 密钥库生成器。</sub>

</div>

---

## 项目简介

**PQC-Kybe** 是一款跨平台安全应用，将 **Material Design 3 Flutter 界面** 与通过 [`flutter_rust_bridge`](https://github.com/fzyzcjy/flutter_rust_bridge) 桥接的 **纯 Rust 密码学核心** 结合在一起。

应用通过物理交互熵池与系统 CSPRNG 混合生成后量子混合密钥身份（`X25519` + NIST FIPS 203 `ML-KEM-1024`），使用 Argon2id 加密保存 `.kybe` 密钥库（可选绑定严格 32 字节 `.key` 双因子密钥文件），并通过**无明文盲文件头**与**分块认证的 `XChaCha20-Poly1305` 流**加密文字与大文件。

> [!TIP]
> **双因子物理隔离保护**：可将 `.kybe` 密钥库与本应用生成的 32 字节 `.key` 文件绑定（例如将 `.key` 单独存放在 U 盘中）。缺少 `.key` 文件时，即使口令泄露也无法解锁密钥库或解密数据。

---

## 核心功能模块

| 页面 / 模式 | 用途 | 核心特性 |
| --- | --- | --- |
| **密钥生成** | 采集物理熵并生成 `.kybe` 密钥库 | 与高刷率/高回报率解耦的晶格交互画布（`512 bit` 阈值 + `64 B` `OsRng`）、实时 Shake256 摘要矩阵；支持方案 A 纯口令（`≥12` 位）或方案 B 双因子（口令 + `32 B` `.key`） |
| **加密与解密 — 文字** | 即时文本消息加解密 | 混合 KEM（`X25519 + ML-KEM-1024`）+ `XChaCha20-Poly1305`，支持 Base64 / Hex 载荷；可在密钥卡或顶部状态栏随时弹窗解锁密钥库 |
| **加密与解密 — 文件** | 大文件隐蔽 `.dat` 容器加解密 | `1632 B` 无明文特征盲文件头、`64 KiB` 分块流式认证防截断与重排篡改；内置前 32 字节文件头与香农熵检测器 |

---

## 架构与密码流图

```mermaid
flowchart LR
    A["指针与触控轨迹输入"] -->|"时间/位移门控 + 原始全量吸收"| B["Shake256 海绵池 (512-bit 阈值)"]
    C["系统 CSPRNG (64 B OsRng)"] --> B
    B -->|"LockedSeed (96 B, mlock + Zeroize)"| D["ML-KEM-1024 + X25519 混合密钥对"]
    E["主口令 + 可选 32 B .key"] -->|"Argon2id + SHA3-256 绑定"| F[".kybe 密钥库 (1768 B)"]
    D -->|"XChaCha20-Poly1305"| F
```

```mermaid
flowchart LR
    P["明文文字 / 本地源文件"] -->|"64 KiB 分块流"| C["XChaCha20-Poly1305 (Nonce + 分块序号 AAD)"]
    R["接收方混合公钥 (1600 B)"] -->|"HKDF-SHA3-256 + 上下文转录绑定"| S["32 B 随机盐 + 异或盲化 1600 B 密文头"]
    S --> D["隐蔽容器 (.dat / Base64)"]
    C --> D
```

> [!NOTE]
> **零泄漏 FFI 边界**：原始种子、私钥、对称会话密钥以及 `.key` 文件字节始终驻留在 Rust 内存并在析构时主动清零（`Zeroize`），不会跨 FFI 暴露给 Dart 堆。

---

## 核心特性

- **刷新率无关的物理熵采集引擎**
  - 交互画布持续吸收指针/触控坐标、微秒时间戳与压感至 `Shake256` 海绵池（`EntropyPool`），所有原始事件 100% 参与混合。
  - 计分阶段采用 `20 ms / 4 px` 采样门控、按时间步长 `dt` 归一化的角速度/相对加速度指标与 `56 bits/s` 速率上限，无论 60Hz、120Hz+ 高刷屏还是 1000Hz 鼠标均保持稳定自然的采集节奏，并对机械直线与亚像素微抖严格惩罚。
- **混合后量子密钥封装（Hybrid KEM）**
  - 将经典 **X25519**（`32 B` 公钥）与后量子 **ML-KEM-1024**（`1568 B` 封装公钥）组合为 `1600 B` 的 `HybridPublicKey` 与 `HybridCiphertext`，结合 RFC 9180 HPKE 风格的上下文转录绑定与 `HKDF-SHA3-256` 派生会话密钥。
- **隐匿盲文件头与即时检测器**
  - **无明文 Magic Bytes**：`.dat` 头部（`1632 B`）由 `32 B` 随机盐与经 `Shake256(header_salt || "header_mask")` 掩码的 `HybridCiphertext` 组成；内置文件头检测器可实时查看前 32 字节与香农熵。
- **Material Design 3 自适应界面**
  - 支持 **简体中文 / English** 实时切换、**跟随系统 / 浅色 / 深色** 颜色模式及 **4 套 Material You 主题配色**（桌面端与安卓端均支持偏好持久化），并内置离线字体（`Inter`、`Noto Sans SC`、`JetBrains Mono NL`）。

---

## 密码学设计

| 模块 | 算法 / 格式 | 说明 |
| --- | --- | --- |
| 熵海绵池 | `Shake256` + `OsRng`（`64 B`） | `512 bit` 最小熵阈值，输出 `96 B` `LockedSeed` |
| 经典 KEM | `X25519`（`x25519-dalek`） | `32 B` 公钥 / `32 B` 临时公钥 |
| 后量子 KEM | `ML-KEM-1024`（`ml-kem`, FIPS 203） | `1568 B` 封装公钥 / `1568 B` 密文 |
| 密钥组合器 | `HKDF-SHA3-256` | 盐值 `PQC-Kybe-Hybrid-KEM-v1`，带上下文绑定 `info` |
| 密钥库 KDF 与 AEAD | `Argon2id` + `XChaCha20-Poly1305` | `1768 B` `.kybe` 信封（`AAD = PQC-Kybe-Keystore-v1`） |
| 可选密钥文件 | 严格 `32 B` `.key` 文件 | 通过 `PQC-Kybe-Keyfile-Bind-v1 \|\| len(pw) \|\| pw \|\| len(kf) \|\| kf` 绑定 |
| 文件头盲化 | `Shake256(salt \|\| "header_mask")` | `32 B` 随机盐 + `1600 B` 异或掩码后的 `HybridCiphertext` |
| 载荷流式 AEAD | `XChaCha20-Poly1305`（`64 KiB` 分块） | 每块附带 `16 B` Poly1305 标签；AAD 为 `[chunk_index_u64_le \|\| is_final_u8]` |

---

## 技术栈

- **前端框架**：Flutter / Dart（`sdk: ^3.13.7`）、Material Design 3、`file_selector`
- **FFI 桥接**：`flutter_rust_bridge`（`2.14.0-beta.2`）
- **后端核心**：纯 Rust（`edition = "2021"`，零 C/C++ 密码库依赖）
  - 核心 Crate：`ml-kem`、`x25519-dalek`、`chacha20poly1305`、`sha3`、`argon2`、`hkdf`、`rand_core`、`zeroize`、`libc`

---

<details>
<summary><strong>项目目录结构</strong></summary>

```text
.
├── assets/
│   ├── fonts/               # 离线字体：Inter、Noto Sans SC、JetBrains Mono NL
│   └── icons/               # 深/浅双主题 SVG / PNG / ICO 图标资源
├── docs/
│   └── screenshots/         # 已清除元数据的界面预览截图
├── lib/
│   ├── main.dart            # 应用入口、FFI 与偏好初始化、多语言与主题配置
│   ├── screens/             # 主界面、密钥生成页、加密与解密页
│   ├── services/            # 偏好持久化、原生文件选择器与 Android SAF 桥接
│   ├── state/               # 身份密钥库与语言状态管理
│   ├── theme/               # Material 3 配色方案与持久化主题控制器
│   ├── widgets/             # 晶格画布、全息密钥卡、解锁弹窗、文件头检测器与品牌徽标
│   └── src/rust/            # flutter_rust_bridge 自动生成的 Dart 绑定
├── android/                 # Android Runner 与原生 SAF 文件导出通道
├── linux/                   # Linux GTK Runner、桌面入口与 CMake 构建配置
├── windows/                 # Windows Runner 配置
├── macos/                   # macOS Runner 配置
├── rust/
│   ├── Cargo.toml
│   ├── src/
│   │   ├── api/             # 暴露给 FFI 的同步与异步接口
│   │   └── crypto/          # entropy.rs、hybrid_kem.rs、container.rs
│   └── tests/               # Rust 密码学与端到端 API 测试套件
├── rust_builder/            # Flutter Cargokit 构建集成
└── test/                    # Flutter 状态、本地化与 360px 窄屏布局测试
```

</details>

<details>
<summary><strong>本地构建与测试（Linux / Rust）</strong></summary>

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

# 4. 启动或构建 Linux 桌面端
flutter run -d linux
flutter build linux --debug
```

</details>

---

## 平台支持现状

| 平台 | 状态 | 产物与说明 |
| --- | --- | --- |
| **Linux 桌面端** | 已支持并持续验证 | `.tar.gz`、`.deb`（支持 Wayland 与 X11 / WSLg 回退） |
| **Android** | 已配置 + CI 自动打包 | `.apk`（`io.github.timblane.pqckybe`），支持原生 SAF 导出与私有存储 |
| **Windows** | 已配置 + CI 自动打包 | `.exe` 安装向导 / `.zip` |
| **macOS** | 已配置 + CI 自动打包 | `.dmg` |
| **iOS** | 暂未构建 | 尚未生成对应平台的 Runner 目录 |

---

## 开源协议

本项目代码采用 [Apache License 2.0](LICENSE) 协议开源。  
内置离线字体（`Inter`、`JetBrains Mono NL`、`Noto Sans SC`）遵循 [SIL Open Font License 1.1](assets/fonts/OFL.txt) 协议授权。
