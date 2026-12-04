<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/icons/pqc_kybe_dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="assets/icons/pqc_kybe_light.svg">
  <img alt="PQC-Kybe Logo" src="assets/icons/pqc_kybe_dark.svg" width="96" height="96">
</picture>

# PQC-Kybe

**Physical-Entropy Hybrid Post-Quantum Encryption & Keystore Suite**

[English](README.md) | [简体中文](README.zh-CN.md)

[![Flutter](https://img.shields.io/badge/Flutter-Linux%20%7C%20Android%20%7C%20Win%20%7C%20macOS-02569B?logo=flutter&logoColor=white)](#platform-support)
[![Rust](https://img.shields.io/badge/Core-Pure%20Rust%202021-DEA584?logo=rust&logoColor=black)](#tech-stack)
[![PQC](https://img.shields.io/badge/KEM-ML--KEM--1024%20%2B%20X25519-006A60)](#cryptographic-design)
[![License](https://img.shields.io/badge/License-Apache--2.0-blue.svg)](LICENSE)

<br>

<img src="docs/screenshots/linux_en.png" alt="PQC-Kybe Linux Desktop — Generate Key Screen" width="840">

<sub>Physical-entropy lattice canvas, live SHAKE256 hex digest matrix, holographic hardware keycard, and Argon2id keystore generator on Linux Desktop.</sub>

</div>

---

## Overview

**PQC-Kybe** is a cross-platform security application pairing a **Material Design 3 Flutter UI** with a **pure-Rust cryptographic core** via [`flutter_rust_bridge`](https://github.com/fzyzcjy/flutter_rust_bridge).

It derives hybrid post-quantum identities (`X25519` + NIST FIPS 203 `ML-KEM-1024`) from physical interaction entropy blended with OS CSPRNG randomness, seals private keys inside Argon2id-protected `.kybe` keystores (with optional 32-byte `.key` two-factor keyfiles), and encrypts messages and large files with **stealth blind headers** and **chunk-authenticated `XChaCha20-Poly1305` streams**.

> [!TIP]
> **Two-Factor Physical Isolation**: Bind your `.kybe` keystore to a strict 32-byte `.key` file (e.g., kept on removable USB media) so that a leaked passphrase alone cannot unlock or decrypt your data.

---

## Core Workflows

| Workflow | Purpose | Highlights |
| --- | --- | --- |
| **Generate Key** | Harvest entropy & create `.kybe` identity | Rate-independent 2D lattice canvas (`512-bit` min-entropy threshold + `64 B` `OsRng`), live SHAKE256 visual digest, Scheme A passphrase (`≥12` chars) or Scheme B `Password + 32 B .key` keyfile |
| **Encrypt & Decrypt — Text** | Instant memory text encryption | Hybrid KEM (`X25519 + ML-KEM-1024`) + `XChaCha20-Poly1305`, Base64/Hex payload output, shared modal keystore unlocker from the keycard or top status bar |
| **Encrypt & Decrypt — File** | Large file stealth `.dat` container | `1632 B` blind header (zero magic bytes), `64 KiB` chunked AEAD preventing truncation/reordering, built-in 32-byte header & Shannon entropy inspector |

---

## Architecture & Cryptographic Flow

```mermaid
flowchart LR
    A["Pointer & Motion Input"] -->|"Time & Dist Gated + Raw Feed"| B["Shake256 Sponge (512-bit Target)"]
    C["OS CSPRNG (64 B OsRng)"] --> B
    B -->|"LockedSeed (96 B, mlock + Zeroize)"| D["ML-KEM-1024 + X25519 Keypair"]
    E["Passphrase + Optional 32 B .key"] -->|"Argon2id + SHA3-256 Binding"| F[".kybe Keystore (1768 B)"]
    D -->|"XChaCha20-Poly1305"| F
```

```mermaid
flowchart LR
    P["Plaintext / Source File"] -->|"64 KiB Chunks"| C["XChaCha20-Poly1305 (Nonce + Index AAD)"]
    R["Recipient Hybrid Public Key (1600 B)"] -->|"HKDF-SHA3-256 + Transcript Context"| S["32 B Salt + XOR-Blinded 1600 B Ciphertext"]
    S --> D["Stealth Container (.dat / Base64)"]
    C --> D
```

> [!NOTE]
> **Zero-Leakage FFI Boundary**: Raw seeds, private decapsulation keys, session keys, and raw `.key` keyfile bytes remain exclusively in Rust memory and are explicitly zeroized on drop without crossing into Dart.

---

## Key Capabilities

- **Rate-Normalized Physical Entropy Collector**
  - Captures pointer/touch coordinates, microsecond timestamps, and pressure into a continuous `Shake256` sponge (`EntropyPool`) with full raw-event absorption.
  - Scores curvature via `dt`-normalized angular velocity and relative acceleration under a `20 ms / 4 px` sampling window and `56 bits/s` ceiling so 60Hz, 120Hz+, and high-polling-rate mice pace consistently.
- **Hybrid Post-Quantum Key Encapsulation**
  - Combines **X25519** (`32 B` PK) and **ML-KEM-1024** (`1568 B` EK) into a unified `1600 B` `HybridPublicKey` / `HybridCiphertext`, deriving session keys with `HKDF-SHA3-256` and RFC 9180 HPKE-style transcript binding.
- **Stealth Blind Containers & Inspector**
  - **Zero plaintext magic bytes**: `.dat` headers (`1632 B`) pair a `32 B` random salt with an XOR-masked `HybridCiphertext` (`Shake256(header_salt || "header_mask")`).
  - Built-in **Header Check** inspects the first 32 bytes and live Shannon entropy (`bits/byte`) directly in the UI.
- **Adaptive Material Design 3 UI**
  - Real-time **English / 简体中文** toggle, **System / Light / Dark** modes with **4 Material You accent presets** (persisted across launches on both desktop and Android), and bundled offline fonts (`Inter`, `Noto Sans SC`, `JetBrains Mono NL`).

---

## Cryptographic Design

| Component | Primitive / Format | Notes |
| --- | --- | --- |
| Entropy Sponge | `Shake256` + `OsRng` (`64 B`) | `512-bit` min-entropy target, outputs `96 B` `LockedSeed` |
| Classical KEM | `X25519` (`x25519-dalek`) | `32 B` public key / `32 B` ephemeral key |
| Post-Quantum KEM | `ML-KEM-1024` (`ml-kem`, FIPS 203) | `1568 B` encapsulation key / `1568 B` ciphertext |
| Key Combiner | `HKDF-SHA3-256` | Salt `PQC-Kybe-Hybrid-KEM-v1`, transcript-bound `info` |
| Keystore KDF & AEAD | `Argon2id` + `XChaCha20-Poly1305` | `1768 B` `.kybe` envelope (`AAD = PQC-Kybe-Keystore-v1`) |
| Optional Keyfile | Strict `32 B` `.key` file | Bound via `PQC-Kybe-Keyfile-Bind-v1 \|\| len(pw) \|\| pw \|\| len(kf) \|\| kf` |
| Header Blinding | `Shake256(salt \|\| "header_mask")` | `32 B` salt + `1600 B` XOR-masked `HybridCiphertext` |
| Payload Stream AEAD | `XChaCha20-Poly1305` (`64 KiB` chunks) | `16 B` Poly1305 tag/chunk; AAD `[chunk_index_u64_le \|\| is_final_u8]` |

---

## Tech Stack

- **Frontend**: Flutter / Dart (`sdk: ^3.13.7`), Material Design 3, `file_selector`
- **FFI Bridge**: `flutter_rust_bridge` (`2.14.0-beta.2`)
- **Backend Core**: Pure Rust (`edition = "2021"`, zero C/C++ cryptographic dependencies)
  - Crates: `ml-kem`, `x25519-dalek`, `chacha20poly1305`, `sha3`, `argon2`, `hkdf`, `rand_core`, `zeroize`, `libc`

---

<details>
<summary><strong>Project Structure</strong></summary>

```text
.
├── assets/
│   ├── fonts/               # Offline Inter, Noto Sans SC, JetBrains Mono NL fonts
│   └── icons/               # Dual-theme SVG/PNG/ICO branding assets
├── docs/
│   └── screenshots/         # Metadata-stripped application screenshots
├── lib/
│   ├── main.dart            # App bootstrap, FFI & preferences init, theming
│   ├── screens/             # Home, Entropy & Key Gen, Encrypt & Decrypt screens
│   ├── services/            # App preferences, file pickers & Android SAF bridge
│   ├── state/               # Identity & locale state management
│   ├── theme/               # Material 3 color schemes & persistent theme controller
│   ├── widgets/             # Lattice canvas, holographic keycard, unlock dialog, header check
│   └── src/rust/            # Generated flutter_rust_bridge Dart bindings
├── android/                 # Android runner + native SAF document export channel
├── linux/                   # Linux GTK runner, desktop entry & CMake configuration
├── windows/                 # Windows runner configuration
├── macos/                   # macOS runner configuration
├── rust/
│   ├── Cargo.toml
│   ├── src/
│   │   ├── api/             # FFI-exposed synchronous & async endpoints
│   │   └── crypto/          # entropy.rs, hybrid_kem.rs, container.rs
│   └── tests/               # Rust crypto & end-to-end API test suite
├── rust_builder/            # Cargokit build integration for Flutter
└── test/                    # Flutter state, localization & 360px layout tests
```

</details>

<details>
<summary><strong>Building & Testing (Linux / Rust)</strong></summary>

### Prerequisites

- **Flutter SDK** (Dart `^3.13.7`)
- **Rust toolchain** (`cargo`, `rustc`)
- **Linux desktop build dependencies** (Clang, CMake, Ninja, `pkg-config`, GTK 3 development headers)

### Commands

```bash
# 1. Install Dart/Flutter dependencies
flutter pub get

# 2. Run static analysis and Flutter unit/widget tests
flutter analyze
flutter test

# 3. Run the Rust cryptographic & workflow test suite
cargo test --manifest-path rust/Cargo.toml

# 4. Launch or build the Linux desktop app
flutter run -d linux
flutter build linux --debug
```

</details>

---

## Platform Support

| Platform | Status | Packaging / Notes |
| --- | --- | --- |
| **Linux Desktop** | Active & Tested | `.tar.gz`, `.deb` (supports Wayland & X11 / WSLg fallback) |
| **Android** | Configured + CI Release | `.apk` (`io.github.timblane.pqckybe`), native SAF file export & private config storage |
| **Windows** | Configured + CI Release | `.exe` installer / `.zip` |
| **macOS** | Configured + CI Release | `.dmg` |
| **iOS** | Not scaffolded | Runner directory not yet added |

---

## License

Licensed under the [Apache License, Version 2.0](LICENSE).  
Bundled offline fonts (`Inter`, `JetBrains Mono NL`, `Noto Sans SC`) are licensed under the [SIL Open Font License 1.1](assets/fonts/OFL.txt).
