//! Per-player HAL tap. A single worker owns the graph. The audio callback
//! owns the DSP state and exposes only atomic peaks to the UI.
use crate::{native::*, signal::Meter};
use std::{
    ffi::c_void,
    ptr,
    sync::{
        atomic::{AtomicU32, Ordering::Relaxed},
        mpsc, Arc,
    },
};
#[repr(C)]
struct Address(u32, u32, u32);
#[repr(C)]
#[derive(Default)]
struct Format {
    rate: f64,
    id: u32,
    flags: u32,
    bpp: u32,
    fpp: u32,
    bpf: u32,
    channels: u32,
    bits: u32,
    reserved: u32,
}
#[repr(C)]
struct Buffer {
    channels: u32,
    size: u32,
    p: *const f32,
}
#[repr(C)]
struct List {
    n: u32,
    first: Buffer,
}
type Callback = unsafe extern "C" fn(u32, Id, *const List, Id, Id, Id, Id) -> i32;
#[link(name = "CoreAudio", kind = "framework")]
extern "C" {
    fn AudioObjectGetPropertyDataSize(o: u32, a: *const Address, l: u32, q: Id, b: *mut u32)
        -> i32;
    fn AudioObjectGetPropertyData(
        o: u32,
        a: *const Address,
        l: u32,
        q: Id,
        b: *mut u32,
        d: Id,
    ) -> i32;
    fn AudioHardwareCreateAggregateDevice(d: Id, o: *mut u32) -> i32;
    fn AudioHardwareDestroyAggregateDevice(o: u32) -> i32;
    fn AudioDeviceCreateIOProcID(d: u32, f: Callback, u: Id, p: *mut Id) -> i32;
    fn AudioDeviceDestroyIOProcID(d: u32, p: Id) -> i32;
    fn AudioDeviceStart(d: u32, p: Id) -> i32;
    fn AudioDeviceStop(d: u32, p: Id) -> i32;
    fn dlsym(handle: Id, name: *const i8) -> Id;
}
type Peaks = Arc<[AtomicU32; 12]>;
struct Input {
    meter: Meter,
    levels: Peaks,
}
unsafe extern "C" fn sample(
    _: u32,
    _: Id,
    input: *const List,
    _: Id,
    _: Id,
    _: Id,
    ctx: Id,
) -> i32 {
    if input.is_null() || ctx.is_null() || !matches!((*input).n, 1 | 2) {
        return 0;
    }
    let state = &mut *ctx.cast::<Input>();
    let mut n = 0;
    for i in 0..(*input).n as usize {
        let buf = &*ptr::addr_of!((*input).first).add(i);
        if buf.p.is_null()
            || !buf.p.is_aligned()
            || buf.size > 16777216
            || !(1..=2).contains(&buf.channels)
        {
            continue;
        }
        let a = std::slice::from_raw_parts(buf.p, buf.size as usize / 4);
        let stride = buf.channels as usize;
        let frames = a.len() / stride;
        if frames == 0 {
            continue;
        }
        for ch in 0..stride {
            if n < 2 {
                state.meter.process(&a[ch..], frames, stride, n);
                n += 1
            }
        }
    }
    for (v, out) in state.meter.take().into_iter().zip(state.levels.iter()) {
        out.fetch_max(v.to_bits(), Relaxed);
    }
    0
}
fn addr(k: &[u8; 4]) -> Address {
    Address(u32::from_be_bytes(*k), u32::from_be_bytes(*b"glob"), 0)
}
fn read<T>(o: u32, k: &[u8; 4], x: &mut T) -> bool {
    let mut n = std::mem::size_of::<T>() as u32;
    unsafe {
        AudioObjectGetPropertyData(o, &addr(k), 0, NIL, &mut n, (x as *mut T).cast()) == 0
            && n == std::mem::size_of::<T>() as u32
    }
}
fn processes(pid: i32, names: &[&str]) -> Vec<Id> {
    let mut n = 0;
    let a = addr(b"prs#");
    unsafe {
        if AudioObjectGetPropertyDataSize(1, &a, 0, NIL, &mut n) != 0
            || n == 0
            || n > 1_000_000
            || n % 4 != 0
        {
            return vec![];
        }
    }
    let mut ids = vec![0u32; n as usize / 4];
    unsafe {
        if AudioObjectGetPropertyData(1, &a, 0, NIL, &mut n, ids.as_mut_ptr().cast()) != 0 {
            return vec![];
        }
    }
    ids.into_iter()
        .take(n as usize / 4)
        .filter(|&o| {
            let mut p = 0i32;
            if !read(o, b"ppid", &mut p) {
                return false;
            }
            if p == pid {
                return true;
            }
            let mut b = NIL;
            if !read(o, b"pbid", &mut b) {
                return false;
            }
            let ok = names.contains(&string(b).as_str());
            release(b);
            ok
        })
        .map(|o| number(o as usize))
        .collect()
}
struct Graph {
    tap: u32,
    device: u32,
    callback: Id,
    input: *mut Input,
    destroy: unsafe extern "C" fn(u32) -> i32,
}
impl Graph {
    fn start(pid: i32, index: usize, levels: Peaks) -> Option<Self> {
        unsafe {
            let create = dlsym(-2isize as Id, c"AudioHardwareCreateProcessTap".as_ptr());
            let destroy = dlsym(-2isize as Id, c"AudioHardwareDestroyProcessTap".as_ptr());
            if create.is_null() || destroy.is_null() || pid <= 0 {
                return None;
            }
            let create: unsafe extern "C" fn(Id, *mut u32) -> i32 = std::mem::transmute(create);
            let mut g = Self {
                tap: 0,
                device: 0,
                callback: NIL,
                input: ptr::null_mut(),
                destroy: std::mem::transmute(destroy),
            };
            let names: &[&str] = if index == 0 {
                &["com.apple.Music"]
            } else {
                &[
                    "com.spotify.client",
                    "com.spotify.client.helper",
                    "com.spotify.client.helper.renderer",
                ]
            };
            let ids = processes(pid, names);
            let desc = m!(m!(cls("CATapDescription"),"alloc"),"initStereoMixdownOfProcesses:",array(&ids)=>Id);
            if desc.is_null() {
                return None;
            }
            v!(desc, "autorelease");
            v!(desc,"setName:",ns("Cove 2.0 Preview")=>Id);
            v!(desc,"setPrivate:",true=>bool);
            v!(desc,"setExclusive:",false=>bool);
            v!(desc,"setMuteBehavior:",0isize=>isize);
            if respond(desc, sel!("setBundleIDs:"))
                && respond(desc, sel!("setProcessRestoreEnabled:"))
            {
                v!(desc,"setBundleIDs:",array(&names.iter().map(|n|ns(n)).collect::<Vec<_>>())=>Id);
                v!(desc,"setProcessRestoreEnabled:",true=>bool)
            } else if ids.is_empty() {
                return None;
            }
            if create(desc, &mut g.tap) != 0 {
                return None;
            }
            let mut f = Format::default();
            if !read(g.tap, b"tfmt", &mut f)
                || f.id != u32::from_be_bytes(*b"lpcm")
                || f.flags & 1 == 0
                || f.bits != 32
                || !(8000.0..=768000.0).contains(&f.rate)
            {
                return None;
            }
            let uid = m!(m!(desc, "UUID"), "UUIDString");
            if uid.is_null() {
                return None;
            }
            let d = dict(&[
                ("name", ns("Cove 2.0 Preview • Waveform")),
                ("uid", m!(m!(cls("NSUUID"), "UUID"), "UUIDString")),
                ("private", number(1)),
                (
                    "taps",
                    array(&[dict(&[("uid", uid), ("drift", number(1))])]),
                ),
            ]);
            if AudioHardwareCreateAggregateDevice(d, &mut g.device) != 0 {
                return None;
            }
            g.input = Box::into_raw(Box::new(Input {
                meter: Meter::new(f.rate),
                levels,
            }));
            if AudioDeviceCreateIOProcID(
                g.device,
                sample,
                g.input.cast::<c_void>(),
                &mut g.callback,
            ) != 0
                || g.callback.is_null()
                || AudioDeviceStart(g.device, g.callback) != 0
            {
                return None;
            }
            Some(g)
        }
    }
}
impl Drop for Graph {
    fn drop(&mut self) {
        unsafe {
            let mut stopped = true;
            if !self.callback.is_null() {
                AudioDeviceStop(self.device, self.callback);
                stopped = AudioDeviceDestroyIOProcID(self.device, self.callback) == 0;
            }
            if self.device != 0 {
                AudioHardwareDestroyAggregateDevice(self.device);
            }
            if self.tap != 0 {
                (self.destroy)(self.tap);
            }
            if stopped && !self.input.is_null() {
                drop(Box::from_raw(self.input))
            }
        }
    }
}
type Job = Option<(i32, usize, Peaks, u64)>;
#[derive(Default)]
pub struct Tap {
    tx: Option<mpsc::Sender<Job>>,
    current: Option<(i32, usize)>,
    out: Peaks,
    revision: u64,
    pub failed: bool,
}
impl Tap {
    pub fn select(&mut self, key: Option<(i32, usize)>) {
        if self.current == key {
            return;
        }
        self.revision += 1;
        self.current = key;
        self.out = Peaks::default();
        self.failed = false;
        let tx = self.tx.get_or_insert_with(|| {
            let (tx, rx) = mpsc::channel::<Job>();
            std::thread::spawn(move || {
                let mut g = None;
                for job in rx {
                    let _pool = Pool::new();
                    drop(g.take());
                    if let Some((p, i, out, rev)) = job {
                        g = Graph::start(p, i, out);
                        if g.is_none() {
                            crate::app::post(move |s| {
                                if s.lab.media.tap.revision == rev {
                                    s.lab.media.tap.failed = true;
                                    s.sync_media();
                                    s.settings_refresh()
                                }
                            })
                        }
                    }
                }
            });
            tx
        });
        let _ = tx.send(key.map(|(p, i)| (p, i, self.out.clone(), self.revision)));
    }
    pub fn take(&self) -> [f32; 12] {
        std::array::from_fn(|i| f32::from_bits(self.out[i].swap(0, Relaxed)))
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn callback_stereo() {
        let mut samples = crate::signal::samples(4000, 2, 12);
        let mut state = Input {
            meter: Meter::new(48000.),
            levels: Peaks::default(),
        };
        let a = List {
            n: 1,
            first: Buffer {
                channels: 2,
                size: samples.len() as u32 * 4,
                p: samples.as_mut_ptr(),
            },
        };
        unsafe {
            sample(0, NIL, &a, NIL, NIL, NIL, (&mut state as *mut Input).cast());
        }
        assert!(state.levels.iter().all(|x| x.load(Relaxed) > 0));
        assert_eq!(std::mem::size_of::<Format>(), 40)
    }
}
