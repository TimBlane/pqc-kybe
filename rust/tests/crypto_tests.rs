use rand_core::OsRng;
use rust_lib_pqc_kybe::crypto::entropy::{EntropyError, EntropyPool, LockedSeed};
use rust_lib_pqc_kybe::crypto::hybrid_kem::{
    generate_keypair, hybrid_decapsulate, hybrid_encapsulate, HybridCiphertext, HybridPublicKey,
    HYBRID_CIPHERTEXT_SIZE, HYBRID_PUBKEY_SIZE,
};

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

    // 3. Generate and save identity
    let password = b"MyStrongPassword123!".to_vec();
    let pk_info = pqc_api::generate_and_save_identity(password.clone(), keystore_path.clone())
        .expect("Generate and save identity");

    assert_eq!(pk_info.public_key_bytes.len(), 1600);
    assert_eq!(pk_info.fingerprint_hex.len(), 64);

    // Verify keystore file was created
    assert!(std::path::Path::new(&keystore_path).exists());

    // 4. Load public key from keystore
    let loaded_pk = pqc_api::load_public_key_from_keystore(keystore_path.clone(), password.clone())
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
        enc_path.clone(),
        dec_path.clone(),
    )
    .expect("Decrypt file");

    let restored_file_content = std::fs::read(&dec_path).expect("Read decrypted file");
    assert_eq!(restored_file_content, secret_file_content);

    // Cleanup
    let _ = std::fs::remove_dir_all(&temp_dir);
}
