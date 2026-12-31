// Private macOS arm64 bridge. Native objects are touched on the main thread.
// There is no Objective-C or C compilation step. Each send names its full ABI.
use crate::motion::*;
use std::ffi::{c_char, c_void, CString};
pub type Id = *mut c_void;
pub const NIL: Id = std::ptr::null_mut();
#[link(name = "AppKit", kind = "framework")]
extern "C" {}
#[link(name = "Foundation", kind = "framework")]
extern "C" {
    pub static NSRunLoopCommonModes: Id;
}
#[link(name = "QuartzCore", kind = "framework")]
extern "C" {
    fn CACurrentMediaTime() -> f64;
}
#[link(name = "objc")]
extern "C" {
    fn objc_getClass(s: *const c_char) -> Id;
    fn objc_allocateClassPair(base: Id, name: *const c_char, extra: usize) -> Id;
    fn objc_registerClassPair(c: Id);
    fn class_addMethod(c: Id, s: Id, imp: *const (), types: *const c_char) -> bool;
    pub fn sel_registerName(s: *const c_char) -> Id;
    pub fn objc_msgSend();
    fn objc_autoreleasePoolPush() -> Id;
    fn objc_autoreleasePoolPop(pool: Id);
    static mach_task_self_: u32;
    fn task_info(task: u32, flavor: u32, data: *mut u32, count: *mut u32) -> i32;
    fn getrusage(who: i32, data: *mut i64) -> i32;
}
macro_rules! sel {
    ($name:literal) => {{
        $crate::native::selector(concat!($name, "\0").as_bytes())
    }};
}
macro_rules! m {
    ($to:expr,$name:literal $(,$a:expr=>$t:ty)* ; $r:ty) => {{
        let receiver: $crate::native::Id=$to;
        let selector=sel!($name);
        #[allow(unused_unsafe)]
        let func:unsafe extern "C" fn($crate::native::Id,$crate::native::Id,$($t),*)->$r =
            unsafe {std::mem::transmute($crate::native::objc_msgSend as *const ())};
        #[allow(unused_unsafe)]
        unsafe {func(receiver,selector,$($a),*)}
    }};
    ($to:expr,$name:literal $(,$a:expr=>$t:ty)*) => {m!($to,$name $(,$a=>$t)* ; $crate::native::Id)};
}
macro_rules! v { ($to:expr,$name:literal $(,$a:expr=>$t:ty)*) => {m!($to,$name $(,$a=>$t)* ; ())} }
pub fn selector(name: &'static [u8]) -> Id {
    assert_eq!(name.last(), Some(&0));
    unsafe { sel_registerName(name.as_ptr().cast()) }
}
pub fn cls(name: &str) -> Id {
    let c = unsafe { objc_getClass(CString::new(name).unwrap().as_ptr()) };
    assert!(!c.is_null(), "Missing system class {name}");
    c
}
pub fn make_class(
    base: &str,
    name: &str,
    methods: &[(Id, *const (), &'static std::ffi::CStr)],
) -> Id {
    unsafe {
        let c = objc_allocateClassPair(cls(base), CString::new(name).unwrap().as_ptr(), 0);
        assert!(!c.is_null());
        for &(s, f, t) in methods {
            assert!(class_addMethod(c, s, f, t.as_ptr()));
        }
        objc_registerClassPair(c);
        c
    }
}
pub struct Pool(Id);
impl Pool {
    pub fn new() -> Self {
        Self(unsafe { objc_autoreleasePoolPush() })
    }
}
impl Drop for Pool {
    fn drop(&mut self) {
        unsafe { objc_autoreleasePoolPop(self.0) }
    }
}
pub fn ns(s: &str) -> Id {
    let text =
        CString::new(s).unwrap_or_else(|_| CString::new(s.replace(char::from(0), "�")).unwrap());
    m!(cls("NSString"),"stringWithUTF8String:",text.as_ptr()=>*const c_char)
}
pub fn now() -> f64 {
    unsafe { CACurrentMediaTime() }
}
pub fn cpu() -> f64 {
    // Darwin timeval consists of a 64-bit seconds value, 32-bit usec and padding.
    let mut r = [0i64; 32];
    assert_eq!(unsafe { getrusage(0, r.as_mut_ptr()) }, 0);
    (r[0] + r[2]) as f64 * 1000. + ((r[1] as i32) + (r[3] as i32)) as f64 / 1000.
}
pub fn memory() -> (f64, f64) {
    // TASK_VM_INFO, revision 1 or later. Interpret offsets in units of 8 bytes.
    let mut buf = [0u64; 128];
    let mut count = 256;
    assert_eq!(
        unsafe { task_info(mach_task_self_, 22, buf.as_mut_ptr().cast(), &mut count) },
        0
    );
    assert!(count >= 38);
    (buf[18] as f64 / 1048576., buf[2] as f64 / 1048576.)
}
pub fn frame(view: Id) -> Rect {
    m!(view,"frame";Rect)
}
pub fn set_frame(view: Id, r: Rect) {
    if frame(view) != r {
        v!(view,"setFrame:",r=>Rect)
    }
}
pub fn run_for(seconds: f64) {
    let _pool = Pool::new();
    let end = m!(cls("NSDate"),"dateWithTimeIntervalSinceNow:",seconds=>f64);
    v!(m!(cls("NSRunLoop"),"mainRunLoop"),"runUntilDate:",end=>Id);
}
pub fn screenshot(view: Id, path: &str) {
    v!(view, "layoutSubtreeIfNeeded");
    let b = m!(view,"bounds";Rect);
    let bitmap = m!(view,"bitmapImageRepForCachingDisplayInRect:",b=>Rect);
    assert!(!bitmap.is_null());
    v!(view,"cacheDisplayInRect:toBitmapImageRep:",b=>Rect,bitmap=>Id);
    let props = m!(cls("NSDictionary"), "dictionary");
    let data = m!(bitmap,"representationUsingType:properties:",4usize=>usize,props=>Id);
    assert!(m!(data,"writeToFile:atomically:",ns(path)=>Id,true=>bool;bool));
}
pub fn string(s: Id) -> String {
    let p = m!(s,"UTF8String";*const c_char);
    if p.is_null() {
        String::new()
    } else {
        unsafe { std::ffi::CStr::from_ptr(p) }
            .to_string_lossy()
            .into_owned()
    }
}
pub fn array(items: &[Id]) -> Id {
    m!(cls("NSArray"),"arrayWithObjects:count:",items.as_ptr()=>*const Id,items.len()=>usize)
}
pub fn each(a: Id) -> impl Iterator<Item = Id> {
    (0..m!(a,"count";usize)).map(move |i| m!(a,"objectAtIndex:",i=>usize))
}
pub fn dict(entries: &[(&str, Id)]) -> Id {
    let d = m!(cls("NSMutableDictionary"), "dictionary");
    for &(k, v) in entries {
        if !v.is_null() {
            v!(d,"setObject:forKey:",v=>Id,ns(k)=>Id)
        }
    }
    d
}
pub fn number(n: usize) -> Id {
    m!(cls("NSNumber"),"numberWithUnsignedInteger:",n=>usize)
}
pub fn data(bytes: &[u8]) -> Id {
    m!(cls("NSData"),"dataWithBytes:length:",bytes.as_ptr()=>*const u8,bytes.len()=>usize)
}
pub fn bytes(d: Id, limit: usize) -> Vec<u8> {
    let n = m!(d,"length";usize);
    if n == 0 || n > limit {
        return vec![];
    }
    let p = m!(d,"bytes";*const u8);
    if p.is_null() {
        return vec![];
    }
    unsafe { std::slice::from_raw_parts(p, n) }.to_vec()
}
pub fn retain(p: Id) -> Id {
    m!(p, "retain")
}
pub fn release(p: Id) {
    v!(p, "release")
}
pub fn file(p: &std::path::Path) -> Id {
    m!(cls("NSURL"),"fileURLWithPath:",ns(&p.to_string_lossy())=>Id)
}
pub fn workspace() -> Id {
    m!(cls("NSWorkspace"), "sharedWorkspace")
}
pub fn activate() {
    v!(m!(cls("NSApplication"),"sharedApplication"),"activateIgnoringOtherApps:",true=>bool)
}
pub fn open(url: &str) {
    m!(workspace(),"openURL:",m!(cls("NSURL"),"URLWithString:",ns(url)=>Id)=>Id;bool);
}
pub fn clear(parent: Id) {
    let children = m!(m!(parent, "subviews"), "copy");
    for v in each(children) {
        v!(v, "removeFromSuperview")
    }
    release(children)
}
pub fn respond(obj: Id, sel: Id) -> bool {
    m!(obj,"respondsToSelector:",sel=>Id;bool)
}
pub fn timer(t: f64, target: Id, sel: Id, repeat: bool) -> Id {
    let a = m!(cls("NSTimer"),"timerWithTimeInterval:target:selector:userInfo:repeats:",t=>f64,target=>Id,sel=>Id,NIL=>Id,repeat=>bool);
    v!(m!(cls("NSRunLoop"),"mainRunLoop"),"addTimer:forMode:",a=>Id,unsafe{NSRunLoopCommonModes}=>Id);
    a
}
