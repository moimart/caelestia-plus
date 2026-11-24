//! The Sendspin time filter: the server's clock minus ours, and how fast that
//! drifts, from `client/time` round trips. A two-dimensional Kalman filter,
//! exactly as the spec gives it (messaging.md, "Time filter").

/// This computer's clock for Sendspin: CLOCK_MONOTONIC in microseconds, the
/// clock PipeWire reports its timings in too
pub fn now_us() -> i64 {
    let mut ts = libc::timespec {
        tv_sec: 0,
        tv_nsec: 0,
    };
    unsafe { libc::clock_gettime(libc::CLOCK_MONOTONIC, &mut ts) };
    ts.tv_sec * 1_000_000 + ts.tv_nsec / 1000
}

const PROCESS_STD_DEV: f64 = 0.0;
const DRIFT_PROCESS_STD_DEV: f64 = 1e-11;
const FORGET_FACTOR: f64 = 2.0;
const ADAPTIVE_CUTOFF: f64 = 3.0;
const MIN_SAMPLES: u32 = 100;
const DRIFT_SIGNIFICANCE: f64 = 2.0;
const MAX_ERROR_SCALE: f64 = 0.5;

#[derive(Clone, Copy, Debug)]
pub struct Filter {
    offset: f64,
    drift: f64,
    p_oo: f64,
    p_od: f64,
    p_dd: f64,
    last_update: i64,
    pub count: u32,
    use_drift: bool,
}

impl Default for Filter {
    fn default() -> Self {
        Self {
            offset: 0.0,
            drift: 0.0,
            p_oo: f64::INFINITY,
            p_od: 0.0,
            p_dd: 0.0,
            last_update: 0,
            count: 0,
            use_drift: false,
        }
    }
}

/// One round trip: (measurement, max_error) from T1..T4
pub fn measure(t1: i64, t2: i64, t3: i64, t4: i64) -> (i64, i64) {
    (((t2 - t1) + (t3 - t4)) / 2, ((t4 - t1) - (t3 - t2)) / 2)
}

impl Filter {
    pub fn update(&mut self, measurement: i64, max_error: i64, time_added: i64) {
        if time_added <= self.last_update || max_error <= 0 {
            return;
        }
        let dt = (time_added - self.last_update) as f64;
        self.last_update = time_added;
        let m = measurement as f64;
        let r = (MAX_ERROR_SCALE * max_error as f64).powi(2);
        if self.count == 0 {
            self.offset = m;
            self.p_oo = r;
            self.drift = 0.0;
            self.count = 1;
            return;
        }
        if self.count == 1 {
            self.drift = (m - self.offset) / dt;
            self.p_dd = (self.p_oo + r) / (dt * dt);
            self.offset = m;
            self.p_oo = r;
            self.count = 2;
            return;
        }
        let offset_p = self.offset + self.drift * dt;
        let mut p_oo_p =
            self.p_oo + 2.0 * self.p_od * dt + self.p_dd * dt * dt + PROCESS_STD_DEV.powi(2) * dt;
        let mut p_od_p = self.p_od + self.p_dd * dt;
        let mut p_dd_p = self.p_dd + DRIFT_PROCESS_STD_DEV.powi(2) * dt;
        let y = m - offset_p;
        if self.count < MIN_SAMPLES {
            self.count += 1;
        } else if y.abs() > ADAPTIVE_CUTOFF * max_error as f64 {
            let f = FORGET_FACTOR * FORGET_FACTOR;
            p_oo_p *= f;
            p_od_p *= f;
            p_dd_p *= f;
        }
        let s = p_oo_p + r;
        let k_o = p_oo_p / s;
        let k_d = p_od_p / s;
        self.offset = offset_p + k_o * y;
        self.drift += k_d * y;
        self.p_oo = p_oo_p - k_o * p_oo_p;
        self.p_od = p_od_p - k_d * p_oo_p;
        self.p_dd = p_dd_p - k_d * p_od_p;
        self.use_drift =
            self.drift * self.drift > DRIFT_SIGNIFICANCE * DRIFT_SIGNIFICANCE * self.p_dd;
    }

    fn d(&self) -> f64 {
        if self.use_drift { self.drift } else { 0.0 }
    }

    pub fn server_time(&self, client: i64) -> i64 {
        client + (self.offset + self.d() * (client - self.last_update) as f64).round() as i64
    }

    #[allow(dead_code)]
    pub fn client_time(&self, server: i64) -> i64 {
        let d = self.d();
        ((server as f64 - self.offset + d * self.last_update as f64) / (1.0 + d)).round() as i64
    }
}
