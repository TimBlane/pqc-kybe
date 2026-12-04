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

/// Minimum elapsed time between scored entropy estimation samples (20 ms = 50 Hz ceiling).
/// All raw events still feed into the Shake256 sponge regardless of this interval.
const MIN_SCORED_DT_US: u64 = 20_000;
/// Minimum displacement (logical pixels) before evaluating cursor curvature/velocity changes,
/// preventing sub-pixel / high-refresh coordinate quantization from masquerading as turning entropy.
const MIN_SCORED_DIST_PX: f64 = 4.0;
/// Timeout after which near-stationary motion resets baseline with negligible idle noise (100 ms).
const IDLE_BASELINE_RESET_US: u64 = 100_000;
/// Conservative upper bound on estimated min-entropy gain per second of human motion (~9-11s for 512 bits).
const MAX_ENTROPY_BITS_PER_SEC: f64 = 56.0;
/// Maximum real-time delta credited to a single resumption step after a long pause (150 ms).
const MAX_SCORED_DT_SEC: f64 = 0.15;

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

    /// Internal min-entropy increment estimator based on 1st & 2nd order motion and timing differences,
    /// normalized by real elapsed time so high-refresh (120Hz/240Hz) and high-polling-rate inputs
    /// cannot inflate estimated min-entropy.
    fn estimate_entropy_increment(&mut self, event: &PhysicalEvent) -> f64 {
        let prev = match self.last_event {
            Some(p) => p,
            None => {
                // First event provides base arrival noise
                self.last_event = Some(*event);
                return 0.1;
            }
        };

        let dt_us = event.timestamp_us.saturating_sub(prev.timestamp_us);
        if dt_us < MIN_SCORED_DT_US {
            // Raw event was already absorbed into Shake256; wait for a full sampling window
            // before scoring so high-polling-rate mice and 120Hz+ displays merge smoothly.
            return 0.0;
        }

        let dx = event.x - prev.x;
        let dy = event.y - prev.y;
        let dist = (dx * dx + dy * dy).sqrt();

        let gyro_mag = (event.gyro_x * event.gyro_x
            + event.gyro_y * event.gyro_y
            + event.gyro_z * event.gyro_z)
            .sqrt();
        let has_gyro = gyro_mag > 0.001;

        if dist < MIN_SCORED_DIST_PX && !has_gyro {
            if dt_us < IDLE_BASELINE_RESET_US {
                // Accumulate micro-movements until meaningful displacement is reached.
                return 0.0;
            }
            // Resting/idle micro-jitter over >=100ms
            self.last_event = Some(*event);
            self.last_velocity = None;
            self.last_dt_us = Some(dt_us);
            return 0.0005;
        }

        let dt_sec = (dt_us as f64) / 1_000_000.0;
        let effective_dt_sec = dt_sec.min(MAX_SCORED_DT_SEC);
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

        // Strict penalty for mechanical straight-line constant-velocity motion
        if angle_change < 0.02 && speed_change_ratio < 0.02 && !has_gyro {
            self.last_dt_us = Some(dt_us);
            self.last_event = Some(*event);
            return (0.5 * effective_dt_sec).clamp(0.0001, 0.05);
        }

        // Spatial / curvature factor using dt-normalized angular velocity (rad/s) and
        // relative acceleration (1/s) so 60Hz, 120Hz, 240Hz, and 1000Hz yield the same quality.
        let angular_velocity = angle_change / dt_sec;
        let relative_accel = speed_change_ratio / dt_sec;
        let angle_factor = (angular_velocity / 6.0).clamp(0.05, 1.0);
        let speed_factor = (relative_accel / 4.0).clamp(0.05, 1.0);
        let motion_quality = 0.65 * angle_factor + 0.35 * speed_factor;

        // Temporal jitter factor (human motor control timing variance; resilient to VSync quantization)
        let mut temporal_quality = 0.35;
        if let Some(prev_dt) = self.last_dt_us {
            let dt_jitter = (dt_us as i64 - prev_dt as i64).abs() as f64;
            let jitter_ratio = (dt_jitter / (dt_us as f64)).min(1.0);
            temporal_quality = (jitter_ratio / 0.15).clamp(0.25, 1.0);
        }
        self.last_dt_us = Some(dt_us);

        // Combine quality signals into a normalized score in [0.05, 1.0]
        let combined_quality = if has_gyro {
            let sensor_quality = (gyro_mag * 2.0).clamp(0.20, 1.0);
            (0.60 * motion_quality + 0.20 * temporal_quality + 0.20 * sensor_quality)
                .clamp(0.05, 1.0)
        } else {
            (0.78 * motion_quality + 0.22 * temporal_quality).clamp(0.05, 1.0)
        };

        self.last_event = Some(*event);

        // Time-normalized min-entropy increment capped by MAX_ENTROPY_BITS_PER_SEC
        let bits_per_sec = combined_quality * MAX_ENTROPY_BITS_PER_SEC;
        (bits_per_sec * effective_dt_sec).clamp(0.0005, MAX_ENTROPY_BITS_PER_SEC * MAX_SCORED_DT_SEC)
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
