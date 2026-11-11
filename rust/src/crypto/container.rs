use std::io::{Read, Write};
use std::path::Path;

use argon2::Argon2;
use chacha20poly1305::aead::{Aead, KeyInit, Payload};
use chacha20poly1305::{XChaCha20Poly1305, XNonce};
use rand_core::{OsRng, RngCore};
use sha3::digest::{ExtendableOutput, Update, XofReader};
use sha3::{Sha3_256, Shake256};
use zeroize::Zeroize;

use super::entropy::LockedSeed;
use super::hybrid_kem::{
    generate_keypair, hybrid_decapsulate, hybrid_encapsulate, HybridCiphertext, HybridKeyPair,
    HybridPrivateKey, HybridPublicKey, HYBRID_CIPHERTEXT_SIZE, HYBRID_PUBKEY_SIZE,
};

/// 64 KB plaintext chunk size for stream AEAD
pub const CHUNK_SIZE: usize = 64 * 1024;
/// Poly1305 authentication tag length
pub const TAG_SIZE: usize = 16;
/// Total wire length of an intermediate 64KB chunk (65536 + 16 = 65552 bytes)
pub const INTERMEDIATE_CHUNK_WIRE_SIZE: usize = CHUNK_SIZE + TAG_SIZE;

/// 32-byte header salt
pub const HEADER_SALT_SIZE: usize = 32;
/// Total size of the blind container header: 32 bytes salt + 1600 bytes masked ciphertext
pub const CONTAINER_HEADER_SIZE: usize = HEADER_SALT_SIZE + HYBRID_CIPHERTEXT_SIZE; // 1632 bytes

/// Keystore envelope & Keyfile constants
pub const KEYFILE_SIZE: usize = 32;
pub const KEYSTORE_SALT_SIZE: usize = 32;
pub const KEYSTORE_NONCE_SIZE: usize = 24;
pub const KEYSTORE_PAYLOAD_SIZE: usize = 96 + HYBRID_PUBKEY_SIZE; // 96 + 1600 = 1696 bytes
pub const KEYSTORE_ENVELOPE_SIZE: usize =
    KEYSTORE_SALT_SIZE + KEYSTORE_NONCE_SIZE + KEYSTORE_PAYLOAD_SIZE + TAG_SIZE; // 1768 bytes

const KEYSTORE_AAD: &[u8] = b"PQC-Kybe-Keystore-v1";
const KEYFILE_BIND_DOMAIN: &[u8] = b"PQC-Kybe-Keyfile-Bind-v1";
const HEADER_MASK_DOMAIN: &[u8] = b"header_mask";

#[derive(Debug, Clone, PartialEq)]
pub enum ContainerError {
    InvalidPassword,
    InvalidKeyfile(String),
    AuthenticationFailed,
    InvalidHeader,
    InvalidChunkSize,
    UnexpectedEof,
    IoError(String),
    CryptoError(String),
}

impl std::fmt::Display for ContainerError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Self::InvalidPassword => write!(f, "Invalid master password or corrupted keystore"),
            Self::InvalidKeyfile(msg) => write!(f, "Invalid keyfile: {msg}"),
            Self::AuthenticationFailed => write!(f, "AEAD authentication verification failed (tampered ciphertext)"),
            Self::InvalidHeader => write!(f, "Corrupted or invalid container header"),
            Self::InvalidChunkSize => write!(f, "Invalid chunk size in stream"),
            Self::UnexpectedEof => write!(f, "Unexpected end of file while reading chunk"),
            Self::IoError(e) => write!(f, "I/O error: {e}"),
            Self::CryptoError(e) => write!(f, "Cryptographic operation failed: {e}"),
        }
    }
}

impl std::error::Error for ContainerError {}

impl From<std::io::Error> for ContainerError {
    fn from(e: std::io::Error) -> Self {
        Self::IoError(e.to_string())
    }
}

// =========================================================================
// 0. Dedicated Keyfile Generation, Validation & Domain-Separated Binding
// =========================================================================

fn validate_keyfile_extension(path: &Path) -> Result<(), ContainerError> {
    let is_key = path
        .extension()
        .and_then(|ext| ext.to_str())
        .map(|ext| ext.eq_ignore_ascii_case("key"))
        .unwrap_or(false);
    if !is_key {
        return Err(ContainerError::InvalidKeyfile(
            "only 32-byte .key files are supported".to_string(),
        ));
    }
    Ok(())
}

/// Generates a 32-byte cryptographically random `.key` Keyfile via `OsRng`,
/// writes it to `output_path`, and zeroizes stack key material immediately.
pub fn generate_keyfile_file(output_path: &Path) -> Result<(), ContainerError> {
    validate_keyfile_extension(output_path)?;
    if let Some(parent) = output_path.parent() {
        if !parent.as_os_str().is_empty() {
            std::fs::create_dir_all(parent)?;
        }
    }

    let mut key_bytes = [0u8; KEYFILE_SIZE];
    OsRng.fill_bytes(&mut key_bytes);

    let write_res = (|| -> std::io::Result<()> {
        let mut file = std::fs::File::create(output_path)?;
        file.write_all(&key_bytes)?;
        file.sync_all()?;
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            let _ = std::fs::set_permissions(output_path, std::fs::Permissions::from_mode(0o600));
        }
        Ok(())
    })();

    key_bytes.zeroize();
    write_res?;
    Ok(())
}

/// Strictly validates `.key` extension and exact 32-byte file size before reading,
/// preventing low-entropy misuse or large arbitrary file reads.
pub fn read_strict_keyfile(path: &Path) -> Result<[u8; KEYFILE_SIZE], ContainerError> {
    validate_keyfile_extension(path)?;

    let mut file = std::fs::File::open(path).map_err(|e| {
        ContainerError::InvalidKeyfile(format!("cannot open '{}': {e}", path.display()))
    })?;

    let meta = file.metadata()?;
    if !meta.is_file() || meta.len() != KEYFILE_SIZE as u64 {
        return Err(ContainerError::InvalidKeyfile(format!(
            "expected {KEYFILE_SIZE}-byte .key file, got {} bytes",
            meta.len()
        )));
    }

    let mut buf = [0u8; KEYFILE_SIZE];
    if let Err(e) = file.read_exact(&mut buf) {
        buf.zeroize();
        return Err(ContainerError::InvalidKeyfile(format!(
            "failed to read {KEYFILE_SIZE} bytes: {e}"
        )));
    }

    let mut trailing = [0u8; 1];
    match file.read(&mut trailing) {
        Ok(0) => Ok(buf),
        Ok(_) => {
            buf.zeroize();
            trailing.zeroize();
            Err(ContainerError::InvalidKeyfile(format!(
                "file exceeds {KEYFILE_SIZE} bytes"
            )))
        }
        Err(e) => {
            buf.zeroize();
            Err(ContainerError::IoError(e.to_string()))
        }
    }
}

/// Combines `password` with an optional 32-byte `.key` Keyfile using domain-separated,
/// length-prefixed SHA3-256 (`KEYFILE_BIND_DOMAIN || len(pw) || pw || len(kf) || kf`).
/// Always zeroizes raw `password` and Keyfile stack buffers in Rust memory.
pub fn prepare_keystore_secret(
    password: &mut Vec<u8>,
    keyfile_path: Option<&str>,
) -> Result<Vec<u8>, ContainerError> {
    let Some(raw_path) = keyfile_path else {
        return Ok(std::mem::take(password));
    };

    let trimmed = raw_path.trim();
    if trimmed.is_empty() {
        password.zeroize();
        return Err(ContainerError::InvalidKeyfile(
            "keyfile path cannot be empty".to_string(),
        ));
    }

    let mut keyfile = match read_strict_keyfile(Path::new(trimmed)) {
        Ok(bytes) => bytes,
        Err(e) => {
            password.zeroize();
            return Err(e);
        }
    };

    let mut hasher = <Sha3_256 as sha3::Digest>::new();
    sha3::Digest::update(&mut hasher, KEYFILE_BIND_DOMAIN);
    sha3::Digest::update(&mut hasher, (password.len() as u64).to_le_bytes());
    sha3::Digest::update(&mut hasher, password.as_slice());
    sha3::Digest::update(&mut hasher, (keyfile.len() as u64).to_le_bytes());
    sha3::Digest::update(&mut hasher, &keyfile);

    keyfile.zeroize();
    password.zeroize();

    let mut digest = sha3::Digest::finalize(hasher);
    let combined = digest.to_vec();
    digest.as_mut_slice().zeroize();
    Ok(combined)
}

// =========================================================================
// 1. Keystore Envelope: Private Key Persistence with Argon2id + XChaCha20Poly1305
// =========================================================================

/// Encrypts a `LockedSeed` and its corresponding `HybridPublicKey` into a secure keystore envelope
/// using `Argon2id` key derivation and `XChaCha20-Poly1305` authenticated encryption.
///
/// Immediately zeroizes the password and derived key-encryption-key (KEK).
pub fn export_keystore(
    seed: &LockedSeed,
    keypair: &HybridKeyPair,
    password: &mut [u8],
) -> Result<Vec<u8>, ContainerError> {
    // 1. Generate random salt and nonce
    let mut salt = [0u8; KEYSTORE_SALT_SIZE];
    let mut nonce_bytes = [0u8; KEYSTORE_NONCE_SIZE];
    OsRng.fill_bytes(&mut salt);
    OsRng.fill_bytes(&mut nonce_bytes);

    // 2. Derive 32-byte KEK via Argon2id
    let mut kek = [0u8; 32];
    let argon2 = Argon2::default();
    let res = argon2.hash_password_into(password, &salt, &mut kek);

    // Zeroize password immediately after derivation (even on error)
    password.zeroize();
    res.map_err(|e| ContainerError::CryptoError(format!("Argon2id KDF failed: {e}")))?;

    // 3. Serialize payload: [96 bytes seed || 1600 bytes public key]
    let mut payload = Vec::with_capacity(KEYSTORE_PAYLOAD_SIZE);
    payload.extend_from_slice(seed.as_bytes());
    payload.extend_from_slice(&keypair.public.to_bytes());

    // 4. Encrypt with XChaCha20-Poly1305
    let cipher = XChaCha20Poly1305::new_from_slice(&kek)
        .map_err(|e| ContainerError::CryptoError(format!("{e}")))?;
    kek.zeroize();

    let xnonce = XNonce::from_slice(&nonce_bytes);
    let ciphertext = cipher
        .encrypt(
            xnonce,
            Payload {
                msg: &payload,
                aad: KEYSTORE_AAD,
            },
        )
        .map_err(|_| ContainerError::AuthenticationFailed)?;

    payload.zeroize();

    // 5. Pack into envelope: [Salt 32B] || [Nonce 24B] || [Ciphertext 1712B]
    let mut envelope = Vec::with_capacity(KEYSTORE_ENVELOPE_SIZE);
    envelope.extend_from_slice(&salt);
    envelope.extend_from_slice(&nonce_bytes);
    envelope.extend_from_slice(&ciphertext);

    Ok(envelope)
}

/// Decrypts a keystore envelope using the user password, verifies integrity,
/// and reconstructs the `HybridKeyPair`.
///
/// Immediately zeroizes password, KEK, and intermediate buffers.
pub fn import_keystore(
    envelope: &[u8],
    password: &mut [u8],
) -> Result<HybridKeyPair, ContainerError> {
    if envelope.len() != KEYSTORE_ENVELOPE_SIZE {
        password.zeroize();
        return Err(ContainerError::InvalidHeader);
    }

    let salt = &envelope[0..KEYSTORE_SALT_SIZE];
    let nonce_bytes = &envelope[KEYSTORE_SALT_SIZE..KEYSTORE_SALT_SIZE + KEYSTORE_NONCE_SIZE];
    let ciphertext = &envelope[KEYSTORE_SALT_SIZE + KEYSTORE_NONCE_SIZE..];

    // 1. Derive KEK via Argon2id
    let mut kek = [0u8; 32];
    let argon2 = Argon2::default();
    let res = argon2.hash_password_into(password, salt, &mut kek);
    password.zeroize();

    res.map_err(|e| ContainerError::CryptoError(format!("Argon2id KDF failed: {e}")))?;

    // 2. Decrypt with XChaCha20-Poly1305
    let cipher = XChaCha20Poly1305::new_from_slice(&kek)
        .map_err(|e| ContainerError::CryptoError(format!("{e}")))?;
    kek.zeroize();

    let xnonce = XNonce::from_slice(nonce_bytes);
    let mut decrypted = cipher
        .decrypt(
            xnonce,
            Payload {
                msg: ciphertext,
                aad: KEYSTORE_AAD,
            },
        )
        .map_err(|_| ContainerError::InvalidPassword)?;

    if decrypted.len() != KEYSTORE_PAYLOAD_SIZE {
        decrypted.zeroize();
        return Err(ContainerError::InvalidHeader);
    }

    // 3. Extract 96-byte seed and restore HybridKeyPair
    let mut seed_bytes = [0u8; 96];
    seed_bytes.copy_from_slice(&decrypted[0..96]);
    decrypted.zeroize();

    let seed = LockedSeed::new(seed_bytes);
    seed_bytes.zeroize();

    let keypair = generate_keypair(&seed);
    Ok(keypair)
}

// =========================================================================
// 2. Blind File Header & Chunked Stream AEAD
// =========================================================================

/// Computes the 1600-byte XOR mask for blinding the hybrid ciphertext.
fn compute_header_mask(header_salt: &[u8; HEADER_SALT_SIZE]) -> [u8; HYBRID_CIPHERTEXT_SIZE] {
    let mut hasher = Shake256::default();
    hasher.update(header_salt);
    hasher.update(HEADER_MASK_DOMAIN);
    let mut reader = hasher.finalize_xof();
    let mut mask = [0u8; HYBRID_CIPHERTEXT_SIZE];
    XofReader::read(&mut reader, &mut mask);
    mask
}

/// Constructs a unique 24-byte nonce for chunk `chunk_index`:
/// [0..16]: First 16 bytes of header_salt
/// [16..24]: chunk_index (8 bytes, little-endian)
fn make_chunk_nonce(header_salt: &[u8; HEADER_SALT_SIZE], chunk_index: u64) -> [u8; 24] {
    let mut nonce = [0u8; 24];
    nonce[0..16].copy_from_slice(&header_salt[0..16]);
    nonce[16..24].copy_from_slice(&chunk_index.to_le_bytes());
    nonce
}

/// Constructs the 9-byte AAD binding [chunk_index (8B LE) || is_final (1B)]
fn make_chunk_aad(chunk_index: u64, is_final: bool) -> [u8; 9] {
    let mut aad = [0u8; 9];
    aad[0..8].copy_from_slice(&chunk_index.to_le_bytes());
    aad[8] = if is_final { 0x01 } else { 0x00 };
    aad
}

/// Encrypts an arbitrary data stream from `reader` to `writer` using:
/// 1. Stealth blind header (32B random salt + 1600B blinded HybridCiphertext).
/// 2. 64KB chunk-level AEAD with strict AAD binding [chunk_index || is_final].
pub fn encrypt_stream<R: Read, W: Write>(
    recipient_pk: &HybridPublicKey,
    mut reader: R,
    mut writer: W,
) -> Result<(), ContainerError> {
    // 1. Generate 32-byte header salt
    let mut header_salt = [0u8; HEADER_SALT_SIZE];
    OsRng.fill_bytes(&mut header_salt);

    // 2. Perform hybrid encapsulation to obtain session key & HybridCiphertext
    let (ciphertext, session_key) = hybrid_encapsulate(recipient_pk, &mut OsRng)
        .map_err(|e| ContainerError::CryptoError(format!("{e}")))?;

    // 3. Blind the HybridCiphertext by XORing with Shake256(header_salt || b"header_mask")
    let raw_ct = ciphertext.to_bytes();
    let mask = compute_header_mask(&header_salt);
    let mut masked_ct = [0u8; HYBRID_CIPHERTEXT_SIZE];
    for i in 0..HYBRID_CIPHERTEXT_SIZE {
        masked_ct[i] = raw_ct[i] ^ mask[i];
    }

    // 4. Write stealth blind header (1632 bytes of uniform white noise)
    writer.write_all(&header_salt)?;
    writer.write_all(&masked_ct)?;

    // 5. Initialize XChaCha20-Poly1305 cipher with session key
    let cipher = XChaCha20Poly1305::new_from_slice(session_key.as_bytes())
        .map_err(|e| ContainerError::CryptoError(format!("{e}")))?;

    // 6. Stream chunks with lookahead to reliably determine final chunk
    let mut chunk_buf = vec![0u8; CHUNK_SIZE];
    let mut chunk_index: u64 = 0;

    // Read initial block
    let mut n = read_full_or_eof(&mut reader, &mut chunk_buf)?;

    loop {
        // Peek if more bytes exist
        let mut next_byte = [0u8; 1];
        let has_more = match reader.read(&mut next_byte)? {
            0 => false,
            1 => true,
            _ => unreachable!(),
        };

        let is_final = !has_more;
        let nonce_bytes = make_chunk_nonce(&header_salt, chunk_index);
        let xnonce = XNonce::from_slice(&nonce_bytes);
        let aad = make_chunk_aad(chunk_index, is_final);

        let ct_chunk = cipher
            .encrypt(
                xnonce,
                Payload {
                    msg: &chunk_buf[..n],
                    aad: &aad,
                },
            )
            .map_err(|_| ContainerError::AuthenticationFailed)?;

        writer.write_all(&ct_chunk)?;

        if is_final {
            break;
        }

        // Prepare next chunk: first byte is the peeked byte
        chunk_buf[0] = next_byte[0];
        let rest = read_full_or_eof(&mut reader, &mut chunk_buf[1..])?;
        n = 1 + rest;
        chunk_index += 1;
    }

    writer.flush()?;
    Ok(())
}

/// Helper to read into a buffer until full or EOF is reached.
fn read_full_or_eof<R: Read>(reader: &mut R, buf: &mut [u8]) -> std::io::Result<usize> {
    let mut total = 0;
    while total < buf.len() {
        match reader.read(&mut buf[total..]) {
            Ok(0) => break,
            Ok(n) => total += n,
            Err(ref e) if e.kind() == std::io::ErrorKind::Interrupted => continue,
            Err(e) => return Err(e),
        }
    }
    Ok(total)
}

/// Decrypts a stream encrypted with `encrypt_stream` from `reader` to `writer`.
///
/// Verifies each chunk's AEAD tag and strict AAD [chunk_index || is_final].
/// Aborts immediately on any tampering, reordering, or truncation.
pub fn decrypt_stream<R: Read, W: Write>(
    recipient_sk: &HybridPrivateKey,
    mut reader: R,
    mut writer: W,
) -> Result<(), ContainerError> {
    // 1. Read header salt (32B)
    let mut header_salt = [0u8; HEADER_SALT_SIZE];
    reader.read_exact(&mut header_salt)?;

    // 2. Read masked ciphertext (1600B)
    let mut masked_ct = [0u8; HYBRID_CIPHERTEXT_SIZE];
    reader.read_exact(&mut masked_ct)?;

    // 3. Unmask HybridCiphertext
    let mask = compute_header_mask(&header_salt);
    let mut raw_ct = [0u8; HYBRID_CIPHERTEXT_SIZE];
    for i in 0..HYBRID_CIPHERTEXT_SIZE {
        raw_ct[i] = masked_ct[i] ^ mask[i];
    }

    let ciphertext = HybridCiphertext::from_bytes(&raw_ct)
        .map_err(|_| ContainerError::InvalidHeader)?;

    // 4. Decapsulate session key
    let session_key = hybrid_decapsulate(recipient_sk, &ciphertext)
        .map_err(|_| ContainerError::AuthenticationFailed)?;

    // 5. Initialize XChaCha20-Poly1305 cipher
    let cipher = XChaCha20Poly1305::new_from_slice(session_key.as_bytes())
        .map_err(|e| ContainerError::CryptoError(format!("{e}")))?;

    // 6. Decrypt chunks with lookahead to detect EOF
    let mut chunk_buf = vec![0u8; INTERMEDIATE_CHUNK_WIRE_SIZE];
    let mut chunk_index: u64 = 0;

    let mut n = read_full_or_eof(&mut reader, &mut chunk_buf)?;
    if n < TAG_SIZE {
        return Err(ContainerError::UnexpectedEof);
    }

    loop {
        // Peek if more bytes exist
        let mut next_byte = [0u8; 1];
        let has_more = match reader.read(&mut next_byte)? {
            0 => false,
            1 => true,
            _ => unreachable!(),
        };

        let is_final = !has_more;
        if !is_final && n != INTERMEDIATE_CHUNK_WIRE_SIZE {
            // Intermediate chunks must be exactly 65552 bytes
            return Err(ContainerError::InvalidChunkSize);
        }

        let nonce_bytes = make_chunk_nonce(&header_salt, chunk_index);
        let xnonce = XNonce::from_slice(&nonce_bytes);
        let aad = make_chunk_aad(chunk_index, is_final);

        let plaintext = cipher
            .decrypt(
                xnonce,
                Payload {
                    msg: &chunk_buf[..n],
                    aad: &aad,
                },
            )
            .map_err(|_| ContainerError::AuthenticationFailed)?;

        writer.write_all(&plaintext)?;

        if is_final {
            break;
        }

        // Prepare next chunk: first byte is the peeked byte
        chunk_buf[0] = next_byte[0];
        let rest = read_full_or_eof(&mut reader, &mut chunk_buf[1..])?;
        n = 1 + rest;
        chunk_index += 1;
    }

    writer.flush()?;
    Ok(())
}

/// Convenience in-memory encryption helper.
pub fn encrypt_bytes(
    recipient_pk: &HybridPublicKey,
    plaintext: &[u8],
) -> Result<Vec<u8>, ContainerError> {
    let mut out = Vec::new();
    encrypt_stream(recipient_pk, plaintext, &mut out)?;
    Ok(out)
}

/// Convenience in-memory decryption helper.
pub fn decrypt_bytes(
    recipient_sk: &HybridPrivateKey,
    ciphertext: &[u8],
) -> Result<Vec<u8>, ContainerError> {
    let mut out = Vec::new();
    decrypt_stream(recipient_sk, ciphertext, &mut out)?;
    Ok(out)
}
