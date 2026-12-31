use crate::{app::*, motion::*, native::*, net::fetch, ui::*};
use ed25519_dalek::{Signature, VerifyingKey};
use sha2::{Digest, Sha256};
use std::{
    fs,
    os::unix::fs::DirBuilderExt,
    os::unix::fs::MetadataExt,
    path::{Path, PathBuf},
    process::Command,
    time::{Duration, Instant},
};
const KEY: [u8; 32] = [
    202, 18, 27, 205, 253, 6, 165, 174, 45, 83, 73, 23, 196, 156, 230, 125, 1, 95, 243, 93, 22,
    110, 196, 19, 141, 174, 56, 33, 44, 211, 211, 120,
];
const BASE: &str = "https://github.com/balakid22/Cove/releases";
const API: &str = "https://api.github.com/repos/balakid22/Cove/releases?per_page=100";
const APP: &str = "Cove.app";
const LEGACY: &str = "Cove 2.0 Preview.app";
const EXCLUSIVE: u32 = 4; // macOS RENAME_EXCL, never overwrite an existing Cove.app
const IMAGE: &str = "Cove.dmg";
fn version(s: &str) -> Option<[u32; 3]> {
    let v: Vec<_> = s
        .split('.')
        .map(|x| x.parse::<u32>().ok().filter(|v| v.to_string() == x))
        .collect::<Option<_>>()?;
    v.try_into().ok()
}
#[derive(Clone)]
struct Release {
    ver: String,
    size: usize,
    digest: Option<String>,
}
fn parse(bytes: &[u8], beta: bool) -> Option<Option<Release>> {
    let a: serde_json::Value = serde_json::from_slice(bytes).ok()?;
    let mut out = None;
    let mut current = version(env!("CARGO_PKG_VERSION"))?;
    for row in a.as_array()? {
        if row["draft"] != false || (!beta && row["prerelease"] != false) {
            continue;
        }
        let Some(v) = row["tag_name"].as_str().and_then(|s| s.strip_prefix('v')) else {
            continue;
        };
        let Some(key) = version(v) else { continue };
        if key <= current {
            continue;
        }

        let n = IMAGE;
        let mut r = Release {
            ver: v.into(),
            size: 0,
            digest: None,
        };
        let mut signed = false;
        for item in row["assets"].as_array().into_iter().flatten() {
            if item["state"] != "uploaded" {
                continue;
            }
            let len = item["size"].as_u64().unwrap_or(0) as usize;
            if item["name"] == n && len > 0 && len <= 32 << 20 {
                r.size = len;
                r.digest = item["digest"].as_str().map(String::from)
            }
            if item["name"] == format!("{n}.sig") && len == 64 {
                signed = true
            }
        }
        if !signed || r.size == 0 {
            continue;
        }
        current = key;
        out = Some(r)
    }
    Some(out)
}
fn valid(bytes: &[u8], sig: &[u8], digest: Option<&str>) -> bool {
    let Ok(key) = VerifyingKey::from_bytes(&KEY) else {
        return false;
    };
    let Ok(s) = Signature::from_slice(sig) else {
        return false;
    };
    key.verify_strict(bytes, &s).is_ok()
        && digest.is_none_or(|d| d == format!("sha256:{:x}", Sha256::digest(bytes)))
}
#[derive(Default)]
pub struct Updates {
    pub status: String,
    pub confirm: bool,
    pub expires: f64,
    release: Option<Release>,
    pub(crate) pending: bool,
    busy: bool,
    pub checking: bool,
    rev: u64,
}
impl Updates {
    pub fn clear(&mut self) {
        if !self.busy {
            self.rev += 1;
            self.checking = false;
            self.status.clear();
            self.confirm = false;
            self.pending = false;
            self.release = None
        }
    }
    pub fn installable(&self) -> bool {
        !self.busy && self.release.as_ref().is_some_and(|r| r.size != 0)
    }
}
impl Scene {
    pub fn check_update(&mut self, startup: bool) {
        if self.lab.fixture || self.lab.updates.busy || self.lab.updates.checking {
            return;
        }
        self.dismiss();
        let u = &mut self.lab.updates;
        u.clear();
        let id = u.rev;
        u.checking = true;
        u.status = "Checking GitHub…".into();
        let beta = self.lab.cfg.beta;
        self.settings_refresh();
        std::thread::spawn(move || {
            let result = fetch(API, 4 << 20, false).and_then(|a| parse(&a, beta));
            post(move |s| {
                let u = &mut s.lab.updates;
                if id != u.rev {
                    return;
                }
                u.checking = false;
                u.status = match result {
                    None => "GitHub unavailable. Try again later.".into(),
                    Some(None) => "Cove is up to date.".into(),
                    Some(Some(r)) => {
                        let msg = format!("Cove {} is available.", r.ver);
                        u.pending = startup;
                        u.release = Some(r);
                        msg
                    }
                };
                s.settings_refresh();
                s.notice_tick()
            })
        });
    }
    pub fn dismiss(&mut self) {
        if self.panel.notice {
            self.panel.notice = false;
            self.refresh()
        }
    }
    pub fn notice_tick(&mut self) {
        if self.panel.notice {
            if frame(self.panel.win).contains(m!(cls("NSEvent"),"mouseLocation";Point)) {
                self.lab.updates.expires = now() + 8.
            }
            if self.lab.updates.expires <= now() {
                self.dismiss()
            }
            return;
        }
        if self.open || !self.link.is_null() || self.held() || !self.lab.updates.pending {
            return;
        }
        let u = &mut self.lab.updates;
        let Some(_) = &u.release else { return };
        u.pending = false;
        u.expires = now() + 8.;
        self.cancel_wait();
        let p = self.panel.notice_view;
        clear(p);
        let c = self.lab.cfg.accent();
        symbol(p, rect(9., 7., 40., 42.), "arrow.down.circle.fill", 21., c);
        let r = self.lab.updates.release.as_ref().unwrap();
        label(
            p,
            rect(50., 26., 174., 20.),
            &format!("Cove {} available", r.ver),
            13.,
            0.28,
            WHITE,
            false,
        );
        label(
            p,
            rect(50., 9., 175., 17.),
            "Cove update",
            11.,
            0.,
            MUTED,
            false,
        );
        button(p, rect(232., 14., 65., 28.), self.target, 72, "View");
        button(p, rect(301., 14., 32., 28.), self.target, 73, "×");
        self.panel.notice = true;
        self.refresh()
    }
    pub fn update_action(&mut self, k: usize) {
        match k {
            70 => self.check_update(false),
            71 => open(
                &self
                    .lab
                    .updates
                    .release
                    .as_ref()
                    .map(|r| format!("{BASE}/tag/v{}", r.ver))
                    .unwrap_or_else(|| BASE.into()),
            ),
            72 => {
                self.dismiss();
                self.open_settings(5)
            }
            73 => self.dismiss(),
            74 if !self.lab.fixture && self.lab.updates.installable() => {
                self.flush();
                let u = &mut self.lab.updates;
                if running_bundle().is_some_and(|p| {
                    p.ends_with(LEGACY) && p.with_file_name(APP).try_exists().unwrap_or(true)
                }) {
                    u.status =
                        "Back up and move the other Cove.app out of Applications first.".into();
                } else if self.lab.dirty || self.lab.shelf.sensitive() {
                    u.status = "Finish saving and remove temporary attachments first.".into()
                } else if !u.confirm {
                    u.confirm = true
                } else {
                    u.busy = true;
                    u.confirm = false;
                    u.status = "Downloading and verifying the update…".into();
                    let r = u.release.clone().unwrap();
                    std::thread::spawn(move || {
                        let _pool = Pool::new();
                        let result = stage(&r);
                        post(move |s| {
                            s.flush();
                            let ok = !s.lab.shelf.sensitive()
                                && !s.lab.dirty
                                && result.is_some_and(|x| x.activate());
                            if ok {
                                request_quit()
                            } else {
                                s.lab.updates.busy = false;
                                s.lab.updates.status =
                                    "Couldn’t safely install. Check location and signature.".into();
                                s.settings_refresh()
                            }
                        })
                    });
                }
                self.settings_refresh()
            }
            _ => (),
        }
    }
}
fn run(binary: &str, args: &[&str]) -> bool {
    Command::new(binary)
        .args(args)
        .output()
        .is_ok_and(|v| v.status.success())
}
fn validate(path: &Path, r: &Release, installed_build: u32) -> Option<()> {
    let plist = path.join("Contents/Info.plist");
    if path.file_name()? != APP
        || path.canonicalize().ok()? != path
        || !fs::symlink_metadata(&plist).ok()?.is_file()
        || !fs::symlink_metadata(path.join("Contents/MacOS/Cove"))
            .ok()?
            .is_file()
    {
        return None;
    }
    let info = m!(cls("NSDictionary"),"dictionaryWithContentsOfFile:",ns(plist.to_str()?)=>Id);
    let field = |k: &str| {
        let x = m!(info,"objectForKey:",ns(k)=>Id);
        if m!(x,"isKindOfClass:",cls("NSString")=>Id;bool) {
            string(x)
        } else {
            String::new()
        }
    };
    if field("CFBundleIdentifier") != "local.cove.preview2"
        || field("CFBundleName") != "Cove"
        || field("CFBundleDisplayName") != "Cove"
        || field("CFBundleExecutable") != "Cove"
        || field("CFBundleShortVersionString") != r.ver
        || field("CoveUpdatePublicKey") != "yhIbzf0Gpa4tU0kXxJzmfQFf810WbsQTja44ISzT03g="
        || field("CFBundleVersion").parse::<u32>().ok()? <= installed_build
    {
        return None;
    }
    #[repr(C)]
    struct OS(isize, isize, isize);
    let ver: Vec<isize> = field("LSMinimumSystemVersion")
        .split('.')
        .map(str::parse)
        .collect::<Result<_, _>>()
        .ok()?;
    if !(2..=3).contains(&ver.len())
        || !m!(m!(cls("NSProcessInfo"),"processInfo"),"isOperatingSystemAtLeastVersion:",OS(ver[0],ver[1],*ver.get(2).unwrap_or(&0))=>OS;bool)
    {
        return None;
    }
    if !run(
        "/usr/bin/codesign",
        &["--verify", "--deep", "--strict", path.to_str()?],
    ) {
        return None;
    }
    Some(())
}
struct Staged {
    dir: PathBuf,
    dst: PathBuf,
    original: (u64, u64),
    ready: PathBuf,
    keep: bool,
}
impl Drop for Staged {
    fn drop(&mut self) {
        if !self.keep {
            let _ = fs::remove_dir_all(&self.dir);
        }
    }
}
// The app can be replaced while a download is in flight. Never replace
// another bundle moved to the same path after the update started.
fn identity(path: &Path) -> Option<(u64, u64)> {
    let m = fs::symlink_metadata(path).ok()?;
    m.is_dir().then_some((m.dev(), m.ino()))
}
fn running_bundle() -> Option<PathBuf> {
    let exe = std::env::current_exe().ok()?.canonicalize().ok()?;
    Some(exe.ancestors().nth(3)?.to_owned())
}
// "open" can succeed without starting a new instance. The incoming process
// holds a shared lock on the *new* bundle before waiting for the old profile.
// No user-controlled file paths or commands are passed to either process.
pub fn signal_start() -> Option<fs::File> {
    let path = running_bundle()?;
    if path.file_name()? != APP {
        return None;
    }
    let file = fs::File::open(path).ok()?;
    file.lock_shared().ok()?;
    Some(file)
}
fn launch(path: &Path) -> bool {
    let Ok(probe) = fs::File::open(path) else {
        return false;
    };
    if probe.try_lock().is_err() || probe.unlock().is_err() {
        return false;
    }
    if !run(
        "/usr/bin/open",
        &["-n", path.to_str().unwrap(), "--args", "--cove-update"],
    ) {
        return false;
    }
    let deadline = Instant::now() + Duration::from_secs(4);
    while Instant::now() < deadline {
        match probe.try_lock() {
            Err(fs::TryLockError::WouldBlock) => return true,
            Ok(()) if probe.unlock().is_ok() => std::thread::sleep(Duration::from_millis(25)),
            _ => return false,
        }
    }
    false
}
fn rename(a: &Path, b: &Path, flags: u32) -> bool {
    use std::{ffi::CString, os::unix::ffi::OsStrExt};
    extern "C" {
        fn renamex_np(a: *const i8, b: *const i8, flags: u32) -> i32;
    }
    let Ok(a) = CString::new(a.as_os_str().as_bytes()) else {
        return false;
    };
    let Ok(b) = CString::new(b.as_os_str().as_bytes()) else {
        return false;
    };
    unsafe { renamex_np(a.as_ptr(), b.as_ptr(), flags) == 0 }
}
const SWAP: u32 = 2;
impl Staged {
    fn activate(self) -> bool {
        self.replace(launch)
    }
    fn replace(mut self, start: impl FnOnce(&Path) -> bool) -> bool {
        if identity(&self.dst) != Some(self.original) || !rename(&self.ready, &self.dst, SWAP) {
            return false;
        }
        self.keep = true;
        // 2.0.0 insists on the original bundle path and executable. Make the
        // final move exclusive even if a second app has appeared since check.
        if self.dst.ends_with(LEGACY) && identity(&self.ready) == Some(self.original) {
            let target = self.dst.with_file_name(APP);
            if rename(&self.dst, &target, EXCLUSIVE) {
                if start(&target) {
                    return true;
                }
                if !rename(&target, &self.dst, EXCLUSIVE) {
                    // Preserve both versions if someone filled the vacated path.
                    return false;
                }
            }
            self.keep = !rename(&self.ready, &self.dst, SWAP);
            return false;
        }
        if identity(&self.ready) != Some(self.original) || !start(&self.dst) {
            self.keep = !rename(&self.ready, &self.dst, SWAP);
            return false;
        }
        true
    }
}
fn stage(r: &Release) -> Option<Staged> {
    let dst = running_bundle()?;
    if !matches!(dst.file_name()?.to_str()?, APP | LEGACY)
        || dst.parent()?.file_name()? != "Applications"
    {
        return None;
    }
    let original = identity(&dst)?;
    let installed_build = string(m!(m!(cls("NSBundle"),"mainBundle"),"objectForInfoDictionaryKey:",ns("CFBundleVersion")=>Id)).parse::<u32>().ok()?;
    let url = format!("{BASE}/download/v{}/{IMAGE}", r.ver);
    let sig = fetch(&format!("{url}.sig"), 64, false)?;
    let v = fetch(&url, r.size, false)?;
    prepare(r, &sig, &v, dst, original, installed_build)
}
fn prepare(
    r: &Release,
    sig: &[u8],
    v: &[u8],
    dst: PathBuf,
    original: (u64, u64),
    installed_build: u32,
) -> Option<Staged> {
    if v.len() != r.size || !valid(v, sig, r.digest.as_deref()) {
        return None;
    }
    let dir = dst.parent()?.join(format!(
        ".Cove-{}",
        string(m!(m!(cls("NSUUID"), "UUID"), "UUIDString"))
    ));
    fs::DirBuilder::new().mode(0o700).create(&dir).ok()?;
    let mut out = Staged {
        ready: dir.join(APP),
        dir,
        dst,
        original,
        keep: false,
    };
    let dmg = out.dir.join(IMAGE);
    let mnt = out.dir.join("image");
    fs::write(&dmg, v).ok()?;
    fs::create_dir(&mnt).ok()?;
    let volume = mnt.to_str()?;
    let img = path_for(&mnt)?;
    if !run(
        "/usr/bin/hdiutil",
        &[
            "attach",
            "-readonly",
            "-nobrowse",
            "-noautoopen",
            "-mountpoint",
            volume,
            dmg.to_str()?,
        ],
    ) {
        return None;
    }
    out.keep = true;
    let copied = validate(&img, r, installed_build).is_some()
        && run("/usr/bin/ditto", &[img.to_str()?, out.ready.to_str()?]);
    if !run("/usr/bin/hdiutil", &["detach", volume]) {
        return None;
    }
    out.keep = false;
    fs::remove_file(dmg).ok()?;
    if !copied {
        return None;
    }
    validate(&out.ready, r, installed_build)?;
    Some(out)
}
fn path_for(dir: &Path) -> Option<PathBuf> {
    let p = dir.join(APP);
    p.to_str()?;
    Some(p)
}
#[cfg(test)]
mod tests {
    use super::*;
    fn temporary_root() -> PathBuf {
        let root = std::env::temp_dir().canonicalize().unwrap().join(format!(
            "cove-qa-{}",
            string(m!(m!(cls("NSUUID"), "UUID"), "UUIDString"))
        ));
        fs::DirBuilder::new().mode(0o700).create(&root).unwrap();
        root
    }
    #[test]
    fn restore_after_failed_launch_and_preserve_unrelated_copies() {
        let _pool = Pool::new();
        let root = temporary_root();
        let dst = root.join(APP);
        fs::create_dir(&dst).unwrap();
        let original = identity(&dst).unwrap();
        let make = || {
            let dir = root.join("staged");
            let ready = dir.join(APP);
            fs::create_dir_all(&ready).unwrap();
            Staged {
                dir,
                ready,
                original,
                dst: dst.clone(),
                keep: false,
            }
        };
        let first = make();
        let candidate = identity(&first.ready);
        assert!(!first.replace(|path| {
            assert_eq!(identity(path), candidate);
            false
        }));
        assert_eq!(identity(&dst), Some(original));
        let replaced = make();
        fs::rename(&dst, root.join("moved")).unwrap();
        fs::create_dir(&dst).unwrap();
        let other = identity(&dst);
        assert!(!replaced.replace(|_| panic!("wrong app")));
        assert_eq!(identity(&dst), other);
        fs::remove_dir_all(root).unwrap();
    }
    #[test]
    fn transition_never_overwrites_another_cove() {
        let _pool = Pool::new();
        let root = temporary_root();
        let dst = root.join(LEGACY);
        let target = root.join(APP);
        fs::create_dir(&dst).unwrap();
        fs::create_dir(&target).unwrap();
        let original = identity(&dst).unwrap();
        let unrelated = identity(&target);
        let make = || {
            let dir = root.join("staged");
            let ready = dir.join(APP);
            fs::create_dir_all(&ready).unwrap();
            Staged {
                dir,
                ready,
                dst: dst.clone(),
                original,
                keep: false,
            }
        };
        assert!(!make().replace(|_| panic!("must not start")));
        assert_eq!(identity(&target), unrelated);
        assert_eq!(identity(&dst), Some(original));
        fs::remove_dir(&target).unwrap();
        assert!(!make().replace(|p| {
            assert_eq!(p, target);
            false
        }));
        assert!(!target.exists());
        assert_eq!(identity(&dst), Some(original));
        let next = make();
        let new_id = identity(&next.ready);
        let old = next.ready.clone();
        assert!(next.replace(|p| p == target));
        assert!(!dst.exists());
        assert_eq!(identity(&target), new_id);
        assert_eq!(identity(&old), Some(original));
        fs::remove_dir_all(root).unwrap();
    }
    #[test]
    fn signed_release_staging() {
        let Some(path) = std::env::var_os("COVE_TEST_DMG") else {
            return;
        };
        let _pool = Pool::new();
        let bytes = fs::read(&path).unwrap();
        let mut sig = path;
        sig.push(".sig");
        let signature = fs::read(sig).unwrap();
        let root = temporary_root();
        let dst = root.join(APP);
        fs::create_dir(&dst).unwrap();
        let original = identity(&dst).unwrap();
        let r = Release {
            ver: "2.0.2".to_owned(),
            size: bytes.len(),
            digest: Some(format!("sha256:{:x}", Sha256::digest(&bytes))),
        };
        let stage = prepare(&r, &signature, &bytes, dst.clone(), original, 0)
            .expect("signed image should mount, validate, copy and detach");
        assert!(validate(&stage.ready, &r, u32::MAX).is_none());
        let wrong = Release {
            ver: "0.0.0".into(),
            ..r.clone()
        };
        assert!(validate(&stage.ready, &wrong, 0).is_none());
        let backup = stage.ready.clone();
        assert!(stage.replace(|path| validate(path, &r, 0).is_some()));
        assert_eq!(identity(&backup), Some(original));
        assert_ne!(identity(&dst), Some(original));
        fs::remove_dir_all(root).unwrap();
    }
    #[test]
    fn channel() {
        let j=br#"[{"tag_name":"v2.7.1","prerelease":true,"draft":false,"assets":[{"name":"Cove-2.7.1-arm64.dmg","state":"uploaded","size":1234}]},{"tag_name":"v1.0.0/../../","draft":false,"prerelease":false}]"#;
        assert!(parse(j, false).unwrap().is_none());
        assert!(parse(j, true).unwrap().is_none())
    }
    #[test]
    fn signature() {
        // A checkout need not contain an installer. For a release audit, set
        // COVE_TEST_DMG to the downloaded image and put its .sig beside it.
        if let Some(path) = std::env::var_os("COVE_TEST_DMG") {
            let mut bytes = fs::read(&path).expect("read COVE_TEST_DMG");
            let mut sig_path = path;
            sig_path.push(".sig");
            let sig = fs::read(sig_path).expect("read the matching .sig");
            assert!(valid(&bytes, &sig, None));
            let digest = format!("sha256:{:x}", Sha256::digest(&bytes));
            assert!(valid(&bytes, &sig, Some(&digest)));
            assert!(!valid(&bytes, &sig, Some("sha256:wrong")));
            bytes[0] ^= 1;
            assert!(!valid(&bytes, &sig, None));
        }
        assert!(!valid(b"sample", &[0; 64], None))
    }
}

impl Scene {
    pub fn updates_fixture(&mut self) {
        assert!(self.lab.fixture);
        self.lab.updates.pending = true;
        self.lab.updates.release = Some(Release {
            ver: "2.1.0".into(),
            size: 8192,
            digest: None,
        });
        self.notice_tick();
        assert!(self.panel.notice)
    }
}
#[cfg(test)]
mod release_tests {
    use super::*;
    #[test]
    fn release_priority_and_channel() {
        use serde_json::json;
        let make = |v: &str| {
            json!({"tag_name":format!("v{v}"),"draft":false,"prerelease":false,"assets":[
        {"name":"Cove.dmg","state":"uploaded","size":1234},
        {"name":"Cove.dmg.sig","state":"uploaded","size":64}]})
        };
        let mut missing = make("2.4.0");
        missing["assets"][1]["size"] = json!(0);
        let mut draft = make("2.3.0");
        draft["draft"] = json!(true);
        let mut beta = make("2.2.0");
        beta["prerelease"] = json!(true);
        let mut huge = make("2.5.0");
        huge["assets"][0]["size"] = json!(100000000);
        let feed = serde_json::to_vec(&[huge, missing, draft, beta, make("2.1.0"), make("2.0.0")])
            .unwrap();
        assert_eq!(parse(&feed, true).unwrap().unwrap().ver, "2.2.0");
        assert_eq!(parse(&feed, false).unwrap().unwrap().ver, "2.1.0");
        assert!(parse(b"oops", true).is_none());
        assert!(version("2.3.4-rc1").is_none());
    }
    #[test]
    fn reject_legacy_assets() {
        let j=br#"[{"tag_name":"v2.7.1","draft":false,"prerelease":true,"assets":[{"name":"Cove-Preview-2.7.1-arm64.dmg","state":"uploaded","size":8192},{"name":"Cove-Preview-2.7.1-arm64.dmg.sig","state":"uploaded","size":64}]}]"#;
        assert!(parse(j, true).unwrap().is_none())
    }
}
