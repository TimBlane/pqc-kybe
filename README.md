<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/icons/pqc_kybe_dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="assets/icons/pqc_kybe_light.svg">
  <img alt="PQC-Kybe Logo" src="assets/icons/pqc_kybe_dark.svg" width="96" height="96">
</picture>

# PQC-Kybe

**Physical-Entropy Hybrid Post-Quantum Encryption & Keystore Suite**

[English](README.md) | [简体中文](README.zh-CN.md)

[![Flutter](https://img.shields.io/badge/Flutter-Desktop%20(Linux)-02569B?logo=flutter&logoColor=white)](#building--running-linux)
[![Rust](https://img.shields.io/badge/Core-Pure%20Rust%202021-DEA584?logo=rust&logoColor=black)](#tech-stack)
[![PQC](https://img.shields.io/badge/KEM-ML--KEM--1024%20%2B%20X25519-006A60)](#cryptographic-design)
[![License](https://img.shields.io/badge/License-Apache--2.0-blue.svg)](LICENSE)

</div>

---

## Overview

**PQC-Kybe** is a cross-layer desktop security application combining a **Material Design 3 Flutter UI** with a **pure-Rust cryptographic engine** bridged via [`flutter_rust_bridge`](https://github.com/fzyzcjy/flutter_rust_bridge).

It generates hybrid post-quantum identities (`X25519` + NIST FIPS 203 `ML-KEM-1024`) from a physical-entropy sponge mixed with OS CSPRNG randomness, persists private keys in Argon2id-encrypted `.kybe` keystores (with optional 32-byte `.key` 2FA keyfiles), and encrypts messages and files using **stealth blind headers** and **chunk-authenticated `XChaCha20-Poly1305` streams**.

> **Status & Security Notice**  
> This project has not undergone an independent third-party cryptographic audit. Do not rely on unreviewed builds for high-stakes or regulated production workloads without performing your own review.

---

## Key Features

- **Physical Entropy Forge**
  - Interactive lattice canvas captures pointer/touch coordinates, high-resolution timestamps, pressure, and motion inputs into a Rust-side `Shake256` sponge (`EntropyPool`).
  - Differential min-entropy estimator evaluates 1st- and 2nd-order motion deltas, penalizing linear or constant-velocity trajectories, until reaching a 512-bit conservative threshold.
  - Finalizes by mixing 64 bytes from `OsRng` (`getrandom(2)` on Linux) into a 96-byte `LockedSeed` backed by best-effort `libc::mlock` and `Zeroize` on drop.
- **Hybrid Post-Quantum Key Encapsulation**
  - Combines classical **X25519** (32-byte public key) with post-quantum **ML-KEM-1024** (1568-byte encapsulation key) into a 1600-byte `HybridPublicKey` and 1600-byte `HybridCiphertext`.
  - Derives session keys via **HKDF-SHA3-256** over `ss_classical || ss_pqc` with RFC 9180 HPKE-style transcript context binding (`SHA3-256("PQC-Kybe-Hybrid-Transcript-v1" || recipient_pk || ciphertext)`).
- **Hardened `.kybe` Keystore & 2FA `.key` Keyfiles**
  - 1768-byte keystore envelopes encrypt the 96-byte seed and 1600-byte public key using **Argon2id** + **XChaCha20-Poly1305** (`AAD = PQC-Kybe-Keystore-v1`).
  - Supports passphrase-only protection or **dual-factor protection** binding a passphrase with a strict 32-byte `.key` file via domain-separated, length-prefixed SHA3-256 (`PQC-Kybe-Keyfile-Bind-v1`), plus backup copy export.
- **Stealth Blind Containers & Stream AEAD**
  - **Zero plaintext magic bytes**: encrypted `.dat` headers (`1632` bytes) consist of a 32-byte random salt followed by the 1600-byte `HybridCiphertext` XOR-masked with `Shake256(header_salt || "header_mask")`.
  - **64 KiB chunked streaming**: every chunk uses `XChaCha20-Poly1305` with a deterministic per-chunk 24-byte nonce (`header_salt[0..16] || chunk_index_le`) and 9-byte AAD (`chunk_index_le || is_final`) to block chunk reordering, splicing, and truncation attacks.
- **Zero-Leakage FFI Boundary & Material 3 UI**
  - Raw seeds, private decapsulation keys, symmetric session keys, and raw `.key` keyfile bytes stay inside Rust memory and are explicitly zeroized.
  - Real-time **English / 简体中文** language switching, Light / Dark / System themes with 4 Material You color presets, locally bundled offline fonts (`Inter`, `Noto Sans SC`, `JetBrains Mono NL`), and a built-in Stealth Header Inspector.

---

## Cryptographic Design

| Component | Primitive / Format | Notes |
| --- | --- | --- |
| Entropy Sponge | `Shake256` + `OsRng` (64 B) | 512-bit min-entropy target, outputs 96 B `LockedSeed` |
| Classical KEM | `X25519` (`x25519-dalek`) | 32 B public key / 32 B ephemeral key |
| Post-Quantum KEM | `ML-KEM-1024` (`ml-kem`, FIPS 203) | 1568 B encapsulation key / 1568 B ciphertext |
| Key Combiner | `HKDF-SHA3-256` | Salt `PQC-Kybe-Hybrid-KEM-v1`, transcript-bound `info` |
| Keystore KDF & AEAD | `Argon2id` + `XChaCha20-Poly1305` | 1768 B `.kybe` envelope (`AAD = PQC-Kybe-Keystore-v1`) |
| Optional Keyfile | Strict 32 B `.key` file | Bound via `PQC-Kybe-Keyfile-Bind-v1 \|\| len(pw) \|\| pw \|\| len(kf) \|\| kf` |
| Header Blinding | `Shake256(salt \|\| "header_mask")` | 32 B salt + 1600 B XOR-masked `HybridCiphertext` |
| Payload Stream AEAD | `XChaCha20-Poly1305` (64 KiB chunks) | 16 B Poly1305 tag/chunk; AAD `[chunk_index_u64_le \|\| is_final_u8]` |

---

## Tech Stack

- **Frontend**: Flutter / Dart (`sdk: ^3.13.7`), Material Design 3, `file_selector`
- **FFI Bridge**: `flutter_rust_bridge` (`2.14.0-beta.2`)
- **Backend Core**: Pure Rust (`edition = "2021"`, zero C/C++ cryptographic dependencies)
  - Crates: `ml-kem`, `x25519-dalek`, `chacha20poly1305`, `sha3`, `argon2`, `hkdf`, `rand_core`, `zeroize`, `libc`

---

## Project Structure

```text
.
├── assets/
│   ├── fonts/               # Offline Inter, Noto Sans SC, JetBrains Mono NL fonts
│   └── icons/               # Dual-theme SVG/PNG/ICO branding assets
├── lib/
│   ├── main.dart            # App bootstrap, FFI init, localization & theming
│   ├── screens/             # Home, Entropy Forge, Stealth Vault screens
│   ├── services/            # App preferences & native file pickers
│   ├── state/               # Identity & locale state management
│   ├── theme/               # Material 3 color schemes & theme controller
│   ├── widgets/             # Lattice canvas, holographic keycard, header inspector, logo
│   └── src/rust/            # Generated flutter_rust_bridge Dart bindings
├── linux/                   # Linux GTK runner, desktop entry & CMake configuration
├── rust/
│   ├── Cargo.toml
│   ├── src/
│   │   ├── api/             # FFI-exposed synchronous & async endpoints
│   │   └── crypto/          # entropy.rs, hybrid_kem.rs, container.rs
│   └── tests/               # Rust crypto & end-to-end API test suite
├── rust_builder/            # Cargokit build integration for Flutter
└── test/                    # Flutter state, localization & widget tests
```

---

## Building & Running (Linux)

Currently, the repository configures and targets **Linux Desktop** (`linux/`).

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

# 4. Launch the Linux desktop app (debug)
flutter run -d linux

# Or build a Linux bundle
flutter build linux --debug
```

---

## Platform Support

- **Linux Desktop**: Supported and actively tested (including WSL2 + WSLg); packaged as `.tar.gz` and `.deb`.
- **Windows / macOS / Android**: Runner projects and GitHub Actions release packaging are configured (`.exe` installer / `.zip`, `.dmg`, `.apk`) with unified application ID `io.github.timblane.pqckybe`.
- **iOS**: Runner directory is not yet scaffolded.

---

## License

Licensed under the [Apache License, Version 2.0](LICENSE).
