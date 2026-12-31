use crate::{motion::*, native::cpu, signal::*};
fn math(n: usize) -> f64 {
    let mut layout = Layout::new(rect(0., 0., 1637., 1024.), false);
    let mut sum = 0.;
    for i in 0..n {
        layout.island = i & 64 != 0;
        let (f, bar, w, _) = layout.metrics(
            (i % 63) as f64 / 60.,
            i % 2 == 0,
            0,
            (i % 11) as f64 * 0.1,
            0.,
        );
        sum += f.origin.x + f.origin.y + bar + w;
    }
    sum
}
pub fn compute() {
    let warm = replay(1200) + math(10000);
    std::hint::black_box(warm);
    let t = cpu();
    let audio = std::hint::black_box(replay(30000));
    let mid = cpu();
    let geo = std::hint::black_box(math(3_000_000));
    let end = cpu();
    println!("{} {} {} {} {}", mid - t, end - mid, audio, geo, warm);
}
pub fn vectors(path: &str) {
    let mut spectrum = Spectrum::default();
    let mut peaks = Vec::new();
    let mut bands = Vec::new();
    let mut frames = Vec::new();
    for rate in [8000., 44100., 48000., 96000., 192000.] {
        for stride in [1, 2, 6] {
            let mut meter = Meter::new(rate);
            for n in [0usize, 1, 3, 16, 31, 64, 128, 256, 480, 1024, 2048] {
                let mut data = samples(n.max(1), stride, (n + stride) as u64);
                for (v, x) in data.iter_mut().zip([
                    f32::NAN,
                    f32::INFINITY,
                    f32::NEG_INFINITY,
                    33.,
                    -33.,
                    0.,
                    1.,
                ]) {
                    *v = x;
                }
                for turn in 0..12 {
                    if turn == 8 {
                        data.fill(0.);
                    }
                    for ch in 0..stride.min(2) {
                        meter.process(&data[ch..], n, stride, ch);
                    }
                    let p = meter.take();
                    assert!(p.iter().all(|v| v.is_finite()));
                    peaks.extend(p.into_iter().flat_map(f32::to_le_bytes));
                    spectrum.advance(&p);
                    bands.extend(spectrum.0.into_iter().flat_map(f64::to_le_bytes));
                    assert_eq!(meter.take(), [0.; 12]);
                }
            }
        }
    }
    for p in [
        vec![],
        vec![f32::NAN, f32::INFINITY, -10., 0., 0.001, 1., 5., 0.8],
        samples(96, 2, 123),
    ] {
        spectrum.advance(&p);
        bands.extend(spectrum.0.into_iter().flat_map(f64::to_le_bytes));
    }
    for island in [false, true] {
        for cutout in [0., 194.] {
            for width in [380., 1440.] {
                let mut layout = Layout::new(rect(-1050., 80., width, 900.), island);
                layout.cutout = cutout;
                layout.inset = if cutout == 0. { 0. } else { 37. };
                for section in 0..6 {
                    for i in 0..1000 {
                        layout.width = (100 + (i * 23) % 241) as f64;
                        layout.height = (22 + (i * 7) % 27) as f64;
                        let (f, bar, w, wrap) = layout.metrics(
                            (i % 123) as f64 / 100. - 0.05,
                            i % 2 == 0,
                            section,
                            ((i * 3) % 121) as f64 / 100.,
                            ((i * 7) % 119) as f64 / 100.,
                        );
                        frames.extend(
                            [
                                f.origin.x,
                                f.origin.y,
                                f.size.w,
                                f.size.h,
                                bar,
                                w,
                                wrap as i32 as f64,
                            ]
                            .into_iter()
                            .flat_map(f64::to_le_bytes),
                        );
                    }
                }
            }
        }
    }
    for (name, bytes) in [("pcm", peaks), ("bands", bands), ("layout", frames)] {
        std::fs::write(format!("{path}.{name}"), bytes).unwrap();
    }
}
