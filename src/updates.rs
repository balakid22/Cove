use crate::{app::*, motion::*, native::*, net::fetch, ui::*};
use ed25519_dalek::{Signature, VerifyingKey};
use sha2::{Digest, Sha256};
use std::{
    fs,
    os::unix::fs::DirBuilderExt,
    path::{Path, PathBuf},
    process::Command,
};
const KEY: [u8; 32] = [
    202, 18, 27, 205, 253, 6, 165, 174, 45, 83, 73, 23, 196, 156, 230, 125, 1, 95, 243, 93, 22,
    110, 196, 19, 141, 174, 56, 33, 44, 211, 211, 120,
];
const BASE: &str = "https://github.com/balakid22/Cove/releases";
const API: &str = "https://api.github.com/repos/balakid22/Cove/releases?per_page=100";
const APP: &str = "Cove 2.0 Preview.app";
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

        let n = format!("Cove-Preview-{v}-arm64.dmg");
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
                    Some(None) => "No newer preview on this channel.".into(),
                    Some(Some(r)) => {
                        let msg = format!("Cove {} Preview is available.", r.ver);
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
            "Cove Preview update",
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
                if self.lab.dirty || self.lab.shelf.sensitive() {
                    u.status = "Finish saving and remove temporary attachments first.".into()
                } else if !u.confirm {
                    u.confirm = true
                } else {
                    u.busy = true;
                    u.confirm = false;
                    u.status = "Downloading and verifying the preview update…".into();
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
fn validate(path: &Path, r: &Release) -> Option<()> {
    let plist = path.join("Contents/Info.plist");
    if path.canonicalize().ok()? != path
        || !fs::symlink_metadata(path.join("Contents/MacOS/CovePreview"))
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
        || field("CFBundleExecutable") != "CovePreview"
        || field("CFBundleShortVersionString") != r.ver
        || field("CoveUpdatePublicKey") != "yhIbzf0Gpa4tU0kXxJzmfQFf810WbsQTja44ISzT03g="
        || field("CFBundleVersion").parse::<u32>().ok()? <= string(m!(m!(cls("NSBundle"),"mainBundle"),"objectForInfoDictionaryKey:",ns("CFBundleVersion")=>Id)).parse::<u32>().ok()?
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
impl Staged {
    fn activate(mut self) -> bool {
        use std::{ffi::CString, os::unix::ffi::OsStrExt};
        extern "C" {
            fn renamex_np(a: *const i8, b: *const i8, f: u32) -> i32;
        }
        let from = CString::new(self.ready.as_os_str().as_bytes()).unwrap();
        let dst = CString::new(self.dst.as_os_str().as_bytes()).unwrap();
        let swap = || unsafe { renamex_np(from.as_ptr(), dst.as_ptr(), 2) == 0 };
        if !swap() {
            return false;
        }
        self.keep = true;
        if !run("/usr/bin/open", &["-n", self.dst.to_str().unwrap()]) {
            self.keep = !swap();
            return false;
        }
        true
    }
}
fn stage(r: &Release) -> Option<Staged> {
    let dst = std::env::current_exe()
        .ok()?
        .canonicalize()
        .ok()?
        .ancestors()
        .nth(3)?
        .to_path_buf();
    if dst.file_name()? != APP || dst.parent()?.file_name()? != "Applications" {
        return None;
    }
    let url = format!("{BASE}/download/v{0}/Cove-Preview-{0}-arm64.dmg", r.ver);
    let sig = fetch(&format!("{url}.sig"), 64, false)?;
    let v = fetch(&url, r.size, false)?;
    if v.len() != r.size || !valid(&v, &sig, r.digest.as_deref()) {
        return None;
    }
    let dir = dst.parent()?.join(format!(
        ".CovePreview-{}",
        string(m!(m!(cls("NSUUID"), "UUID"), "UUIDString"))
    ));
    fs::DirBuilder::new().mode(0o700).create(&dir).ok()?;
    let mut out = Staged {
        ready: dir.join(APP),
        dir,
        dst,
        keep: false,
    };
    let dmg = out.dir.join("Rust.dmg");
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
    let copied =
        validate(&img, r).is_some() && run("/usr/bin/ditto", &[img.to_str()?, out.ready.to_str()?]);
    if !run("/usr/bin/hdiutil", &["detach", volume]) {
        return None;
    }
    out.keep = false;
    fs::remove_file(dmg).ok()?;
    if !copied {
        return None;
    }
    validate(&out.ready, r)?;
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
    #[test]
    fn channel() {
        let j=br#"[{"tag_name":"v2.0.1","prerelease":true,"draft":false,"assets":[{"name":"Cove-2.0.1-arm64.dmg","state":"uploaded","size":1234}]},{"tag_name":"v1.0.0/../../","draft":false,"prerelease":false}]"#;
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
            ver: "2.0.1".into(),
            size: 8192,
            digest: None,
        });
        self.notice_tick();
        assert!(self.panel.notice)
    }
}
#[cfg(test)]
mod preview_tests {
    use super::*;
    #[test]
    fn release_priority_and_channel() {
        use serde_json::json;
        let make = |v: &str| {
            json!({"tag_name":format!("v{v}"),"draft":false,"prerelease":false,"assets":[
        {"name":format!("Cove-Preview-{v}-arm64.dmg"),"state":"uploaded","size":1234},
        {"name":format!("Cove-Preview-{v}-arm64.dmg.sig"),"state":"uploaded","size":64}]})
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
    fn preview_only() {
        let j=br#"[{"tag_name":"v2.0.1","draft":false,"prerelease":true,"assets":[{"name":"Cove-Preview-2.0.1-arm64.dmg","state":"uploaded","size":8192},{"name":"Cove-Preview-2.0.1-arm64.dmg.sig","state":"uploaded","size":64}]}]"#;
        assert_eq!(parse(j, true).unwrap().unwrap().size, 8192)
    }
}
