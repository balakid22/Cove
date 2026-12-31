use std::f64::consts::TAU;
#[derive(Clone, Copy, Debug, Default)]
pub struct Motion {
    pub x: f64,
    pub v: f64,
}
impl Motion {
    pub fn end(x: f64) -> Self {
        Self { x, v: 0. }
    }
    #[cfg(test)]
    pub fn at(self, target: f64, t: f64) -> Self {
        self.tuned(target, t, 0.38, 0.20)
    }
    pub fn tuned(self, target: f64, t: f64, duration: f64, bounce: f64) -> Self {
        // Analytic response for the reference 0.38 s, 0.20 bounce spring.
        // Retain velocity when reversing during a hover.
        if t >= duration * (1.91 + bounce * 0.5) {
            return Self::end(target);
        }
        let w = TAU / duration;
        let damping = 1. - bounce;
        let a = damping * w;
        let b = (1. - damping * damping).sqrt().max(0.00001) * w;
        let delta = self.x - target;
        let k = (self.v + a * delta) / b;
        let (s, c) = (b * t).sin_cos();
        let decay = (-a * t).exp();
        let dx = decay * (delta * c + k * s);
        let v = decay * b * (k * c - delta * s) - a * dx;
        let x = target + dx;
        if (target == 0. && x <= 0.) || (dx.abs() < 0.0008 && v.abs() < 0.012) {
            Self::end(target)
        } else {
            Self { x, v }
        }
    }
}
#[derive(Clone, Copy, Debug, Default, PartialEq)]
#[repr(C)]
pub struct Point {
    pub x: f64,
    pub y: f64,
}
#[derive(Clone, Copy, Debug, Default, PartialEq)]
#[repr(C)]
pub struct Size {
    pub w: f64,
    pub h: f64,
}
#[derive(Clone, Copy, Debug, Default, PartialEq)]
#[repr(C)]
pub struct Rect {
    pub origin: Point,
    pub size: Size,
}
pub fn rect(x: f64, y: f64, w: f64, h: f64) -> Rect {
    Rect {
        origin: Point { x, y },
        size: Size { w, h },
    }
}
impl Rect {
    pub fn top(self) -> f64 {
        self.origin.y + self.size.h
    }
    pub fn center(self) -> f64 {
        self.origin.x + self.size.w / 2.
    }
    pub fn contains(self, p: Point) -> bool {
        p.x >= self.origin.x
            && p.x < self.origin.x + self.size.w
            && p.y >= self.origin.y
            && p.y < self.top()
    }
}
#[derive(Clone, Copy)]
pub struct Layout {
    pub area: Rect,
    pub island: bool,
    pub inset: f64,
    pub cutout: f64,
    pub width: f64,
    pub height: f64,
}
impl Layout {
    pub fn new(area: Rect, island: bool) -> Self {
        Self {
            area,
            island,
            inset: 0.,
            cutout: 0.,
            width: 156.,
            height: 31.,
        }
    }
    pub fn metrics(
        self,
        progress: f64,
        has_track: bool,
        section: usize,
        activity: f64,
        notice: f64,
    ) -> (Rect, f64, f64, bool) {
        let docked = !self.island && self.cutout > 0.;
        let gap = if self.island { self.inset + 6. } else { 0. };
        let (w, h, pw, ph) = if self.island {
            (self.width, self.height, 322., 46.)
        } else {
            (
                self.width.max(self.cutout + 80.),
                self.height.max(self.inset),
                self.cutout + 316.,
                42.,
            )
        };
        let w = w + (pw - w).max(0.) * activity.max(0.);
        let h = h + (ph - h).max(0.) * activity.max(0.);
        let t = progress.max(0.);
        let n = notice.max(0.);
        let expanded = (w + 18.).max(460.);
        let header = if docked { h + 54. } else { h.max(54.) };
        let extra = match section {
            0 if has_track => 164.,
            0 => 132.,
            1 => 196.,
            _ => 267.,
        };
        let cap = (self.area.size.h - gap).max(0.);
        let nh = 56. + if docked { self.inset } else { 0. };
        let width = (w + (expanded - w) * t + (352. - w).max(0.) * n)
            .round()
            .min(self.area.size.w);
        let height = (h + (header - h + extra) * t + (nh - h).max(0.) * n)
            .round()
            .min(cap);
        let out = rect(
            self.area.center() - width / 2.,
            self.area.top() - gap - height,
            width,
            height,
        );
        (
            out,
            h.round().min(cap),
            expanded.round().min(self.area.size.w),
            docked,
        )
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn matches_apple_spring() {
        let reference = include_str!("../Tests/AppleSpring.txt");
        for line in reference.lines().skip(1) {
            let f: Vec<f64> = line
                .split_whitespace()
                .map(|x| x.parse().unwrap())
                .collect();
            let m = Motion::default().at(1., f[0]);
            if m.v == 0. {
                assert!((f[1] - 1.).abs() < 0.0008 && f[2].abs() < 0.012)
            } else {
                assert!((m.x - f[1]).abs() < 1e-10 && (m.v - f[2]).abs() < 1e-9)
            }
        }
    }
    #[test]
    fn reversal() {
        let x = Motion::default().at(1., 0.072);
        let y = x.at(0., 0.);
        assert!((x.x - y.x).abs() < 1e-10 && (x.v - y.v).abs() < 1e-10);
        assert_eq!(x.at(0., 0.36).x, 0.);
    }
    #[test]
    fn envelopes() {
        for island in [false, true] {
            let l = Layout::new(rect(0., 0., 1200., 820.), island);
            for play in [false, true] {
                let (f, _, _, _) = l.metrics(0., play, 0, play as i32 as f64, 0.);
                let (g, _, _, _) = l.metrics(1., play, 0, play as i32 as f64, 0.);
                assert_eq!(g.size.w, 460.);
                assert_eq!(g.top(), f.top());
                assert_eq!(g.center(), f.center());
            }
        }
    }
}
