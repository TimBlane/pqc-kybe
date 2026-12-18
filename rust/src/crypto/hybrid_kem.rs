use hkdf::Hkdf;
use ml_kem::kem::{Decapsulate, Encapsulate};
use ml_kem::{EncodedSizeUser, KemCore, MlKem1024, MlKem1024Params};
use rand_core::{CryptoRng, RngCore};
use sha3::{Digest, Sha3_256};
use x25519_dalek::{PublicKey as X25519PublicKey, StaticSecret as X25519StaticSecret};
use zeroize::{Zeroize, ZeroizeOnDrop};

use super::entropy::LockedSeed;

pub const X25519_PUBKEY_SIZE: usize = 32;
pub const MLKEM_Q: u16 = 3329;
pub const MLKEM1024_EK_T_SIZE: usize = 1536;
pub const MLKEM1024_EK_SIZE: usize = 1568;
pub const HYBRID_PUBKEY_SIZE: usize = X25519_PUBKEY_SIZE + MLKEM1024_EK_SIZE; // 1600 bytes

pub const MLKEM1024_CT_SIZE: usize = 1568;
pub const HYBRID_CIPHERTEXT_SIZE: usize = X25519_PUBKEY_SIZE + MLKEM1024_CT_SIZE; // 1600 bytes

pub const SYMMETRIC_KEY_SIZE: usize = 32;

/// Domain separation tag for Hybrid KEM derivation
const HKDF_SALT: &[u8] = b"PQC-Kybe-Hybrid-KEM-v1";

/// Computes a cryptographically bound transcript hash for HKDF context binding (RFC 9180 HPKE style).
///
/// Binds:
/// - Domain label: b"PQC-Kybe-Hybrid-Transcript-v1"
/// - Recipient public key (1600 bytes: 32B X25519 + 1568B ML-KEM encapsulation key)
/// - Hybrid ciphertext (1600 bytes: 32B ephemeral X25519 public key + 1568B ML-KEM ciphertext)
fn compute_transcript_info(
    recipient_pk: &[u8; HYBRID_PUBKEY_SIZE],
    ciphertext: &[u8; HYBRID_CIPHERTEXT_SIZE],
) -> [u8; 32] {
    let mut hasher = Sha3_256::new();
    hasher.update(b"PQC-Kybe-Hybrid-Transcript-v1");
    hasher.update(recipient_pk);
    hasher.update(ciphertext);
    let digest = hasher.finalize();
    let mut info = [0u8; 32];
    info.copy_from_slice(&digest);
    info
}

#[derive(Debug, Clone, PartialEq)]
pub enum HybridKemError {
    InvalidPublicKeyLength { expected: usize, actual: usize },
    InvalidCiphertextLength { expected: usize, actual: usize },
    EncapsulationFailed(String),
    DecapsulationFailed(String),
    KdfFailed(String),
    InvalidKeyData(String),
}

impl std::fmt::Display for HybridKemError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Self::InvalidPublicKeyLength { expected, actual } => {
                write!(f, "Invalid public key length: expected {expected}, got {actual}")
            }
            Self::InvalidCiphertextLength { expected, actual } => {
                write!(f, "Invalid ciphertext length: expected {expected}, got {actual}")
            }
            Self::EncapsulationFailed(msg) => write!(f, "Encapsulation failed: {msg}"),
            Self::DecapsulationFailed(msg) => write!(f, "Decapsulation failed: {msg}"),
            Self::KdfFailed(msg) => write!(f, "KDF derivation failed: {msg}"),
            Self::InvalidKeyData(msg) => write!(f, "Invalid key data: {msg}"),
        }
    }
}

impl std::error::Error for HybridKemError {}

/// Secure symmetric key wrapper for XChaCha20-Poly1305.
/// Automatically zeroized on drop.
#[derive(Zeroize, ZeroizeOnDrop)]
pub struct SymmetricKey {
    key: [u8; SYMMETRIC_KEY_SIZE],
}

impl SymmetricKey {
    pub fn new(key: [u8; SYMMETRIC_KEY_SIZE]) -> Self {
        Self { key }
    }

    pub fn as_bytes(&self) -> &[u8; SYMMETRIC_KEY_SIZE] {
        &self.key
    }
}

/// Hybrid Public Key combining classical X25519 and post-quantum ML-KEM-1024.
#[derive(Clone)]
pub struct HybridPublicKey {
    pub x25519: X25519PublicKey,
    pub mlkem: ml_kem::kem::EncapsulationKey<MlKem1024Params>,
}

impl HybridPublicKey {
    /// Serializes the hybrid public key into a fixed 1600-byte array:
    /// [0..32]: X25519 public key
    /// [32..1600]: ML-KEM-1024 encapsulation key
    pub fn to_bytes(&self) -> [u8; HYBRID_PUBKEY_SIZE] {
        let mut out = [0u8; HYBRID_PUBKEY_SIZE];
        out[0..X25519_PUBKEY_SIZE].copy_from_slice(self.x25519.as_bytes());
        let ek_encoded = self.mlkem.as_bytes();
        out[X25519_PUBKEY_SIZE..HYBRID_PUBKEY_SIZE].copy_from_slice(&ek_encoded);
        out
    }

    /// Deserializes a hybrid public key from a 1600-byte slice.
    pub fn from_bytes(slice: &[u8]) -> Result<Self, HybridKemError> {
        if slice.len() != HYBRID_PUBKEY_SIZE {
            return Err(HybridKemError::InvalidPublicKeyLength {
                expected: HYBRID_PUBKEY_SIZE,
                actual: slice.len(),
            });
        }

        let mut x25519_bytes = [0u8; X25519_PUBKEY_SIZE];
        x25519_bytes.copy_from_slice(&slice[0..X25519_PUBKEY_SIZE]);
        let x25519 = X25519PublicKey::from(x25519_bytes);

        let mlkem_slice = &slice[X25519_PUBKEY_SIZE..HYBRID_PUBKEY_SIZE];
        validate_mlkem1024_ek_modulus(mlkem_slice)?;
        let ek_encoded = ml_kem::Encoded::<ml_kem::kem::EncapsulationKey<MlKem1024Params>>::try_from(mlkem_slice)
            .map_err(|_| HybridKemError::InvalidKeyData("Invalid ML-KEM-1024 encapsulation key bytes".into()))?;
        let mlkem = ml_kem::kem::EncapsulationKey::<MlKem1024Params>::from_bytes(&ek_encoded);

        Ok(Self { x25519, mlkem })
    }
}

/// Validates FIPS 203 Section 7.2 modulus compliance on an ML-KEM-1024 encapsulation key:
/// every unpacked 12-bit coefficient in `t_hat` (`0..1536`) must be strictly less than `q = 3329`.
fn validate_mlkem1024_ek_modulus(mlkem_ek_bytes: &[u8]) -> Result<(), HybridKemError> {
    if mlkem_ek_bytes.len() != MLKEM1024_EK_SIZE {
        return Err(HybridKemError::InvalidPublicKeyLength {
            expected: HYBRID_PUBKEY_SIZE,
            actual: X25519_PUBKEY_SIZE + mlkem_ek_bytes.len(),
        });
    }

    for (chunk_idx, chunk) in mlkem_ek_bytes[..MLKEM1024_EK_T_SIZE]
        .chunks_exact(3)
        .enumerate()
    {
        let c0 = (chunk[0] as u16) | (((chunk[1] & 0x0f) as u16) << 8);
        let c1 = ((chunk[1] >> 4) as u16) | ((chunk[2] as u16) << 4);
        if c0 >= MLKEM_Q || c1 >= MLKEM_Q {
            return Err(HybridKemError::InvalidKeyData(format!(
                "Non-canonical ML-KEM-1024 encapsulation key coefficient (>= {MLKEM_Q}) near byte offset {}",
                chunk_idx * 3
            )));
        }
    }

    Ok(())
}

/// Hybrid Private Key combining classical X25519 and post-quantum ML-KEM-1024.
/// X25519StaticSecret zeroes its private key on drop automatically.
pub struct HybridPrivateKey {
    pub x25519: X25519StaticSecret,
    pub mlkem: ml_kem::kem::DecapsulationKey<MlKem1024Params>,
}

impl HybridPrivateKey {
    /// Extracts the corresponding `HybridPublicKey` from this private key.
    pub fn public_key(&self) -> HybridPublicKey {
        HybridPublicKey {
            x25519: X25519PublicKey::from(&self.x25519),
            mlkem: self.mlkem.encapsulation_key().clone(),
        }
    }
}

/// Hybrid KeyPair containing both public and private components.
pub struct HybridKeyPair {
    pub public: HybridPublicKey,
    pub private: HybridPrivateKey,
}

/// Generates a deterministic hybrid keypair from a 96-byte `LockedSeed`.
///
/// Deterministic derivation ensures reproducibility when restored from a verified seed:
/// - First 64 bytes -> ML-KEM-1024 (d: 32 bytes, z: 32 bytes) via FIPS 203 KeyGen_internal
/// - Last 32 bytes -> X25519 StaticSecret
pub fn generate_keypair(seed: &LockedSeed) -> HybridKeyPair {
    // 1. Classical X25519 keypair
    let x25519_secret = X25519StaticSecret::from(seed.x25519_seed());
    let x25519_public = X25519PublicKey::from(&x25519_secret);

    // 2. Post-quantum ML-KEM-1024 keypair
    let d = seed.mlkem_d().into();
    let z = seed.mlkem_z().into();
    let (mlkem_dk, mlkem_ek) = MlKem1024::generate_deterministic(&d, &z);

    HybridKeyPair {
        public: HybridPublicKey {
            x25519: x25519_public,
            mlkem: mlkem_ek,
        },
        private: HybridPrivateKey {
            x25519: x25519_secret,
            mlkem: mlkem_dk,
        },
    }
}

/// Hybrid Ciphertext structure holding classical ephemeral public key and ML-KEM-1024 ciphertext.
#[derive(Clone)]
pub struct HybridCiphertext {
    pub x25519_ephemeral: X25519PublicKey,
    pub mlkem_ciphertext: ml_kem::Ciphertext<MlKem1024>,
}

impl HybridCiphertext {
    /// Serializes ciphertext into a fixed 1600-byte array:
    /// [0..32]: X25519 ephemeral public key
    /// [32..1600]: ML-KEM-1024 ciphertext
    pub fn to_bytes(&self) -> [u8; HYBRID_CIPHERTEXT_SIZE] {
        let mut out = [0u8; HYBRID_CIPHERTEXT_SIZE];
        out[0..X25519_PUBKEY_SIZE].copy_from_slice(self.x25519_ephemeral.as_bytes());
        out[X25519_PUBKEY_SIZE..HYBRID_CIPHERTEXT_SIZE].copy_from_slice(self.mlkem_ciphertext.as_slice());
        out
    }

    /// Deserializes ciphertext from a 1600-byte slice.
    pub fn from_bytes(slice: &[u8]) -> Result<Self, HybridKemError> {
        if slice.len() != HYBRID_CIPHERTEXT_SIZE {
            return Err(HybridKemError::InvalidCiphertextLength {
                expected: HYBRID_CIPHERTEXT_SIZE,
                actual: slice.len(),
            });
        }

        let mut eph_bytes = [0u8; X25519_PUBKEY_SIZE];
        eph_bytes.copy_from_slice(&slice[0..X25519_PUBKEY_SIZE]);
        let x25519_ephemeral = X25519PublicKey::from(eph_bytes);

        let mlkem_slice = &slice[X25519_PUBKEY_SIZE..HYBRID_CIPHERTEXT_SIZE];
        let mlkem_ciphertext = ml_kem::Ciphertext::<MlKem1024>::try_from(mlkem_slice)
            .map_err(|_| HybridKemError::InvalidCiphertextLength {
                expected: MLKEM1024_CT_SIZE,
                actual: mlkem_slice.len(),
            })?;

        Ok(Self {
            x25519_ephemeral,
            mlkem_ciphertext,
        })
    }
}

/// Encapsulates a shared symmetric key to a recipient's `HybridPublicKey`.
///
/// Combines classical X25519 ECDH and post-quantum ML-KEM-1024 encapsulation.
/// Derives the final 32-byte symmetric key via HKDF-SHA3-256.
pub fn hybrid_encapsulate(
    recipient_public_key: &HybridPublicKey,
    rng: &mut (impl CryptoRng + RngCore),
) -> Result<(HybridCiphertext, SymmetricKey), HybridKemError> {
    // 1. Classical X25519 ephemeral ECDH
    let ephemeral_secret = X25519StaticSecret::random_from_rng(&mut *rng);
    let ephemeral_public = X25519PublicKey::from(&ephemeral_secret);
    let ss_classical = ephemeral_secret.diffie_hellman(&recipient_public_key.x25519);

    // 2. Post-quantum ML-KEM-1024 encapsulation
    let (mlkem_ct, ss_pqc) = recipient_public_key
        .mlkem
        .encapsulate(rng)
        .map_err(|e| HybridKemError::EncapsulationFailed(format!("{e:?}")))?;

    let ciphertext = HybridCiphertext {
        x25519_ephemeral: ephemeral_public,
        mlkem_ciphertext: mlkem_ct,
    };

    // 3. Hybrid KDF mixing with RFC 9180 HPKE transcript context binding:
    // IKM = ss_classical || ss_pqc
    // Info = SHA3-256("PQC-Kybe-Hybrid-Transcript-v1" || recipient_pk || ciphertext)
    let mut ikm = [0u8; 64];
    ikm[0..32].copy_from_slice(ss_classical.as_bytes());
    ikm[32..64].copy_from_slice(ss_pqc.as_slice());

    let recipient_pk_bytes = recipient_public_key.to_bytes();
    let ct_bytes = ciphertext.to_bytes();
    let transcript_info = compute_transcript_info(&recipient_pk_bytes, &ct_bytes);

    let hk = Hkdf::<Sha3_256>::new(Some(HKDF_SALT), &ikm);
    let mut okm = [0u8; SYMMETRIC_KEY_SIZE];
    hk.expand(&transcript_info, &mut okm)
        .map_err(|e| HybridKemError::KdfFailed(format!("{e:?}")))?;

    // Zeroize intermediate secret buffers
    ikm.zeroize();

    let key = SymmetricKey::new(okm);
    okm.zeroize();

    Ok((ciphertext, key))
}

/// Decapsulates a hybrid ciphertext using the recipient's `HybridPrivateKey`.
///
/// Recovers the exact same 32-byte symmetric key via dual Diffie-Hellman + ML-KEM decapsulation.
pub fn hybrid_decapsulate(
    private_key: &HybridPrivateKey,
    ciphertext: &HybridCiphertext,
) -> Result<SymmetricKey, HybridKemError> {
    // 1. Classical X25519 ECDH
    let ss_classical = private_key
        .x25519
        .diffie_hellman(&ciphertext.x25519_ephemeral);

    // 2. Post-quantum ML-KEM-1024 decapsulation
    let ss_pqc = private_key
        .mlkem
        .decapsulate(&ciphertext.mlkem_ciphertext)
        .map_err(|e| HybridKemError::DecapsulationFailed(format!("{e:?}")))?;

    // 3. Hybrid KDF mixing with matching RFC 9180 HPKE transcript context binding
    let mut ikm = [0u8; 64];
    ikm[0..32].copy_from_slice(ss_classical.as_bytes());
    ikm[32..64].copy_from_slice(ss_pqc.as_slice());

    let recipient_public_key = private_key.public_key();
    let recipient_pk_bytes = recipient_public_key.to_bytes();
    let ct_bytes = ciphertext.to_bytes();
    let transcript_info = compute_transcript_info(&recipient_pk_bytes, &ct_bytes);

    let hk = Hkdf::<Sha3_256>::new(Some(HKDF_SALT), &ikm);
    let mut okm = [0u8; SYMMETRIC_KEY_SIZE];
    hk.expand(&transcript_info, &mut okm)
        .map_err(|e| HybridKemError::KdfFailed(format!("{e:?}")))?;

    // Zeroize intermediate secret buffers
    ikm.zeroize();

    let key = SymmetricKey::new(okm);
    okm.zeroize();

    Ok(key)
}
