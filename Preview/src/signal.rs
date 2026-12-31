// One serial writer owns the delay registers. Atomics mirror the production
// level exchange. No allocation, locking or sample retention in the filter.
use std::arch::aarch64::*;
use std::sync::atomic::{AtomicU32, Ordering::Relaxed};

#[derive(Default)]
struct Delay {
    a: [f32; 12],
    b: [f32; 12],
}
pub struct Meter {
    b: [f32; 12],
    a1: [f32; 12],
    a2: [f32; 12],
    delay: [Delay; 2],
    peak: [AtomicU32; 12],
}
impl Meter {
    pub fn new(rate: f64) -> Self {
        assert!(rate.is_finite() && rate >= 8000.);
        let mut m = Self {
            b: [0.; 12],
            a1: [0.; 12],
            a2: [0.; 12],
            delay: Default::default(),
            peak: Default::default(),
        };
        let top = (rate * 0.43).min(12500.);
        for i in 0..12 {
            let hz = 48. * (top / 48.).powf(i as f64 / 11.);
            let w = std::f64::consts::TAU * hz / rate;
            let alpha = w.sin() / (2. * 1.65);
            m.b[i] = (alpha / (1. + alpha)) as f32;
            m.a1[i] = (-2. * w.cos() / (1. + alpha)) as f32;
            m.a2[i] = ((1. - alpha) / (1. + alpha)) as f32;
        }
        m
    }
    #[inline(never)]
    pub fn process(&mut self, data: &[f32], frames: usize, stride: usize, ch: usize) {
        if frames == 0 || stride == 0 || ch >= 2 {
            return;
        }
        assert!(matches!((frames-1).checked_mul(stride),Some(i) if i<data.len()));
        let state = &mut self.delay[ch];
        let mut peak = [0f32; 12];
        // Apple silicon always provides NEON. The 12-element arrays below
        // are loaded/stored in groups of four, at offsets 0, 4 and 8.
        unsafe {
            macro_rules! load {
                ($a:expr) => {{
                    let ptr = $a.as_ptr();
                    [vld1q_f32(ptr), vld1q_f32(ptr.add(4)), vld1q_f32(ptr.add(8))]
                }};
            }
            let b = load!(self.b);
            let c = load!(self.a1);
            let d = load!(self.a2);
            let mut u = load!(state.a);
            let mut v = load!(state.b);
            let mut high = [vdupq_n_f32(0.); 3];
            for i in 0..frames {
                let raw = *data.get_unchecked(i * stride);
                let x = if raw.abs() <= 32. { raw } else { 0. };
                for k in 0..3 {
                    let y = vfmaq_n_f32(u[k], b[k], x);
                    u[k] = vfmsq_f32(v[k], c[k], y);
                    v[k] = vfmsq_n_f32(vmulq_f32(d[k], vnegq_f32(y)), b[k], x);
                    high[k] = vmaxnmq_f32(high[k], vabsq_f32(y));
                }
            }
            for k in 0..3 {
                vst1q_f32(state.a.as_mut_ptr().add(4 * k), u[k]);
                vst1q_f32(state.b.as_mut_ptr().add(4 * k), v[k]);
                vst1q_f32(peak.as_mut_ptr().add(4 * k), high[k]);
            }
        }
        for (x, cell) in peak.into_iter().zip(&self.peak) {
            // Finite nonnegative floats have monotonic bit representations.
            if x.to_bits() > cell.load(Relaxed) {
                cell.fetch_max(x.to_bits(), Relaxed);
            }
        }
    }
    pub fn take(&self) -> [f32; 12] {
        std::array::from_fn(|i| f32::from_bits(self.peak[i].swap(0, Relaxed)))
    }
}

#[derive(Default)]
pub struct Spectrum(pub [f64; 12]);
impl Spectrum {
    pub fn advance(&mut self, peaks: &[f32]) {
        for (i, b) in self.0.iter_mut().enumerate() {
            let x = peaks.get(i).copied().unwrap_or(0.);
            let level = if x.is_finite() && x > 0. {
                (1. + (x as f64).max(0.001).log10() / 3.).min(1.)
            } else {
                0.
            };
            *b = (level * level).max(*b * 0.70 - 0.01).max(0.);
        }
    }
}
pub fn samples(n: usize, channels: usize, mut seed: u64) -> Vec<f32> {
    (0..n * channels)
        .map(|_| {
            seed = seed.wrapping_mul(6364136223846793005).wrapping_add(1);
            (seed >> 32) as i32 as f32 / i32::MAX as f32 * 0.5
        })
        .collect()
}
#[inline(never)]
pub fn replay(blocks: usize) -> f64 {
    let mut meter = Meter::new(48000.);
    let input = samples(480 * 20, 2, 123);
    let mut spectrum = Spectrum::default();
    let mut sum = 0.;
    for i in 0..blocks {
        let x = &input[(i % 20) * 960..];
        meter.process(x, 480, 2, 0);
        meter.process(&x[1..], 480, 2, 1);
        if (i + 1) * 3 / 10 != i * 3 / 10 {
            spectrum.advance(&meter.take());
            sum += spectrum.0[i % 12];
        }
    }
    sum
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn edge_cases() {
        for rate in [8000., 44100., 48000., 96000., 192000.] {
            let mut m = Meter::new(rate);
            for stride in [1, 2, 3, 6, 8] {
                for n in [1, 2, 3, 7, 16, 17, 31, 64, 101, 127, 480, 1024, 2047, 4096] {
                    for ch in 0..2 {
                        let mut x = vec![0.; 1 + (n - 1) * stride];
                        for i in 0..n {
                            x[i * stride] = match i {
                                0 => f32::NAN,
                                1 => f32::INFINITY,
                                3 => 33.,
                                _ => (i as f32 * 0.47).sin(),
                            };
                        }
                        m.process(&x, n, stride, ch);
                        assert!(m.take().iter().all(|v| v.is_finite() && *v >= 0.));
                        m.process(&[], 0, stride, ch);
                        m.process(&[], 1, 0, ch);
                        m.process(&[], 2, 1, 2);
                        assert_eq!(m.take(), [0.; 12]);
                    }
                }
            }
        }
    }
    #[test]
    fn decay() {
        let mut s = Spectrum::default();
        s.advance(&[1.; 12]);
        for _ in 0..40 {
            s.advance(&[])
        }
        assert_eq!(s.0, [0.; 12]);
    }
    #[test]
    fn audio_checksum() {
        assert!((replay(30000) - 4867.026962395647).abs() < 1e-8);
    }
    #[test]
    #[should_panic]
    fn truncation() {
        Meter::new(48000.).process(&[1., 2.], 2, 2, 0);
    }
}
