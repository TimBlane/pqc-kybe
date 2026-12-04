use std::sync::Mutex;
use sha3::{Digest, Sha3_256};
use zeroize::Zeroize;

use crate::crypto::container::{
    decrypt_stream, encrypt_stream, export_keystore, generate_keyfile_file, import_keystore,
    prepare_keystore_secret,
};
use crate::crypto::entropy::EntropyPool;
use crate::crypto::hybrid_kem::{
    generate_keypair, HybridKeyPair, HybridPublicKey, HYBRID_PUBKEY_SIZE,
};

/// Global in-memory entropy session.
/// Never leaks seeds or raw key material across FFI boundary.
static ENTROPY_SESSION: Mutex<Option<EntropyPool>> = Mutex::new(None);

/// Status of the active entropy collection session.
#[derive(Debug, Clone)]
pub struct EntropyStatus {
    /// Progress ratio between 0.0 and 1.0 (1.0 = 512 min-entropy bits reached).
    pub progress: f64,
    /// Estimated conservative min-entropy in bits.
    pub accumulated_bits: f64,
    /// 64-character lowercase hex visual digest for matrix animation.
    pub visual_digest_hex: String,
    /// True when sufficient entropy has been gathered and key generation can proceed.
    pub is_ready: bool,
}

/// Public identity information safe to share or display in UI.
#[derive(Debug, Clone)]
pub struct PublicKeyInfo {
    /// 1600-byte combined public key (32B X25519 + 1568B ML-KEM-1024).
    pub public_key_bytes: Vec<u8>,
    /// 64-character SHA3-256 hex fingerprint.
    pub fingerprint_hex: String,
}

/// Resets and initializes the global entropy session with default 512-bit target.
#[flutter_rust_bridge::frb(sync)]
pub fn init_entropy_session() -> Result<(), String> {
    let mut guard = ENTROPY_SESSION
        .lock()
        .map_err(|e| format!("Failed to lock entropy session: {e}"))?;
    *guard = Some(EntropyPool::with_default_target());
    Ok(())
}

/// Ingests a physical interaction event into the entropy pool and returns updated status.
/// Marked as synchronous for minimal latency in high-frequency touch / gesture callbacks.
#[flutter_rust_bridge::frb(sync)]
pub fn push_physical_event(
    x: f64,
    y: f64,
    timestamp_us: u64,
    pressure: f64,
    gyro_x: f64,
    gyro_y: f64,
    gyro_z: f64,
) -> Result<EntropyStatus, String> {
    let mut guard = ENTROPY_SESSION
        .lock()
        .map_err(|e| format!("Failed to lock entropy session: {e}"))?;
    let pool = guard.as_mut().ok_or_else(|| {
        "Entropy session not initialized. Call init_entropy_session() first.".to_string()
    })?;

    pool.push_event(x, y, timestamp_us, pressure, gyro_x, gyro_y, gyro_z);

    Ok(EntropyStatus {
        progress: pool.progress(),
        accumulated_bits: pool.accumulated_bits(),
        visual_digest_hex: pool.visual_digest_hex(),
        is_ready: pool.progress() >= 1.0,
    })
}

/// Queries the current status of the entropy session without pushing an event.
#[flutter_rust_bridge::frb(sync)]
pub fn get_entropy_status() -> Result<EntropyStatus, String> {
    let guard = ENTROPY_SESSION
        .lock()
        .map_err(|e| format!("Failed to lock entropy session: {e}"))?;
    let pool = guard.as_ref().ok_or_else(|| {
        "Entropy session not initialized. Call init_entropy_session() first.".to_string()
    })?;

    Ok(EntropyStatus {
        progress: pool.progress(),
        accumulated_bits: pool.accumulated_bits(),
        visual_digest_hex: pool.visual_digest_hex(),
        is_ready: pool.progress() >= 1.0,
    })
}

/// Computes a 64-character SHA3-256 hexadecimal fingerprint for a public key.
#[flutter_rust_bridge::frb(sync)]
pub fn compute_public_key_fingerprint(public_key_bytes: Vec<u8>) -> Result<String, String> {
    if public_key_bytes.len() != HYBRID_PUBKEY_SIZE {
        return Err(format!(
            "Invalid public key length: expected {HYBRID_PUBKEY_SIZE}, got {}",
            public_key_bytes.len()
        ));
    }
    let mut hasher = Sha3_256::new();
    hasher.update(&public_key_bytes);
    let fp_bytes = hasher.finalize();
    let mut fingerprint_hex = String::with_capacity(64);
    for b in fp_bytes {
        use std::fmt::Write;
        let _ = write!(&mut fingerprint_hex, "{:02x}", b);
    }
    Ok(fingerprint_hex)
}

/// Generates a dedicated 32-byte cryptographically random `.key` Keyfile
/// directly in Rust using `OsRng`, keeping raw keyfile bytes off the Dart heap.
pub fn generate_keyfile(output_path: String) -> Result<(), String> {
    generate_keyfile_file(std::path::Path::new(&output_path))
        .map_err(|e| format!("Failed to generate keyfile: {e}"))
}

fn unlock_keystore_from_file(
    keystore_path: &str,
    password: &mut Vec<u8>,
    keyfile_path: Option<&str>,
) -> Result<HybridKeyPair, String> {
    let envelope = match std::fs::read(keystore_path) {
        Ok(bytes) => bytes,
        Err(e) => {
            password.zeroize();
            return Err(format!("Failed to read keystore file '{keystore_path}': {e}"));
        }
    };

    let mut secret = prepare_keystore_secret(password, keyfile_path)
        .map_err(|e| format!("Failed to unlock keystore: {e}"))?;

    import_keystore(&envelope, &mut secret)
        .map_err(|e| format!("Failed to unlock keystore: {e}"))
}

/// Finalizes the accumulated physical entropy, deterministically derives a hybrid keypair,
/// seals the private seed into an Argon2id + XChaCha20Poly1305 keystore envelope,
/// writes it to `output_path`, and resets the entropy pool.
///
/// When `keyfile_path` is provided, binds the password with the strictly validated 32-byte `.key`
/// file inside Rust via domain-separated SHA3-256 and zeroizes all secret buffers immediately.
pub fn generate_and_save_identity(
    mut password: Vec<u8>,
    keyfile_path: Option<String>,
    output_path: String,
) -> Result<PublicKeyInfo, String> {
    let mut guard = ENTROPY_SESSION.lock().map_err(|e| {
        password.zeroize();
        format!("Failed to lock entropy session: {e}")
    })?;

    let pool = guard.as_mut().ok_or_else(|| {
        password.zeroize();
        "Entropy session not initialized. Call init_entropy_session() first.".to_string()
    })?;

    if pool.progress() < 1.0 {
        let prog = pool.progress();
        let bits = pool.accumulated_bits();
        password.zeroize();
        return Err(format!(
            "Insufficient entropy: {:.1}% gathered ({:.1} bits, minimum 512 required)",
            prog * 100.0,
            bits
        ));
    }

    // Prepare/validate password + optional keyfile BEFORE consuming the entropy pool
    let mut secret = prepare_keystore_secret(&mut password, keyfile_path.as_deref())
        .map_err(|e| format!("Failed to prepare keystore protection secret: {e}"))?;

    let seed = pool.finalize_seed().map_err(|e| {
        secret.zeroize();
        format!("Entropy finalization failed: {e}")
    })?;

    // Reset pool immediately to prevent reuse
    *guard = None;

    let keypair = generate_keypair(&seed);
    let pubkey_bytes = keypair.public.to_bytes();

    let envelope = export_keystore(&seed, &keypair, &mut secret)
        .map_err(|e| format!("Failed to generate keystore envelope: {e}"))?;

    // Ensure target directory exists
    if let Some(parent) = std::path::Path::new(&output_path).parent() {
        if !parent.as_os_str().is_empty() {
            let _ = std::fs::create_dir_all(parent);
        }
    }

    std::fs::write(&output_path, &envelope)
        .map_err(|e| format!("Failed to write keystore file '{output_path}': {e}"))?;

    let fingerprint_hex = compute_public_key_fingerprint(pubkey_bytes.to_vec())?;

    Ok(PublicKeyInfo {
        public_key_bytes: pubkey_bytes.to_vec(),
        fingerprint_hex,
    })
}

/// Unlocks an existing keystore file with the given password and optional `.key` keyfile
/// to extract public key and fingerprint. Secret buffers are immediately zeroized in Rust.
pub fn load_public_key_from_keystore(
    keystore_path: String,
    mut password: Vec<u8>,
    keyfile_path: Option<String>,
) -> Result<PublicKeyInfo, String> {
    let keypair = unlock_keystore_from_file(&keystore_path, &mut password, keyfile_path.as_deref())?;

    let pubkey_bytes = keypair.public.to_bytes();
    let fingerprint_hex = compute_public_key_fingerprint(pubkey_bytes.to_vec())?;

    Ok(PublicKeyInfo {
        public_key_bytes: pubkey_bytes.to_vec(),
        fingerprint_hex,
    })
}

/// Encrypts raw bytes using recipient's hybrid public key.
pub fn encrypt_bytes(
    recipient_public_key_bytes: Vec<u8>,
    plaintext: Vec<u8>,
) -> Result<Vec<u8>, String> {
    let pk = HybridPublicKey::from_bytes(&recipient_public_key_bytes)
        .map_err(|e| format!("Invalid recipient public key: {e}"))?;

    crate::crypto::container::encrypt_bytes(&pk, &plaintext)
        .map_err(|e| format!("Encryption failed: {e}"))
}

/// Decrypts raw ciphertext bytes using a password-protected keystore file and optional `.key` keyfile.
/// Secret buffers are immediately zeroized in Rust memory.
pub fn decrypt_bytes(
    keystore_path: String,
    mut password: Vec<u8>,
    keyfile_path: Option<String>,
    ciphertext: Vec<u8>,
) -> Result<Vec<u8>, String> {
    let keypair = unlock_keystore_from_file(&keystore_path, &mut password, keyfile_path.as_deref())?;

    crate::crypto::container::decrypt_bytes(&keypair.private, &ciphertext)
        .map_err(|e| format!("Decryption failed: {e}"))
}

/// Writes `output_path` atomically via a temporary sibling file, deleting the temporary file
/// if `write_fn` fails so partially processed or unauthenticated bytes never remain at `output_path`.
fn write_via_temp_file<F>(output_path: &str, write_fn: F) -> Result<(), String>
where
    F: FnOnce(&mut std::io::BufWriter<std::fs::File>) -> Result<(), String>,
{
    let out_path = std::path::Path::new(output_path);
    let parent = out_path
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| std::path::Path::new("."));

    if let Some(p) = out_path.parent().filter(|p| !p.as_os_str().is_empty()) {
        let _ = std::fs::create_dir_all(p);
    }

    let file_name = out_path
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or("output");
    let pid = std::process::id();
    let nanos = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0);

    let mut temp_path = None;
    let mut file_handle = None;
    for attempt in 0..16u32 {
        let candidate = parent.join(format!(".{file_name}.pqc_tmp_{pid}_{nanos}_{attempt}"));
        match std::fs::OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(&candidate)
        {
            Ok(f) => {
                temp_path = Some(candidate);
                file_handle = Some(f);
                break;
            }
            Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => continue,
            Err(e) => return Err(format!("Failed to create temporary output file: {e}")),
        }
    }

    let temp_path = temp_path.ok_or_else(|| "Failed to allocate unique temporary output file".to_string())?;
    let file = file_handle.ok_or_else(|| "Failed to open temporary output file".to_string())?;
    let mut writer = std::io::BufWriter::new(file);

    let op_res = write_fn(&mut writer);
    if let Err(err) = op_res {
        drop(writer);
        let _ = std::fs::remove_file(&temp_path);
        return Err(err);
    }

    {
        use std::io::Write;
        if let Err(e) = writer.flush() {
            drop(writer);
            let _ = std::fs::remove_file(&temp_path);
            return Err(format!("Failed to flush output file '{output_path}': {e}"));
        }
    }
    drop(writer);

    if let Err(e) = std::fs::rename(&temp_path, out_path) {
        let _ = std::fs::remove_file(&temp_path);
        return Err(format!("Failed to finalize output file '{output_path}': {e}"));
    }

    Ok(())
}

/// Encrypts a file at `input_path` to `output_path` using recipient's hybrid public key.
/// Streams data in 64KB authenticated chunks with stealth blind header.
pub fn encrypt_file(
    recipient_public_key_bytes: Vec<u8>,
    input_path: String,
    output_path: String,
) -> Result<(), String> {
    let pk = HybridPublicKey::from_bytes(&recipient_public_key_bytes)
        .map_err(|e| format!("Invalid recipient public key: {e}"))?;

    let reader = std::fs::File::open(&input_path)
        .map_err(|e| format!("Failed to open input file '{input_path}': {e}"))?;
    let reader = std::io::BufReader::new(reader);

    write_via_temp_file(&output_path, |writer| {
        encrypt_stream(&pk, reader, writer).map_err(|e| format!("File encryption failed: {e}"))
    })
}

/// Decrypts an encrypted file at `input_path` to `output_path` using a password-protected keystore file
/// and optional `.key` keyfile. Verifies each chunk's authenticity and sequence before committing output.
/// Secret buffers are immediately zeroized in Rust memory.
pub fn decrypt_file(
    keystore_path: String,
    mut password: Vec<u8>,
    keyfile_path: Option<String>,
    input_path: String,
    output_path: String,
) -> Result<(), String> {
    let keypair = unlock_keystore_from_file(&keystore_path, &mut password, keyfile_path.as_deref())?;

    let reader = std::fs::File::open(&input_path)
        .map_err(|e| format!("Failed to open encrypted file '{input_path}': {e}"))?;
    let reader = std::io::BufReader::new(reader);

    write_via_temp_file(&output_path, |writer| {
        decrypt_stream(&keypair.private, reader, writer)
            .map_err(|e| format!("File decryption failed: {e}"))
    })
}
