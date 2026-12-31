use serde::{Deserialize, Serialize};
use std::io::Read;
use std::{
    fs, io,
    io::Write,
    os::unix::fs::{DirBuilderExt, OpenOptionsExt},
    path::{Path, PathBuf},
};
pub const NAMES: [&str; 6] = [
    "Player",
    "Shelf",
    "Calendar",
    "Notes",
    "Reminders",
    "Clipboard",
];
pub const ICONS: [&str; 6] = [
    "music.note",
    "tray",
    "calendar",
    "note.text",
    "checklist",
    "doc.on.clipboard",
];
pub const COLORS: [u32; 4] = [0x5ef0c7, 0x66c7ff, 0xc2a8ff, 0xffad7a];
#[derive(Clone, Serialize, Deserialize, Debug)]
#[serde(default)]
pub struct Config {
    pub trigger: usize,
    pub delay: f64,
    pub close: f64,
    pub distance: f64,
    pub reverse: bool,
    pub fullscreen: bool,
    pub duration: f64,
    pub bounce: f64,
    pub island: bool,
    pub gap: f64,
    pub width: f64,
    pub height: f64,
    pub radius: f64,
    pub glass: bool,
    pub shade: f64,
    pub rgb: u32,
    pub offset: bool,
    pub wave: bool,
    pub follow: usize,
    pub linked: [bool; 4],
    pub order: [usize; 6],
    pub enabled: [bool; 6],
    pub automatic: bool,
    pub beta: bool,
}
impl Default for Config {
    fn default() -> Self {
        Self {
            trigger: 0,
            delay: 80.,
            close: 160.,
            distance: 28.,
            reverse: false,
            fullscreen: false,
            duration: 0.38,
            bounce: 0.20,
            island: true,
            gap: 6.,
            width: 156.,
            height: 26.,
            radius: 16.,
            glass: false,
            shade: 0.50,
            rgb: COLORS[0],
            offset: false,
            wave: false,
            follow: 0,
            linked: [false; 4],
            order: [0, 1, 2, 3, 4, 5],
            enabled: [true; 6],
            automatic: true,
            beta: true,
        }
    }
}
impl Config {
    pub fn check(&mut self) {
        let d = Self::default();
        let mut order = self.order;
        order.sort();
        if order != d.order {
            self.order = d.order
        }
        if !self.enabled.contains(&true) {
            self.enabled[0] = true
        }
        self.trigger = self.trigger.min(2);
        self.follow = self.follow.min(2);
        for (v, a, b) in [
            (&mut self.delay, 0., 1200.),
            (&mut self.close, 0., 1500.),
            (&mut self.distance, 8., 80.),
            (&mut self.duration, 0.18, 0.85),
            (&mut self.bounce, 0., 0.4),
            (&mut self.width, 100., 340.),
            (&mut self.height, 22., 48.),
            (&mut self.gap, 3., 40.),
            (&mut self.radius, 0., 24.),
            (&mut self.shade, 0.2, 0.85),
        ] {
            *v = v.clamp(a, b)
        }
    }
    pub fn tabs(&self) -> Vec<usize> {
        self.order
            .into_iter()
            .filter(|&i| self.enabled[i])
            .collect()
    }
    pub fn accent(&self) -> [f64; 4] {
        let mut c = [
            (self.rgb >> 16 & 255) as f64 / 255.,
            (self.rgb >> 8 & 255) as f64 / 255.,
            (self.rgb & 255) as f64 / 255.,
            1.,
        ];
        let y = c[0] * 0.21 + c[1] * 0.72 + c[2] * 0.07;
        if y < 0.49 {
            for x in &mut c[..3] {
                *x += (1. - *x) * (0.49 - y) / (1. - y)
            }
        }
        c
    }
}
#[derive(Default, Serialize, Deserialize)]
pub struct Book {
    pub notes: String,
    pub tasks: Vec<(String, bool)>,
}
pub fn home() -> PathBuf {
    static PROFILE: std::sync::OnceLock<PathBuf> = std::sync::OnceLock::new();
    PROFILE
        .get_or_init(|| {
            let base = PathBuf::from(std::env::var_os("HOME").expect("Mac home"))
                .join("Library/Application Support");
            profile_path(&base)
        })
        .clone()
}
fn profile_path(base: &Path) -> PathBuf {
    // Reuse the 2.0.0 notebook in place. The Swift app owns "Cove".
    let current = base.join("Cove 2");
    let old = base.join("Cove 2.0 Preview");
    if !current.exists() && old.is_dir() {
        old
    } else {
        current
    }
}
pub fn lock_profile(dir: &Path, timeout: std::time::Duration) -> io::Result<fs::File> {
    fs::DirBuilder::new()
        .recursive(true)
        .mode(0o700)
        .create(dir)?;
    if !fs::symlink_metadata(dir)?.is_dir() {
        return Err(io::ErrorKind::InvalidInput.into());
    }
    let lock = fs::File::open(dir)?;
    let deadline = std::time::Instant::now() + timeout;
    loop {
        match lock.try_lock() {
            Ok(()) => return Ok(lock),
            Err(fs::TryLockError::WouldBlock) if std::time::Instant::now() < deadline => {
                std::thread::sleep(std::time::Duration::from_millis(25))
            }
            Err(e) => return Err(e.into()),
        }
    }
}
pub fn read<T: serde::de::DeserializeOwned + Default>(p: &Path) -> (T, bool) {
    // Never open a symlink or an unbounded special file as a notebook.
    let load = || -> io::Result<Vec<u8>> {
        if !fs::symlink_metadata(p)?.is_file() {
            return Err(io::ErrorKind::InvalidInput.into());
        }
        let mut file = fs::OpenOptions::new()
            .read(true)
            .custom_flags(0x100 | 4)
            .open(p)?; // Darwin O_NOFOLLOW | O_NONBLOCK
        if file.metadata()?.len() > MAX_FILE as u64 || !file.metadata()?.is_file() {
            return Err(io::ErrorKind::InvalidInput.into());
        }
        let mut bytes = Vec::new();
        (&mut file)
            .take(MAX_FILE as u64 + 1)
            .read_to_end(&mut bytes)?;
        if bytes.len() > MAX_FILE {
            return Err(io::ErrorKind::InvalidData.into());
        }
        Ok(bytes)
    };
    match load() {
        Ok(data) => serde_json::from_slice(&data)
            .map(|x| (x, true))
            .unwrap_or_default(),
        Err(e) => (T::default(), e.kind() == io::ErrorKind::NotFound),
    }
}
const MAX_FILE: usize = 32 << 20;
static SERIAL: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);
pub fn save(path: &Path, value: &impl Serialize) -> io::Result<()> {
    let dir = path.parent().unwrap();
    fs::DirBuilder::new()
        .recursive(true)
        .mode(0o700)
        .create(dir)?;
    let data = serde_json::to_vec(value)?;
    if data.len() > MAX_FILE {
        return Err(io::ErrorKind::InvalidData.into());
    }
    let seq = SERIAL.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
    let tmp = path.with_extension(format!("{}-{seq}.tmp", std::process::id()));
    let mut f = fs::OpenOptions::new()
        .write(true)
        .create_new(true)
        .mode(0o600)
        .open(&tmp)?;
    let out = (|| {
        f.write_all(&data)?;
        f.sync_all()?;
        fs::rename(&tmp, path)
    })();
    if out.is_err() {
        let _ = fs::remove_file(tmp);
    }
    out
}
#[derive(Default)]
pub struct Stroke {
    t: f64,
    x: f64,
    y: f64,
    fired: bool,
}
impl Stroke {
    pub fn read(&mut self, t: f64, x: f64, y: f64, phase: usize, c: &Config) -> Option<bool> {
        if phase & 1 != 0 || t - self.t > 0.25 {
            *self = Self::default()
        }
        if phase & (8 | 16 | 32) != 0 {
            *self = Self::default();
            return None;
        }
        self.t = t;
        self.x += x;
        self.y += y;
        if self.fired || self.x.abs().max(self.y.abs()) < c.distance {
            return None;
        }
        self.fired = true;
        (self.y.abs() > self.x.abs()).then_some((self.y > 0.) != c.reverse)
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn renamed_profile_is_exclusive_and_keeps_previous_notes() {
        let root = std::env::temp_dir().join(format!("cove-rebrand-{}", std::process::id()));
        let old = root.join("Cove 2.0 Preview");
        fs::create_dir(&root).unwrap();
        fs::create_dir(root.join("Cove")).unwrap();
        assert_eq!(profile_path(&root), root.join("Cove 2"));
        let lock = lock_profile(&old, std::time::Duration::ZERO).unwrap();
        save(
            &old.join("Notebook.json"),
            &Book {
                notes: "existing".into(),
                ..Default::default()
            },
        )
        .unwrap();
        assert_eq!(
            read::<Book>(&profile_path(&root).join("Notebook.json"))
                .0
                .notes,
            "existing"
        );
        assert!(lock_profile(&profile_path(&root), std::time::Duration::ZERO).is_err());
        drop(lock);
        assert!(lock_profile(&profile_path(&root), std::time::Duration::ZERO).is_ok());
        fs::remove_dir_all(root).unwrap();
    }
    #[test]
    fn gestures() {
        let mut s = Stroke::default();
        let mut c = Config::default();
        assert_eq!(s.read(1., 1., 15., 1, &c), None);
        assert_eq!(s.read(1.1, 1., 14., 4, &c), Some(true));
        assert_eq!(s.read(1.2, 0., -70., 4, &c), None);
        c.reverse = true;
        assert_eq!(s.read(2., 0., 30., 1, &c), Some(false));
        assert_eq!(s.read(3., 44., 10., 1, &c), None)
    }
    #[test]
    fn prefs() {
        let mut c = Config::default();
        c.enabled = [false; 6];
        c.order = [9; 6];
        c.delay = 1999.;
        c.check();
        assert_eq!(c.tabs(), [0]);
        assert_eq!(c.delay, 1200.);
    }
    #[test]
    fn rejects_bad_profile_entries() {
        use std::os::unix::fs::symlink;
        let root = std::env::temp_dir().join(format!("cove-profile-test-{}", std::process::id()));
        fs::create_dir(&root).unwrap();
        let data = root.join("real");
        let link = root.join("link");
        save(&data, &Book::default()).unwrap();
        symlink(&data, &link).unwrap();
        assert!(!read::<Book>(&link).1 && !read::<Book>(&root).1);
        fs::File::create(&data)
            .unwrap()
            .set_len(MAX_FILE as u64 + 1)
            .unwrap();
        assert!(!read::<Book>(&data).1);
        fs::remove_dir_all(&root).unwrap();
    }
    #[test]
    fn private_files() {
        use std::os::unix::fs::PermissionsExt;
        let dir = std::env::temp_dir().join(format!("rust-check-{}", std::process::id()));
        let p = dir.join("sample.json");
        let b = Book {
            notes: "試 👋".into(),
            tasks: vec![("one".into(), true)],
        };
        save(&p, &b).unwrap();
        assert_eq!(
            fs::metadata(&p).unwrap().permissions().mode() & 0o777,
            0o600
        );
        assert_eq!(read::<Book>(&p).0.tasks, b.tasks);
        fs::write(&p, "broken").unwrap();
        assert!(!read::<Book>(&p).1);
        fs::remove_file(&p).unwrap();
        fs::remove_dir(&dir).unwrap()
    }
}
