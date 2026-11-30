use rand_core::{OsRng, RngCore};
use sha3::digest::{ExtendableOutput, Update, XofReader};
use sha3::Shake256;
use zeroize::Zeroize;

/// Error types related to physical entropy collection and seed finalization.
#[derive(Debug, Clone, PartialEq)]
pub enum EntropyError {
    /// Attempted to finalize before reaching the required min-entropy threshold.
    InsufficientEntropy {
        current_bits: f64,
        required_bits: f64,
        progress: f64,
    },
    /// Internal RNG or hashing error.
    InternalError(String),
}

impl std::fmt::Display for EntropyError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Self::InsufficientEntropy {
                current_bits,
                required_bits,
                progress,
            } => {
                write!(
                    f,
                    "Insufficient entropy: {current_bits:.2}/{required_bits:.2} bits ({:.1}%)",
                    progress * 100.0
                )
            }
            Self::InternalError(msg) => write!(f, "Entropy error: {msg}"),
        }
    }
}

impl std::error::Error for EntropyError {}

/// Secure seed buffer holding 96 bytes:
/// - 64 bytes for ML-KEM-1024 (d: 32 bytes, z: 32 bytes)
/// - 32 bytes for X25519 secret key
///
/// Protected in RAM via `libc::mlock` on Unix or `VirtualLock` on Windows
/// (with soft fallback on OS rlimit/quota errors) and deterministically zeroed on Drop.
pub struct LockedSeed {
    seed: Box<[u8; 96]>,
    is_mlocked: bool,
}

#[cfg(windows)]
extern "system" {
    fn VirtualLock(lpAddress: *const core::ffi::c_void, dwSize: usize) -> i32;
    fn VirtualUnlock(lpAddress: *const core::ffi::c_void, dwSize: usize) -> i32;
}

unsafe fn lock_memory(ptr: *const u8, len: usize) -> bool {
    #[cfg(unix)]
    {
        unsafe { libc::mlock(ptr as *const libc::c_void, len) == 0 }
    }
    #[cfg(windows)]
    {
        unsafe { VirtualLock(ptr as *const core::ffi::c_void, len) != 0 }
    }
    #[cfg(not(any(unix, windows)))]
    {
        let _ = (ptr, len);
        false
    }
}

unsafe fn unlock_memory(ptr: *const u8, len: usize) {
    #[cfg(unix)]
    {
        unsafe {
            libc::munlock(ptr as *const libc::c_void, len);
        }
    }
    #[cfg(windows)]
    {
        unsafe {
            VirtualUnlock(ptr as *const core::ffi::c_void, len);
        }
    }
    #[cfg(not(any(unix, windows)))]
    {
        let _ = (ptr, len);
    }
}

impl LockedSeed {
    /// Creates a new `LockedSeed` and attempts to lock the heap memory page in RAM.
    pub fn new(mut bytes: [u8; 96]) -> Self {
        let seed = Box::new(bytes);
        bytes.zeroize();

        let is_mlocked = unsafe { lock_memory(seed.as_ptr(), seed.len()) };

        Self { seed, is_mlocked }
    }

    /// 32-byte seed `d` for ML-KEM-1024 deterministic keygen.
    pub fn mlkem_d(&self) -> [u8; 32] {
        let mut d = [0u8; 32];
        d.copy_from_slice(&self.seed[0..32]);
        d
    }

    /// 32-byte seed `z` for ML-KEM-1024 deterministic keygen.
    pub fn mlkem_z(&self) -> [u8; 32] {
        let mut z = [0u8; 32];
        z.copy_from_slice(&self.seed[32..64]);
        z
    }

    /// 32-byte seed for X25519 secret key derivation.
    pub fn x25519_seed(&self) -> [u8; 32] {
        let mut x = [0u8; 32];
        x.copy_from_slice(&self.seed[64..96]);
        x
    }

    /// Returns whether the buffer was successfully locked in RAM with mlock.
    pub fn is_mlocked(&self) -> bool {
        self.is_mlocked
    }

    /// Raw slice view of the 96-byte seed buffer.
    pub fn as_bytes(&self) -> &[u8; 96] {
        &self.seed
    }
}

impl Drop for LockedSeed {
    fn drop(&mut self) {
        self.seed.zeroize();
        if self.is_mlocked {
            unsafe {
                unlock_memory(self.seed.as_ptr(), self.seed.len());
            }
        }
    }
}

/// Raw physical event sample recorded from pointer / touch / gyroscope.
#[derive(Clone, Copy, Debug)]
pub struct PhysicalEvent {
    pub x: f64,
    pub y: f64,
    pub timestamp_us: u64,
    pub pressure: f64,
    pub gyro_x: f64,
    pub gyro_y: f64,
    pub gyro_z: f64,
}

/// Continuous physical entropy mixing pool backed by Shake256 sponge.
pub struct EntropyPool {
    sponge: Shake256,
    accumulated_entropy_bits: f64,
    target_entropy_bits: f64,
    total_events: usize,
    last_event: Option<PhysicalEvent>,
    last_velocity: Option<(f64, f64, f64)>, // (vx, vy, speed)
    last_dt_us: Option<u64>,
}

impl EntropyPool {
    /// Creates a new EntropyPool with the specified min-entropy bit threshold (default 512.0).
    pub fn new(target_entropy_bits: f64) -> Self {
        Self {
            sponge: Shake256::default(),
            accumulated_entropy_bits: 0.0,
            target_entropy_bits: if target_entropy_bits > 0.0 {
                target_entropy_bits
            } else {
                512.0
            },
            total_events: 0,
            last_event: None,
            last_velocity: None,
            last_dt_us: None,
        }
    }

    /// Creates a default EntropyPool targeting 512 bits of min-entropy.
    pub fn with_default_target() -> Self {
        Self::new(512.0)
    }

    /// Absorbs a physical interaction event, estimates min-entropy increment based on
    /// 1st and 2nd order differences, updates the sponge state, and returns the entropy increment.
    pub fn push_event(
        &mut self,
        x: f64,
        y: f64,
        timestamp_us: u64,
        pressure: f64,
        gyro_x: f64,
        gyro_y: f64,
        gyro_z: f64,
    ) -> f64 {
        let event = PhysicalEvent {
            x,
            y,
            timestamp_us,
            pressure,
            gyro_x,
            gyro_y,
            gyro_z,
        };

        // 1. Continuously absorb the raw 56-byte physical event into the Shake256 sponge
        let mut raw_bytes = [0u8; 56];
        raw_bytes[0..8].copy_from_slice(&x.to_le_bytes());
        raw_bytes[8..16].copy_from_slice(&y.to_le_bytes());
        raw_bytes[16..24].copy_from_slice(&timestamp_us.to_le_bytes());
        raw_bytes[24..32].copy_from_slice(&pressure.to_le_bytes());
        raw_bytes[32..40].copy_from_slice(&gyro_x.to_le_bytes());
        raw_bytes[40..48].copy_from_slice(&gyro_y.to_le_bytes());
        raw_bytes[48..56].copy_from_slice(&gyro_z.to_le_bytes());
        self.sponge.update(&raw_bytes);

        self.total_events += 1;

        // 2. Differential min-entropy estimation
        let entropy_inc = self.estimate_entropy_increment(&event);
        self.accumulated_entropy_bits = (self.accumulated_entropy_bits + entropy_inc)
            .min(self.target_entropy_bits * 4.0);
        entropy_inc
    }

    /// Internal min-entropy increment estimator based on 1st & 2nd order motion and timing differences.
    fn estimate_entropy_increment(&mut self, event: &PhysicalEvent) -> f64 {
        let prev = match self.last_event {
            Some(p) => p,
            None => {
                // First event provides base arrival noise
                self.last_event = Some(*event);
                return 0.1;
            }
        };

        let dt_us = event.timestamp_us.saturating_sub(prev.timestamp_us).max(1);
        let dx = event.x - prev.x;
        let dy = event.y - prev.y;
        let dist = (dx * dx + dy * dy).sqrt();

        // If distance is virtually zero (mouse idle/resting)
        let gyro_mag = (event.gyro_x * event.gyro_x
            + event.gyro_y * event.gyro_y
            + event.gyro_z * event.gyro_z)
            .sqrt();
        let has_gyro = gyro_mag > 0.001;

        if dist < 0.5 && !has_gyro {
            // Idle jitter without movement
            self.last_event = Some(*event);
            return 0.0005;
        }

        let dt_sec = (dt_us as f64) / 1_000_000.0;
        let vx = dx / dt_sec;
        let vy = dy / dt_sec;
        let speed = (vx * vx + vy * vy).sqrt();
        let current_angle = dy.atan2(dx);

        // 2nd-order differences: acceleration and direction variation
        let mut angle_change = 0.0;
        let mut speed_change_ratio = 0.0;

        if let Some((prev_vx, prev_vy, prev_speed)) = self.last_velocity {
            let prev_angle = prev_vy.atan2(prev_vx);
            let mut diff_angle = (current_angle - prev_angle).abs();
            if diff_angle > std::f64::consts::PI {
                diff_angle = 2.0 * std::f64::consts::PI - diff_angle;
            }
            angle_change = diff_angle;

            let diff_speed = (speed - prev_speed).abs();
            speed_change_ratio = diff_speed / (speed.max(prev_speed).max(1.0));
        }

        self.last_velocity = Some((vx, vy, speed));

        // Spatial / curvature factor:
        // Penalize straight lines (angle_change ~ 0) and uniform speeds (speed_change_ratio ~ 0)
        let angle_factor = (angle_change / 0.4).clamp(0.01, 1.0);
        let speed_factor = (speed_change_ratio / 0.3).clamp(0.01, 1.0);

        // Motion entropy: severely penalized if straight and constant speed
        let mut h_motion = 0.5 * (0.6 * angle_factor + 0.4 * speed_factor);
        if angle_change < 0.02 && speed_change_ratio < 0.02 {
            // Strict penalty for mechanical straight line motion
            h_motion = 0.005;
        }

        // Temporal jitter entropy: human motor control timing variance
        let mut h_temporal = 0.05;
        if let Some(prev_dt) = self.last_dt_us {
            let dt_jitter = (dt_us as i64 - prev_dt as i64).abs() as f64;
            let jitter_ratio = dt_jitter / (dt_us as f64);
            h_temporal = (jitter_ratio * 0.25).clamp(0.005, 0.35);
        }
        self.last_dt_us = Some(dt_us);

        // Sensor noise (gyroscope and pressure)
        let mut h_sensor = 0.0;
        if has_gyro {
            h_sensor = (gyro_mag * 0.2).clamp(0.05, 0.5);
        } else {
            // Adaptive desktop mode: no gyro hardware available.
            // Compensate using higher weight for trajectory curvature and microsecond jitter.
            h_motion *= 1.35;
            h_temporal *= 1.25;
        }

        self.last_event = Some(*event);

        // Total min-entropy increment for this sample (capped at 1.5 bits)
        (h_motion + h_temporal + h_sensor).clamp(0.0001, 1.5)
    }

    /// Returns current min-entropy collection progress from `0.0` to `1.0`.
    pub fn progress(&self) -> f64 {
        (self.accumulated_entropy_bits / self.target_entropy_bits).clamp(0.0, 1.0)
    }

    /// Returns the accumulated min-entropy in bits.
    pub fn accumulated_bits(&self) -> f64 {
        self.accumulated_entropy_bits
    }

    /// Returns total number of events absorbed so far.
    pub fn total_events(&self) -> usize {
        self.total_events
    }

    /// Produces a 32-byte non-sensitive visual digest of the current public sponge state.
    /// Can be queried continuously by Flutter UI for rendering the hex matrix without exposing internal seeds.
    pub fn visual_digest(&self) -> [u8; 32] {
        let mut reader = self.sponge.clone().finalize_xof();
        let mut digest = [0u8; 32];
        reader.read(&mut digest);
        digest
    }

    /// Produces a 64-character lowercase hexadecimal visual digest string.
    pub fn visual_digest_hex(&self) -> String {
        let bytes = self.visual_digest();
        let mut s = String::with_capacity(64);
        for b in bytes {
            use std::fmt::Write;
            let _ = write!(&mut s, "{:02x}", b);
        }
        s
    }

    /// Finalizes the entropy pool and squeezes the output seeds.
    ///
    /// ALWAYS absorbs 64 bytes of cryptographically secure randomness from `OsRng`
    /// before squeezing output seeds, ensuring at least 256 bits of cryptographic entropy
    /// regardless of user input quality.
    ///
    /// Fails with `EntropyError::InsufficientEntropy` if `progress() < 1.0`.
    pub fn finalize_seed(&mut self) -> Result<LockedSeed, EntropyError> {
        if self.progress() < 1.0 {
            return Err(EntropyError::InsufficientEntropy {
                current_bits: self.accumulated_entropy_bits,
                required_bits: self.target_entropy_bits,
                progress: self.progress(),
            });
        }

        // Mandatory defense: ALWAYS absorb 64 bytes from OsRng
        let mut os_random = [0u8; 64];
        OsRng.fill_bytes(&mut os_random);
        self.sponge.update(&os_random);
        os_random.zeroize();

        // Squeeze 96 bytes: 64 bytes for ML-KEM-1024 (d, z) + 32 bytes for X25519
        let mut seed_buf = [0u8; 96];
        let mut reader = self.sponge.clone().finalize_xof();
        reader.read(&mut seed_buf);

        let locked = LockedSeed::new(seed_buf);
        seed_buf.zeroize();

        Ok(locked)
    }
}
