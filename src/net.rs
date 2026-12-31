//! Bounded HTTPS using the operating system transport. Each redirect is
//! checked before starting a new transfer. No cookies, auth or disk cache.
use std::ffi::{c_char, c_void, CStr, CString};
type Handle = *mut c_void;
#[link(name = "curl")]
extern "C" {
    fn curl_global_init(flags: i64) -> i32;
    fn curl_easy_init() -> Handle;
    fn curl_easy_cleanup(h: Handle);
    fn curl_easy_setopt(h: Handle, opt: i32, ...) -> i32;
    fn curl_easy_getinfo(h: Handle, key: i32, ...) -> i32;
    fn curl_easy_perform(h: Handle) -> i32;
}
struct Stream {
    v: Vec<u8>,
    max: usize,
}
unsafe extern "C" fn write(p: *const u8, n: usize, m: usize, ctx: *mut Stream) -> usize {
    let Some(k) = n.checked_mul(m) else { return 0 };
    let s = &mut *ctx;
    if k == 0 || k > s.max - s.v.len() || p.is_null() {
        return 0;
    }
    s.v.extend_from_slice(std::slice::from_raw_parts(p, k));
    k
}
fn allowed(s: &str, art: bool) -> bool {
    if s.len() > 8192 || s.bytes().any(|b| b <= 32 || b >= 127 || b == 92) {
        return false;
    }
    let Some((h, _)) = s.strip_prefix("https://").and_then(|t| t.split_once('/')) else {
        return false;
    };
    let h = h.strip_suffix(":443").unwrap_or(h).to_ascii_lowercase();
    if !h
        .bytes()
        .all(|b| b.is_ascii_alphanumeric() || b == 45 || b == 46)
    {
        return false;
    }
    if art {
        ["scdn.co", "spotifycdn.com", "spotifycdn.net"]
            .iter()
            .any(|d| h == *d || h.ends_with(&format!(".{d}")))
    } else {
        matches!(
            &*h,
            "github.com"
                | "api.github.com"
                | "release-assets.githubusercontent.com"
                | "objects.githubusercontent.com"
        )
    }
}
struct Easy(Handle);
impl Drop for Easy {
    fn drop(&mut self) {
        unsafe { curl_easy_cleanup(self.0) }
    }
}
pub fn fetch(start: &str, max: usize, art: bool) -> Option<Vec<u8>> {
    static INIT: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    if !*INIT.get_or_init(|| unsafe { curl_global_init(3) == 0 }) {
        return None;
    }
    let mut url = start.to_owned();
    for _ in 0..5 {
        if !allowed(&url, art) {
            return None;
        }
        let s = CString::new(url.as_str()).ok()?;
        let mut stream = Stream { v: Vec::new(), max };
        unsafe {
            let h = curl_easy_init();
            if h.is_null() {
                return None;
            }
            let _guard = Easy(h);
            macro_rules! set {
                ($k:expr,$v:expr) => {
                    if curl_easy_setopt(h, $k, $v) != 0 {
                        return None;
                    }
                };
            }
            set!(10002, s.as_ptr());
            set!(10018, concat!("Cove/", env!("CARGO_PKG_VERSION"), "\0").as_ptr());
            set!(99, 1i64);
            set!(78, 8i64);
            set!(13, if art { 15i64 } else { 60i64 });
            set!(30117, max as i64);
            set!(10001, &mut stream as *mut Stream);
            set!(20011, write as *const ());
            if curl_easy_perform(h) != 0 {
                return None;
            }
            let mut code = 0i64;
            curl_easy_getinfo(h, 0x200002, &mut code as *mut i64);
            let info = |k: i32| {
                let mut p: *const c_char = std::ptr::null();
                curl_easy_getinfo(h, k, &mut p as *mut *const c_char);
                if p.is_null() {
                    String::new()
                } else {
                    CStr::from_ptr(p).to_string_lossy().into_owned()
                }
            };
            if code == 200 && (!art || info(0x100012).starts_with("image/")) {
                return Some(stream.v);
            }
            if !matches!(code, 301 | 302 | 303 | 307 | 308) {
                return None;
            }
            url = info(0x10001f);
        }
    }
    None
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn domains() {
        for h in [
            "https://github.com.evil.site/a",
            "https://a@github.com/path",
            "http://github.com/path",
            "https://github.com:8443/a",
            "https://scdn.co@attacker/a",
            "https://evilscdn.co/a",
        ] {
            assert!(!allowed(h, false) && !allowed(h, true))
        }
        assert!(allowed("https://i.scdn.co/image/123", true));
        assert!(allowed("https://api.github.com/repos", false));
    }
    #[test]
    fn bounded() {
        let mut s = Stream { v: vec![], max: 3 };
        unsafe {
            assert_eq!(write(b"1234".as_ptr(), 1, 4, &mut s), 0);
            assert_eq!(write(b"123".as_ptr(), 1, 3, &mut s), 3);
            assert_eq!(write(b"1".as_ptr(), 1, 1, &mut s), 0)
        }
    }
}
