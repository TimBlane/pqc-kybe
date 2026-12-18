use std::sync::Mutex;
use rand_core::OsRng;
use rust_lib_pqc_kybe::crypto::entropy::{EntropyError, EntropyPool, LockedSeed};
use rust_lib_pqc_kybe::crypto::hybrid_kem::{
    generate_keypair, hybrid_decapsulate, hybrid_encapsulate, HybridCiphertext, HybridPublicKey,
    HYBRID_CIPHERTEXT_SIZE, HYBRID_PUBKEY_SIZE,
};

/// Serializes integration tests sharing global `pqc_api::ENTROPY_SESSION`.
static API_ENTROPY_TEST_MUTEX: Mutex<()> = Mutex::new(());

#[test]
fn test_straight_line_low_entropy_penalty() {
    let mut pool = EntropyPool::new(256.0);

    // Simulate mechanical/robotic straight line at perfectly constant velocity
    // x advances by 10 every 10,000 microseconds, y = 100.0, gyro = 0
    let mut t = 1_000_000u64;
    for i in 0..100 {
        let x = (i * 10) as f64;
        let y = 100.0;
        t += 10_000;
        pool.push_event(x, y, t, 1.0, 0.0, 0.0, 0.0);
    }

    // 100 mechanical events must be heavily penalized
    let bits = pool.accumulated_bits();
    assert!(
        bits < 3.0,
        "Constant-velocity straight line was not penalized sufficiently: got {bits:.2} bits"
    );
    assert!(pool.progress() < 0.05);
}

#[test]
fn test_erratic_curve_high_entropy() {
    let mut pool = EntropyPool::new(256.0);

    // Simulate natural erratic human motion: curvature, speed changes, timestamp jitter
    let mut t = 1_000_000u64;
    let mut x = 200.0;
    let mut y = 200.0;

    for i in 0..100 {
        // Pseudo-chaotic trajectory
        let angle = (i as f64 * 0.47).sin() * 3.14;
        let step = 15.0 + (i as f64 * 0.31).cos() * 8.0;
        x += angle.cos() * step;
        y += angle.sin() * step;

        // Jittered timestamps
        let dt = 8000 + ((i * 17) % 7000);
        t += dt;

        pool.push_event(x, y, t, 0.8, 0.0, 0.0, 0.0);
    }

    let bits = pool.accumulated_bits();
    assert!(
        bits > 30.0,
        "Natural curved motion should yield significant entropy: got {bits:.2} bits"
    );
}

#[test]
fn test_desktop_adaptive_entropy_accumulates() {
    let mut pool = EntropyPool::new(50.0); // Target 50 bits for quick test

    let mut t = 2_000_000u64;
    let mut x = 100.0;
    let mut y = 100.0;

    // Desktop scenario: all gyro axes are strictly 0.0
    for i in 0..150 {
        let angle = (i as f64 * 0.35).sin() * 2.5;
        let step = 10.0 + (i as f64 * 0.2).cos() * 5.0;
        x += angle.cos() * step;
        y += angle.sin() * step;
        t += 9000 + ((i * 31) % 6000);

        pool.push_event(x, y, t, 1.0, 0.0, 0.0, 0.0);
    }

    assert!(
        pool.progress() >= 1.0,
        "Desktop mode without gyro failed to reach target: progress = {}",
        pool.progress()
    );
}

#[test]
fn test_visual_digest_behavior() {
    let mut pool = EntropyPool::new(256.0);

    let d0 = pool.visual_digest();
    let hex0 = pool.visual_digest_hex();
    assert_eq!(hex0.len(), 64);

    pool.push_event(10.0, 20.0, 1000, 1.0, 0.1, 0.2, 0.3);
    let d1 = pool.visual_digest();
    let hex1 = pool.visual_digest_hex();

    assert_ne!(d0, d1, "Visual digest must change after absorbing an event");
    assert_ne!(hex0, hex1);
}

#[test]
fn test_premature_finalize_fails() {
    let mut pool = EntropyPool::new(256.0);
    pool.push_event(1.0, 2.0, 100, 1.0, 0.0, 0.0, 0.0);

    let res = pool.finalize_seed();
    match res {
        Err(EntropyError::InsufficientEntropy { progress, .. }) => {
            assert!(progress < 1.0);
        }
        _ => panic!("Expected InsufficientEntropy error, got: {:?}", res.is_ok()),
    }
}

#[test]
fn test_successful_finalize_and_osrng_injection() {
    let mut pool1 = EntropyPool::new(10.0);
    let mut pool2 = EntropyPool::new(10.0);

    let mut t = 1000u64;
    for i in 0..60 {
        let a = (i as f64 * 0.5).sin();
        let step = 10.0;
        let x = a.cos() * step;
        let y = a.sin() * step;
        t += 8000 + ((i * 13) % 4000);

        pool1.push_event(x, y, t, 1.0, 0.0, 0.0, 0.0);
        pool2.push_event(x, y, t, 1.0, 0.0, 0.0, 0.0);
    }

    assert!(pool1.progress() >= 1.0);
    assert!(pool2.progress() >= 1.0);

    // Both pools received identical simulated physical events,
    // but finalize_seed MUST absorb 64 bytes of independent OsRng entropy.
    let seed1 = pool1.finalize_seed().expect("Finalize pool1 failed");
    let seed2 = pool2.finalize_seed().expect("Finalize pool2 failed");

    assert_ne!(
        seed1.as_bytes(),
        seed2.as_bytes(),
        "OsRng injection must ensure distinct seeds even for identical user inputs"
    );
    assert_ne!(seed1.mlkem_d(), [0u8; 32]);
    assert_ne!(seed1.mlkem_z(), [0u8; 32]);
    assert_ne!(seed1.x25519_seed(), [0u8; 32]);
}

#[test]
fn test_deterministic_hybrid_keypair_derivation() {
    let raw_seed = [0x5au8; 96];
    let seed = LockedSeed::new(raw_seed);

    let kp1 = generate_keypair(&seed);
    let kp2 = generate_keypair(&seed);

    assert_eq!(
        kp1.public.to_bytes(),
        kp2.public.to_bytes(),
        "Deterministic keypair generation must produce identical public keys"
    );
}

#[test]
fn test_hybrid_kem_encap_decap_roundtrip() {
    let raw_seed = [0x7cu8; 96];
    let seed = LockedSeed::new(raw_seed);
    let keypair = generate_keypair(&seed);

    let mut rng = OsRng;

    // Encapsulate to recipient's public key
    let (ciphertext, sender_key) =
        hybrid_encapsulate(&keypair.public, &mut rng).expect("Encapsulation failed");

    // Decapsulate with recipient's private key
    let recipient_key =
        hybrid_decapsulate(&keypair.private, &ciphertext).expect("Decapsulation failed");

    assert_eq!(
        sender_key.as_bytes(),
        recipient_key.as_bytes(),
        "Decapsulated symmetric key does not match encapsulated key!"
    );
    assert_ne!(
        sender_key.as_bytes(),
        &[0u8; 32],
        "Derived symmetric key must not be all zeros"
    );
}

#[test]
fn test_hybrid_public_key_serialization() {
    let raw_seed = [0x33u8; 96];
    let seed = LockedSeed::new(raw_seed);
    let keypair = generate_keypair(&seed);

    let pk_bytes = keypair.public.to_bytes();
    assert_eq!(pk_bytes.len(), HYBRID_PUBKEY_SIZE);

    let pk_restored =
        HybridPublicKey::from_bytes(&pk_bytes).expect("Failed to restore public key from bytes");

    let mut rng = OsRng;
    let (ct, sender_key) =
        hybrid_encapsulate(&pk_restored, &mut rng).expect("Encapsulate to restored pk failed");
    let recipient_key =
        hybrid_decapsulate(&keypair.private, &ct).expect("Decapsulate failed");

    assert_eq!(sender_key.as_bytes(), recipient_key.as_bytes());
}

#[test]
fn test_hybrid_ciphertext_serialization() {
    let raw_seed = [0x44u8; 96];
    let seed = LockedSeed::new(raw_seed);
    let keypair = generate_keypair(&seed);

    let mut rng = OsRng;
    let (ct, sender_key) =
        hybrid_encapsulate(&keypair.public, &mut rng).expect("Encapsulate failed");

    let ct_bytes = ct.to_bytes();
    assert_eq!(ct_bytes.len(), HYBRID_CIPHERTEXT_SIZE);

    let ct_restored =
        HybridCiphertext::from_bytes(&ct_bytes).expect("Failed to restore ciphertext from bytes");
    let recipient_key =
        hybrid_decapsulate(&keypair.private, &ct_restored).expect("Decapsulate failed");

    assert_eq!(sender_key.as_bytes(), recipient_key.as_bytes());
}

#[test]
fn test_tampered_classical_ciphertext_rejected() {
    let raw_seed = [0x55u8; 96];
    let seed = LockedSeed::new(raw_seed);
    let keypair = generate_keypair(&seed);

    let mut rng = OsRng;
    let (mut ct, sender_key) =
        hybrid_encapsulate(&keypair.public, &mut rng).expect("Encapsulate failed");

    // Tamper with ephemeral X25519 public key bytes
    let mut ct_bytes = ct.to_bytes();
    ct_bytes[5] ^= 0xff; // Flip bits in classical part
    ct = HybridCiphertext::from_bytes(&ct_bytes).expect("Deserialize tampered ct");

    let recipient_key =
        hybrid_decapsulate(&keypair.private, &ct).expect("Decapsulation executes");

    assert_ne!(
        sender_key.as_bytes(),
        recipient_key.as_bytes(),
        "Tampering with classical X25519 ciphertext must result in mismatched key"
    );
}

#[test]
fn test_tampered_mlkem_ciphertext_rejected() {
    let raw_seed = [0x66u8; 96];
    let seed = LockedSeed::new(raw_seed);
    let keypair = generate_keypair(&seed);

    let mut rng = OsRng;
    let (mut ct, sender_key) =
        hybrid_encapsulate(&keypair.public, &mut rng).expect("Encapsulate failed");

    // Tamper with ML-KEM-1024 ciphertext bytes (offset > 32)
    let mut ct_bytes = ct.to_bytes();
    ct_bytes[100] ^= 0xaa; // Flip bits in PQC part
    ct = HybridCiphertext::from_bytes(&ct_bytes).expect("Deserialize tampered ct");

    let recipient_key =
        hybrid_decapsulate(&keypair.private, &ct).expect("Decapsulation executes");

    assert_ne!(
        sender_key.as_bytes(),
        recipient_key.as_bytes(),
        "Tampering with post-quantum ML-KEM ciphertext must result in mismatched key"
    );
}

#[test]
fn test_wrong_private_key_fails() {
    let seed_a = LockedSeed::new([0xaa; 96]);
    let seed_b = LockedSeed::new([0xbb; 96]);

    let kp_a = generate_keypair(&seed_a);
    let kp_b = generate_keypair(&seed_b);

    let mut rng = OsRng;
    let (ct, sender_key) =
        hybrid_encapsulate(&kp_a.public, &mut rng).expect("Encapsulate failed");

    // Decapsulate with wrong private key
    let wrong_key = hybrid_decapsulate(&kp_b.private, &ct).expect("Decapsulation executes");

    assert_ne!(
        sender_key.as_bytes(),
        wrong_key.as_bytes(),
        "Decapsulation with wrong private key must NOT produce matching symmetric key"
    );
}

#[test]
fn test_hpke_transcript_context_binding_defense() {
    let raw_seed = [0x88u8; 96];
    let seed = LockedSeed::new(raw_seed);
    let keypair = generate_keypair(&seed);

    // Verify private_key.public_key() reconstructs the identical public key
    let reconstructed_pk = keypair.private.public_key();
    assert_eq!(
        keypair.public.to_bytes(),
        reconstructed_pk.to_bytes(),
        "Extracted public key from private key must be identical"
    );

    let mut rng = OsRng;
    let (ct, sender_key) =
        hybrid_encapsulate(&keypair.public, &mut rng).expect("Encapsulation succeeds");
    let recipient_key =
        hybrid_decapsulate(&keypair.private, &ct).expect("Decapsulation succeeds");

    assert_eq!(sender_key.as_bytes(), recipient_key.as_bytes());

    // Verify ciphertext tampering alters transcript binding
    let mut tampered_ct_bytes = ct.to_bytes();
    tampered_ct_bytes[0] ^= 0x01; // flip 1 bit in ephemeral public key
    let tampered_ct = HybridCiphertext::from_bytes(&tampered_ct_bytes).unwrap();
    let tampered_recipient_key = hybrid_decapsulate(&keypair.private, &tampered_ct).unwrap();
    assert_ne!(
        sender_key.as_bytes(),
        tampered_recipient_key.as_bytes(),
        "1-bit ciphertext perturbation must alter derived symmetric key via transcript binding"
    );
}


// =========================================================================
// Container & FFI Integration Tests (Phase 2)
// =========================================================================

use rust_lib_pqc_kybe::crypto::container::{
    decrypt_bytes, decrypt_stream, encrypt_bytes, encrypt_stream, export_keystore, import_keystore,
    ContainerError, CONTAINER_HEADER_SIZE,
};
use rust_lib_pqc_kybe::api::pqc_api;

#[test]
fn test_keystore_envelope_roundtrip_and_zeroization() {
    let raw_seed = [0x77u8; 96];
    let seed = LockedSeed::new(raw_seed);
    let keypair = generate_keypair(&seed);

    let mut password = b"SuperSecretPassphrase2026!".to_vec();
    let envelope = export_keystore(&seed, &keypair, &mut password).expect("Keystore export succeeds");

    // Password must be zeroized in place
    assert!(password.iter().all(|&b| b == 0), "Password buffer must be zeroized");

    // Re-import with correct password
    let mut unlock_pw = b"SuperSecretPassphrase2026!".to_vec();
    let restored_kp = import_keystore(&envelope, &mut unlock_pw).expect("Keystore import succeeds");
    assert!(unlock_pw.iter().all(|&b| b == 0), "Unlock password buffer must be zeroized");

    assert_eq!(
        keypair.public.to_bytes(),
        restored_kp.public.to_bytes(),
        "Restored public key must match original"
    );
}

#[test]
fn test_keystore_wrong_password_rejected() {
    let seed = LockedSeed::new([0x88u8; 96]);
    let keypair = generate_keypair(&seed);

    let mut password = b"CorrectPassword123".to_vec();
    let envelope = export_keystore(&seed, &keypair, &mut password).expect("Export succeeds");

    let mut wrong_pw = b"WrongPassword456".to_vec();
    let res = import_keystore(&envelope, &mut wrong_pw);
    match res {
        Err(err) => assert_eq!(err, ContainerError::InvalidPassword),
        Ok(_) => panic!("Wrong password must fail"),
    }
    assert!(wrong_pw.iter().all(|&b| b == 0), "Wrong password buffer must still be zeroized");
}

#[test]
fn test_container_bytes_roundtrip() {
    let seed = LockedSeed::new([0x99u8; 96]);
    let keypair = generate_keypair(&seed);

    let plaintext = b"Post-quantum confidential message: The quick brown fox jumps over the lazy dog.".to_vec();
    let ciphertext = encrypt_bytes(&keypair.public, &plaintext).expect("Encryption succeeds");

    // Ciphertext must be larger than header
    assert!(ciphertext.len() > CONTAINER_HEADER_SIZE);

    let decrypted = decrypt_bytes(&keypair.private, &ciphertext).expect("Decryption succeeds");
    assert_eq!(decrypted, plaintext);
}

#[test]
fn test_container_empty_bytes_roundtrip() {
    let seed = LockedSeed::new([0x33u8; 96]);
    let keypair = generate_keypair(&seed);

    let plaintext = Vec::<u8>::new();
    let ciphertext = encrypt_bytes(&keypair.public, &plaintext).expect("Encryption of empty data succeeds");

    let decrypted = decrypt_bytes(&keypair.private, &ciphertext).expect("Decryption of empty data succeeds");
    assert_eq!(decrypted, plaintext);
}

#[test]
fn test_container_multi_chunk_stream_roundtrip() {
    let seed = LockedSeed::new([0x44u8; 96]);
    let keypair = generate_keypair(&seed);

    // Create a 150 KB test payload that spans 3 chunks (64KB + 64KB + 22KB)
    let mut large_payload = vec![0u8; 150 * 1024];
    for (i, byte) in large_payload.iter_mut().enumerate() {
        *byte = (i % 251) as u8;
    }

    let mut encrypted = Vec::new();
    encrypt_stream(&keypair.public, &large_payload[..], &mut encrypted).expect("Stream encryption succeeds");

    let mut decrypted = Vec::new();
    decrypt_stream(&keypair.private, &encrypted[..], &mut decrypted).expect("Stream decryption succeeds");

    assert_eq!(decrypted, large_payload);
}

#[test]
fn test_container_tampered_chunk_fails() {
    let seed = LockedSeed::new([0x55u8; 96]);
    let keypair = generate_keypair(&seed);

    let payload = vec![0x42u8; 1000];
    let mut ciphertext = encrypt_bytes(&keypair.public, &payload).expect("Encryption succeeds");

    // Tamper with chunk payload (after the 1632-byte header)
    let tamper_idx = CONTAINER_HEADER_SIZE + 50;
    ciphertext[tamper_idx] ^= 0x5a;

    let res = decrypt_bytes(&keypair.private, &ciphertext);
    assert_eq!(res, Err(ContainerError::AuthenticationFailed));
}

#[test]
fn test_container_truncation_attack_fails() {
    let seed = LockedSeed::new([0x66u8; 96]);
    let keypair = generate_keypair(&seed);

    // Multi-chunk payload (130 KB -> 2 full chunks + 1 final chunk)
    let payload = vec![0x11u8; 130 * 1024];
    let mut encrypted = Vec::new();
    encrypt_stream(&keypair.public, &payload[..], &mut encrypted).expect("Stream encrypt");

    // Truncate the final chunk completely (dropping the last 5000 bytes)
    let truncated = &encrypted[..encrypted.len() - 5000];
    let mut decrypted = Vec::new();
    let res = decrypt_stream(&keypair.private, truncated, &mut decrypted);
    assert!(res.is_err(), "Truncated stream must be rejected by AEAD validation");
}

#[test]
fn test_container_header_stealth_blindness() {
    let seed = LockedSeed::new([0x77u8; 96]);
    let keypair = generate_keypair(&seed);

    let payload = b"Hello, post-quantum world!".to_vec();
    let ct = encrypt_bytes(&keypair.public, &payload).expect("Encrypt");

    // Verify header length
    assert!(ct.len() >= CONTAINER_HEADER_SIZE);
    let header = &ct[..CONTAINER_HEADER_SIZE];

    // Check no identifiable plain text magic headers
    let magic_signatures: [&[u8]; 8] = [
        b"PQCV", b"KYBE", b"VERA", b"SALT", b"PKCS", b"OPEN", b"HEAD", b"\x7fELF",
    ];
    for sig in &magic_signatures {
        assert!(
            !header.windows(sig.len()).any(|w| w == *sig),
            "Stealth header must NOT contain plain magic bytes"
        );
    }

    // Shannon entropy check: 1632 bytes of blinded ciphertext should exhibit high entropy (~7.9+ bits/byte)
    let mut freq = [0usize; 256];
    for &b in header {
        freq[b as usize] += 1;
    }
    let len = header.len() as f64;
    let mut ent = 0.0;
    for &count in &freq {
        if count > 0 {
            let p = count as f64 / len;
            ent -= p * p.log2();
        }
    }
    assert!(
        ent > 7.85,
        "Blinded header entropy is too low ({ent:.4} bits/byte), expected > 7.85 for pseudorandom noise"
    );
}

#[test]
fn test_api_full_workflow() {
    let _api_lock = API_ENTROPY_TEST_MUTEX.lock().unwrap_or_else(|e| e.into_inner());
    let temp_dir = std::env::temp_dir().join(format!(
        "pqc_test_{}",
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    let _ = std::fs::create_dir_all(&temp_dir);
    let keystore_path = temp_dir.join("test_identity.kybe").to_str().unwrap().to_string();
    let plain_path = temp_dir.join("sample.txt").to_str().unwrap().to_string();
    let enc_path = temp_dir.join("sample.txt.dat").to_str().unwrap().to_string();
    let dec_path = temp_dir.join("sample_dec.txt").to_str().unwrap().to_string();

    // 1. Initialize entropy session
    pqc_api::init_entropy_session().expect("Init entropy");

    // 2. Feed physical events until full
    let mut t = 1_000_000u64;
    let mut x = 100.0;
    let mut y = 100.0;
    let mut status = pqc_api::get_entropy_status().expect("Get status");
    let mut i = 0;
    while !status.is_ready && i < 2000 {
        let angle = (i as f64 * 0.47).sin() * 3.14;
        let step = 15.0 + (i as f64 * 0.31).cos() * 8.0;
        x += angle.cos() * step;
        y += angle.sin() * step;
        t += 8000 + ((i * 17) % 7000);
        status = pqc_api::push_physical_event(x, y, t, 0.8, 0.02, -0.01, 0.03).expect("Push event");
        i += 1;
    }
    assert!(status.is_ready, "Entropy pool must reach 100%");
    assert_eq!(status.visual_digest_hex.len(), 64);

    // 3. Generate and save identity (Scheme A: password only)
    let password = b"MyStrongPassword123!".to_vec();
    let pk_info = pqc_api::generate_and_save_identity(password.clone(), None, keystore_path.clone())
        .expect("Generate and save identity");

    assert_eq!(pk_info.public_key_bytes.len(), 1600);
    assert_eq!(pk_info.fingerprint_hex.len(), 64);

    // Verify keystore file was created
    assert!(std::path::Path::new(&keystore_path).exists());

    // 4. Load public key from keystore
    let loaded_pk =
        pqc_api::load_public_key_from_keystore(keystore_path.clone(), password.clone(), None)
            .expect("Load keystore");
    assert_eq!(loaded_pk.public_key_bytes, pk_info.public_key_bytes);
    assert_eq!(loaded_pk.fingerprint_hex, pk_info.fingerprint_hex);

    // 5. Test File encryption and decryption
    let secret_file_content = b"High security document with post-quantum confidentiality.".to_vec();
    std::fs::write(&plain_path, &secret_file_content).expect("Write plain file");

    pqc_api::encrypt_file(
        pk_info.public_key_bytes.clone(),
        plain_path.clone(),
        enc_path.clone(),
    )
    .expect("Encrypt file");

    assert!(std::path::Path::new(&enc_path).exists());

    pqc_api::decrypt_file(
        keystore_path.clone(),
        password.clone(),
        None,
        enc_path.clone(),
        dec_path.clone(),
    )
    .expect("Decrypt file");

    let restored_file_content = std::fs::read(&dec_path).expect("Read decrypted file");
    assert_eq!(restored_file_content, secret_file_content);

    // Cleanup
    let _ = std::fs::remove_dir_all(&temp_dir);
}

#[test]
fn test_keyfile_generation_strict_validation_and_zeroization() {
    use rust_lib_pqc_kybe::api::pqc_api;
    use rust_lib_pqc_kybe::crypto::container::{prepare_keystore_secret, ContainerError, KEYFILE_SIZE};

    let temp_dir = std::env::temp_dir().join(format!(
        "pqc_keyfile_val_{}",
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    let _ = std::fs::create_dir_all(&temp_dir);

    // 1. Only .key extension is allowed when generating a keyfile
    let non_key_gen = temp_dir.join("not_a_key.txt");
    assert!(pqc_api::generate_keyfile(non_key_gen.to_str().unwrap().to_string()).is_err());
    assert!(!non_key_gen.exists());

    // 2. Valid keyfile generates exactly 32 bytes
    let valid_key = temp_dir.join("master.key");
    pqc_api::generate_keyfile(valid_key.to_str().unwrap().to_string())
        .expect("Generate 32-byte .key");
    assert_eq!(std::fs::metadata(&valid_key).unwrap().len(), KEYFILE_SIZE as u64);

    // 3. Reject non-.key file even if it has 32 bytes
    let disguised = temp_dir.join("photo.jpg");
    std::fs::write(&disguised, [0xAAu8; KEYFILE_SIZE]).unwrap();
    let mut pw = b"123456".to_vec();
    let err = prepare_keystore_secret(&mut pw, Some(disguised.to_str().unwrap())).unwrap_err();
    assert!(matches!(err, ContainerError::InvalidKeyfile(_)));
    assert!(pw.is_empty(), "Password must be zeroized & cleared on error");

    // 4. Reject 0-byte, 31-byte, and 33-byte .key files
    for bad_len in [0usize, 31, 33] {
        let bad_key = temp_dir.join(format!("bad_{bad_len}.key"));
        std::fs::write(&bad_key, vec![0xBBu8; bad_len]).unwrap();
        let mut pw2 = b"secret".to_vec();
        let res = prepare_keystore_secret(&mut pw2, Some(bad_key.to_str().unwrap()));
        assert!(matches!(res, Err(ContainerError::InvalidKeyfile(_))));
        assert!(pw2.is_empty(), "Password must be zeroized & cleared on bad size");
    }

    // 5. Success binds deterministically via domain separation & zeroizes raw password
    let mut pw_a = b"secret".to_vec();
    let mut pw_b = b"secret".to_vec();
    let derived_a = prepare_keystore_secret(&mut pw_a, Some(valid_key.to_str().unwrap())).unwrap();
    let derived_b = prepare_keystore_secret(&mut pw_b, Some(valid_key.to_str().unwrap())).unwrap();
    assert_eq!(derived_a, derived_b);
    assert_eq!(derived_a.len(), 32);
    assert!(pw_a.is_empty());

    let _ = std::fs::remove_dir_all(&temp_dir);
}

#[test]
fn test_keyfile_workflow_multi_keystore_and_entropy_preservation() {
    use rust_lib_pqc_kybe::api::pqc_api;

    let _api_lock = API_ENTROPY_TEST_MUTEX.lock().unwrap_or_else(|e| e.into_inner());
    let temp_dir = std::env::temp_dir().join(format!(
        "pqc_keyfile_wf_{}",
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    let _ = std::fs::create_dir_all(&temp_dir);

    let keyfile_path = temp_dir.join("shared.key").to_str().unwrap().to_string();
    let wrong_keyfile_path = temp_dir.join("other.key").to_str().unwrap().to_string();
    let bad_ext_path = temp_dir.join("fake.txt").to_str().unwrap().to_string();
    let vault_a = temp_dir.join("vault_a.kybe").to_str().unwrap().to_string();
    let vault_b = temp_dir.join("vault_b.kybe").to_str().unwrap().to_string();

    pqc_api::generate_keyfile(keyfile_path.clone()).expect("Create shared.key");
    pqc_api::generate_keyfile(wrong_keyfile_path.clone()).expect("Create other.key");
    std::fs::write(&bad_ext_path, [0x55u8; 32]).unwrap();

    // Helper closure to saturate entropy pool
    let saturate_pool = || {
        pqc_api::init_entropy_session().expect("Init entropy");
        let mut t = 1_000_000u64;
        let mut x = 100.0;
        let mut y = 100.0;
        let mut status = pqc_api::get_entropy_status().expect("Get status");
        let mut i = 0;
        while !status.is_ready && i < 2000 {
            let angle = (i as f64 * 0.47).sin() * 3.14;
            let step = 15.0 + (i as f64 * 0.31).cos() * 8.0;
            x += angle.cos() * step;
            y += angle.sin() * step;
            t += 8000 + ((i * 17) % 7000);
            status = pqc_api::push_physical_event(x, y, t, 0.8, 0.02, -0.01, 0.03).expect("Push");
            i += 1;
        }
        assert!(status.is_ready);
    };

    saturate_pool();
    let pw = b"123456".to_vec();

    // Calling generate_and_save_identity with invalid keyfile MUST fail BEFORE consuming entropy
    let err = pqc_api::generate_and_save_identity(pw.clone(), Some(bad_ext_path), vault_a.clone());
    assert!(err.is_err());

    // Immediately retrying with valid .key succeeds without re-collecting entropy
    let pk_a = pqc_api::generate_and_save_identity(pw.clone(), Some(keyfile_path.clone()), vault_a.clone())
        .expect("Forge vault_a with shared.key");

    // Same keyfile can forge a second independent keystore
    saturate_pool();
    let pk_b = pqc_api::generate_and_save_identity(pw.clone(), Some(keyfile_path.clone()), vault_b.clone())
        .expect("Forge vault_b with shared.key");
    assert_ne!(pk_a.fingerprint_hex, pk_b.fingerprint_hex);

    // Unlock and decrypt with correct keyfile succeeds; without keyfile or wrong keyfile fails
    let ct_a = pqc_api::encrypt_bytes(pk_a.public_key_bytes, b"vault-a-secret".to_vec()).unwrap();
    let pt_a = pqc_api::decrypt_bytes(vault_a.clone(), pw.clone(), Some(keyfile_path.clone()), ct_a.clone())
        .expect("Decrypt vault_a with shared.key");
    assert_eq!(pt_a, b"vault-a-secret");

    assert!(pqc_api::decrypt_bytes(vault_a.clone(), pw.clone(), None, ct_a.clone()).is_err());
    assert!(pqc_api::decrypt_bytes(vault_a, pw.clone(), Some(wrong_keyfile_path), ct_a).is_err());
    assert!(pqc_api::load_public_key_from_keystore(vault_b, pw, Some(keyfile_path)).is_ok());

    let _ = std::fs::remove_dir_all(&temp_dir);
}

#[test]
fn test_high_refresh_and_polling_rates_do_not_inflate_entropy() {
    fn simulate_4s_curve(hz: u64) -> (f64, [u8; 32], usize) {
        let mut pool = EntropyPool::with_default_target();
        let total_us: u64 = 4_000_000;
        let base_dt = 1_000_000 / hz;
        let mut t = 1_000_000u64;
        let mut i = 0u64;

        while (t - 1_000_000) < total_us {
            let phase = ((t - 1_000_000) as f64) / 1_000_000.0;
            // Smooth human-like Lissajous / figure-8 motion across ~200px canvas
            let x = 180.0 + 110.0 * (phase * 4.3).sin() + 30.0 * (phase * 9.7).cos();
            let y = 180.0 + 95.0 * (phase * 5.9).cos() + 25.0 * (phase * 11.3).sin();
            let jitter = ((i * 7919) % 500) as u64;
            t += base_dt + jitter;
            pool.push_event(x, y, t, 0.8, 0.0, 0.0, 0.0);
            i += 1;
        }
        (pool.accumulated_bits(), pool.visual_digest(), pool.total_events())
    }

    let (bits_60, digest_60, count_60) = simulate_4s_curve(60);
    let (bits_120, digest_120, count_120) = simulate_4s_curve(120);
    let (bits_240, _, _) = simulate_4s_curve(240);
    let (bits_1000, digest_1000, count_1000) = simulate_4s_curve(1000);

    // Rate ceiling & smooth usability floor: 4s smooth curve stays in ~110..230 bits (~28..56 bits/s)
    assert!(bits_60 <= 230.0 && bits_60 >= 110.0, "60Hz bits out of range: {bits_60:.2}");
    assert!(bits_120 <= 230.0 && bits_120 >= 110.0, "120Hz bits out of range: {bits_120:.2}");
    assert!(bits_240 <= 230.0 && bits_240 >= 110.0, "240Hz bits out of range: {bits_240:.2}");
    assert!(bits_1000 <= 230.0 && bits_1000 >= 110.0, "1000Hz bits out of range: {bits_1000:.2}");

    // High refresh rates must NOT complete 512 bits in 4 seconds or inflate >35% over 60Hz
    assert!(bits_120 < 512.0 && bits_240 < 512.0 && bits_1000 < 512.0);
    let ratio_1000_vs_60 = bits_1000 / bits_60;
    assert!(
        ratio_1000_vs_60 < 1.35 && ratio_1000_vs_60 > 0.70,
        "1000Hz vs 60Hz divergence too large: 60Hz={bits_60:.2}, 1000Hz={bits_1000:.2} (ratio={ratio_1000_vs_60:.2})"
    );

    // Raw events are still absorbed into the Shake256 sponge at full rate
    assert!(count_1000 > count_120 && count_120 > count_60);
    assert_ne!(digest_60, digest_120);
    assert_ne!(digest_120, digest_1000);
}

#[test]
fn test_subpixel_jitter_at_high_refresh_does_not_bypass_gate() {
    let mut pool = EntropyPool::with_default_target();
    let mut t = 1_000_000u64;
    // Simulate 240Hz tiny 1px straight-ish pixel jitter over 3 seconds
    for i in 0..720 {
        t += 4_166;
        let x = 100.0 + (i % 3) as f64;
        let y = 100.0 + ((i + 1) % 3) as f64;
        pool.push_event(x, y, t, 1.0, 0.0, 0.0, 0.0);
    }
    assert!(
        pool.accumulated_bits() < 2.0,
        "Sub-4px high-refresh quantization jitter should yield < 2 bits, got {:.2}",
        pool.accumulated_bits()
    );
}

#[test]
fn test_decrypt_file_leaves_no_partial_plaintext_on_tampered_chunk() {
    use rust_lib_pqc_kybe::api::pqc_api;

    let _api_lock = API_ENTROPY_TEST_MUTEX.lock().unwrap_or_else(|e| e.into_inner());
    let temp_dir = std::env::temp_dir().join(format!(
        "pqc_atomic_decrypt_test_{}",
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    std::fs::create_dir_all(&temp_dir).unwrap();

    let keystore_path = temp_dir.join("id.kybe").to_str().unwrap().to_string();
    let plain_path = temp_dir.join("large.bin").to_str().unwrap().to_string();
    let enc_path = temp_dir.join("large.bin.dat").to_str().unwrap().to_string();
    let fresh_out_path = temp_dir.join("restored.bin").to_str().unwrap().to_string();
    let existing_out_path = temp_dir.join("existing.bin").to_str().unwrap().to_string();

    pqc_api::init_entropy_session().expect("Init entropy");
    let mut t = 1_000_000u64;
    let mut x = 100.0;
    let mut y = 100.0;
    let mut status = pqc_api::get_entropy_status().expect("Get status");
    let mut i = 0u64;
    while !status.is_ready && i < 2000 {
        let angle = (i as f64 * 0.47).sin() * 3.14;
        let step = 15.0 + (i as f64 * 0.31).cos() * 8.0;
        x += angle.cos() * step;
        y += angle.sin() * step;
        t += 22_000 + ((i * 17) % 7000);
        status = pqc_api::push_physical_event(x, y, t, 0.8, 0.02, -0.01, 0.03).expect("Push");
        i += 1;
    }
    assert!(status.is_ready);

    let pw = b"AtomicDecryptPassword123!".to_vec();
    let pk_info = pqc_api::generate_and_save_identity(pw.clone(), None, keystore_path.clone())
        .expect("Generate keystore");

    // 150 KiB plaintext -> 3 chunks (header + 2 full chunks + final chunk)
    let payload: Vec<u8> = (0..(150 * 1024)).map(|k| (k % 251) as u8).collect();
    std::fs::write(&plain_path, &payload).unwrap();
    pqc_api::encrypt_file(pk_info.public_key_bytes, plain_path, enc_path.clone())
        .expect("Encrypt multi-chunk file");

    // Tamper inside the 2nd chunk (past header 1632B + first wire chunk 65552B)
    let mut raw_ct = std::fs::read(&enc_path).unwrap();
    let tamper_idx = 1632 + 65552 + 128;
    raw_ct[tamper_idx] ^= 0xFF;
    std::fs::write(&enc_path, &raw_ct).unwrap();

    // Case 1: Fresh destination must NOT exist after failed decrypt_file
    let res_fresh = pqc_api::decrypt_file(
        keystore_path.clone(),
        pw.clone(),
        None,
        enc_path.clone(),
        fresh_out_path.clone(),
    );
    assert!(res_fresh.is_err());
    assert!(!std::path::Path::new(&fresh_out_path).exists());

    // Case 2: Existing destination must remain untouched after failed decrypt_file
    std::fs::write(&existing_out_path, b"ORIGINAL_SAFE_CONTENT").unwrap();
    let res_existing = pqc_api::decrypt_file(
        keystore_path,
        pw,
        None,
        enc_path,
        existing_out_path.clone(),
    );
    assert!(res_existing.is_err());
    assert_eq!(std::fs::read(&existing_out_path).unwrap(), b"ORIGINAL_SAFE_CONTENT");

    // Ensure no leaked .pqc_tmp_ files remain in temp_dir
    for entry in std::fs::read_dir(&temp_dir).unwrap() {
        let name = entry.unwrap().file_name().to_string_lossy().to_string();
        assert!(!name.contains(".pqc_tmp_"), "Temporary file leaked: {name}");
    }

    let _ = std::fs::remove_dir_all(&temp_dir);
}

#[test]
fn test_fips203_encapsulation_key_modulus_check() {
    use rust_lib_pqc_kybe::crypto::hybrid_kem::{
        HybridKemError, MLKEM1024_EK_T_SIZE, MLKEM_Q, X25519_PUBKEY_SIZE,
    };

    let seed = LockedSeed::new([0x24u8; 96]);
    let base_pk = generate_keypair(&seed).public.to_bytes();

    // 1. Canonical boundary c0 = q - 1 (3328 = 0xD00), c1 = q - 1 (3328 = 0xD00) must succeed,
    // and arbitrary 0xFF bytes in rho (after byte offset 32 + 1536) must be accepted.
    let mut valid_boundary_pk = base_pk;
    valid_boundary_pk[X25519_PUBKEY_SIZE] = 0x00;
    valid_boundary_pk[X25519_PUBKEY_SIZE + 1] = 0x0D;
    valid_boundary_pk[X25519_PUBKEY_SIZE + 2] = 0xD0;
    for b in &mut valid_boundary_pk[X25519_PUBKEY_SIZE + MLKEM1024_EK_T_SIZE..] {
        *b = 0xFF;
    }
    assert!(
        HybridPublicKey::from_bytes(&valid_boundary_pk).is_ok(),
        "Canonical q - 1 coefficients and unrestricted rho bytes must be accepted"
    );

    // 2. Non-canonical even coefficient c0 = q (3329 = 0xD01) at start of t_hat must fail.
    let mut bad_even_pk = base_pk;
    bad_even_pk[X25519_PUBKEY_SIZE] = 0x01;
    bad_even_pk[X25519_PUBKEY_SIZE + 1] = 0x0D;
    bad_even_pk[X25519_PUBKEY_SIZE + 2] = 0x00;
    assert!(matches!(
        HybridPublicKey::from_bytes(&bad_even_pk),
        Err(HybridKemError::InvalidKeyData(_))
    ));
    assert!(
        pqc_api::encrypt_bytes(bad_even_pk.to_vec(), b"hello".to_vec()).is_err(),
        "encrypt_bytes must reject non-canonical encapsulation key"
    );

    // 3. Non-canonical odd coefficient c1 = q (3329 = 0xD01) at final t_hat triplet (offset 1533..1536) must fail.
    let mut bad_odd_pk = base_pk;
    let tail = X25519_PUBKEY_SIZE + MLKEM1024_EK_T_SIZE - 3;
    bad_odd_pk[tail] = 0x00;
    bad_odd_pk[tail + 1] = 0x10;
    bad_odd_pk[tail + 2] = 0xD0;
    assert_eq!(MLKEM_Q, 3329);
    assert!(matches!(
        HybridPublicKey::from_bytes(&bad_odd_pk),
        Err(HybridKemError::InvalidKeyData(_))
    ));
}
