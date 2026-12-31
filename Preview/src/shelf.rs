use crate::{app::*, lab::*, motion::*, native::*, ui::*};
use block2::RcBlock;
use std::{
    collections::HashSet,
    fs,
    os::unix::fs::{DirBuilderExt, MetadataExt},
    path::{Path, PathBuf},
};
#[link(name = "QuickLookUI", kind = "framework")]
extern "C" {}
#[link(name = "QuickLookThumbnailing", kind = "framework")]
extern "C" {}
extern "C" {
    static NSSharingServiceNameSendViaAirDrop: Id;
    static NSPasteboardURLReadingFileURLsOnlyKey: Id;
}
struct Incoming(PathBuf);
impl Incoming {
    fn path(&self) -> PathBuf {
        self.0.clone()
    }
}
impl Drop for Incoming {
    fn drop(&mut self) {
        let path = self.path();
        post(move |s| {
            let h = &mut s.lab.shelf;
            h.pending = h.pending.saturating_sub(1);
            if !h.files.iter().any(|f| f.parent() == Some(path.as_path())) {
                h.temp.retain(|d| d.path != path);
            }
            if s.panel.tab == 1 {
                s.select(1);
            }
            s.tracking();
        });
    }
}
struct Temp {
    path: PathBuf,
    id: (u64, u64),
}
impl Temp {
    fn new() -> Option<Self> {
        let name = string(m!(m!(cls("NSUUID"), "UUID"), "UUIDString"));
        if name.len() != 36 {
            return None;
        }
        let path = std::env::temp_dir()
            .canonicalize()
            .ok()?
            .join(format!("Cove-Preview-{name}"));
        fs::DirBuilder::new().mode(0o700).create(&path).ok()?;
        let m = fs::symlink_metadata(&path).ok()?;
        Some(Self {
            path,
            id: (m.dev(), m.ino()),
        })
    }
    fn owns(&self) -> bool {
        fs::symlink_metadata(&self.path).is_ok_and(|m| m.is_dir() && (m.dev(), m.ino()) == self.id)
    }
    fn claim(&self, p: &Path) -> Option<PathBuf> {
        if !self.owns() || p.parent()?.canonicalize().ok()? != self.path {
            return None;
        }
        let child = self.path.join(p.file_name()?);
        let m = fs::symlink_metadata(&child).ok()?;
        (m.is_file() || m.is_dir()).then_some(child)
    }
}
impl Drop for Temp {
    fn drop(&mut self) {
        if self.owns() {
            let _ = fs::remove_dir_all(&self.path);
        }
    }
}
#[derive(Default)]
pub struct Shelf {
    pub files: Vec<PathBuf>,
    pub selected: HashSet<PathBuf>,
    pub row: Id,
    pub incoming: Option<usize>,
    pub share: Id,
    pub outgoing: bool,
    pub panel: Id,
    pub ql: Id,
    pub pending: usize,
    pub air: bool,
    pub direct: bool,
    pub msg: String,
    start: Option<(Point, usize)>,
    temp: Vec<Temp>,
    pub epoch: usize,
}
impl Shelf {
    pub fn cleanup(&mut self) {
        v!(self.share,"setDelegate:",NIL=>Id);
        release(self.share);
        self.share = NIL;
        self.close_preview();
        self.temp.clear();
        self.files.clear()
    }
    pub fn busy(&self) -> bool {
        self.outgoing || !self.share.is_null() || !self.panel.is_null() || self.pending > 0
    }
    pub fn sensitive(&self) -> bool {
        !self.temp.is_empty() || self.busy()
    }
    fn close_preview(&mut self) {
        if !self.ql.is_null() {
            v!(self.ql, "close");
            release(self.ql);
            self.ql = NIL
        }
    }
    fn preview(&mut self, p: &Path) {
        if !p.exists() {
            return;
        }
        self.close_preview();
        let r = rect(0., 0., 660., 460.);
        let w = window(cls("NSPanel"), r, 11);
        let v = m!(m!(cls("QLPreviewView"),"alloc"),"initWithFrame:style:",r=>Rect,0usize=>usize);
        v!(v,"setAutostarts:",false=>bool);
        v!(v,"setShouldCloseWithWindow:",true=>bool);
        v!(w,"setContentView:",v=>Id);
        v!(w,"setTitle:",ns(&name(p))=>Id);
        v!(v,"setPreviewItem:",file(p)=>Id);
        release(v);
        v!(w, "center");
        activate();
        v!(w,"makeKeyAndOrderFront:",NIL=>Id);
        self.ql = w
    }
    pub fn add(&mut self, files: Vec<PathBuf>) {
        self.msg.clear();
        for p in files {
            if !p.is_absolute() || !p.exists() {
                self.msg = "Some files could not be accessed.".into()
            } else if self.files.len() >= 800 {
                self.msg = "Shelf limit reached (800 items).".into();
                break;
            } else if !self.files.contains(&p) {
                self.files.push(p)
            }
        }
    }
    fn items(&self) -> Vec<PathBuf> {
        self.files
            .iter()
            .filter(|p| self.selected.is_empty() || self.selected.contains(*p))
            .cloned()
            .collect()
    }
    fn remove(&mut self, i: usize) {
        if i >= self.files.len() || self.busy() {
            return;
        }
        self.close_preview();
        let p = self.files.remove(i);
        self.selected.remove(&p);
        self.temp.retain(|d| {
            d.path != p.parent().unwrap_or(Path::new(""))
                || self
                    .files
                    .iter()
                    .any(|f| f.parent() == Some(d.path.as_path()))
        })
    }
}
fn name(p: &Path) -> String {
    p.file_name()
        .unwrap_or_default()
        .to_string_lossy()
        .into_owned()
}
fn icon(p: &Path) -> Id {
    m!(workspace(),"iconForFile:",ns(&p.to_string_lossy())=>Id)
}
fn paths(a: Id) -> Vec<PathBuf> {
    each(a)
        .filter(|&x| m!(x,"isFileURL";bool))
        .map(|x| PathBuf::from(string(m!(m!(x, "URLByStandardizingPath"), "path"))))
        .filter(|x| x.is_absolute())
        .collect()
}
fn options() -> Id {
    m!(cls("NSDictionary"),"dictionaryWithObject:forKey:",number(1)=>Id,unsafe{NSPasteboardURLReadingFileURLsOnlyKey}=>Id)
}
fn air(s: &Scene, d: Id) -> bool {
    let p = m!(d,"draggingLocation";Point);
    s.lab.shelf.direct && s.panel.reveal >= 0.95 && rect(235., 16., 208., 174.).contains(p)
}
extern "C" fn entered(_: Id, _: Id, d: Id) -> usize {
    let mut ok = 0;
    event(|s| {
        if !s.lab.cfg.enabled[1]
            || s.lab.shelf.busy()
            || s.lab.hidden
            || m!(d,"draggingSourceOperationMask";usize) & 1 == 0
        {
            return;
        }
        let pb = m!(d, "draggingPasteboard");
        let direct =
            m!(pb,"canReadObjectForClasses:options:",array(&[cls("NSURL")])=>Id,options()=>Id;bool);
        if !direct
            && !m!(pb,"canReadObjectForClasses:options:",array(&[cls("NSFilePromiseReceiver")])=>Id,NIL=>Id;bool)
        {
            return;
        }
        s.dismiss();
        s.lab.shelf.incoming = Some(s.panel.tab);
        s.lab.shelf.direct = direct;
        s.lab.shelf.air = false;
        s.select(1);
        s.hover(true);
        ok = 1
    });
    ok
}
extern "C" fn updated(_: Id, _: Id, d: Id) -> usize {
    let mut ok = 0;
    event(|s| {
        if s.lab.shelf.incoming.is_some() {
            ok = 1;
            let right = air(s, d);
            if right != s.lab.shelf.air {
                s.lab.shelf.air = right;
                s.select(1)
            }
        }
    });
    ok
}
extern "C" fn leave(_: Id, _: Id, _: Id) {
    event(|s| {
        if let Some(tab) = s.lab.shelf.incoming.take() {
            s.select(tab);
            s.tracking()
        }
    })
}
extern "C" fn perform(_: Id, _: Id, d: Id) -> bool {
    let mut ok = false;
    event(|s| {
        if s.lab.shelf.incoming.take().is_none() || !s.lab.cfg.enabled[1] {
            return;
        }
        let pb = m!(d, "draggingPasteboard");
        // A promise-only source has no materialized URL to read yet.
        let batch = if s.lab.shelf.direct {
            paths(m!(pb,"readObjectsForClasses:options:",array(&[cls("NSURL")])=>Id,options()=>Id))
        } else {
            Vec::new()
        };
        if !batch.is_empty() {
            s.lab.shelf.add(batch.clone());
            ok = true;
            if s.lab.shelf.air && air(s, d) {
                post(move |s| s.share(batch))
            }
        } else {
            let receivers = m!(pb,"readObjectsForClasses:options:",array(&[cls("NSFilePromiseReceiver")])=>Id,NIL=>Id);
            let n = m!(receivers,"count";usize);
            if n > 800usize.saturating_sub(s.lab.shelf.files.len()) {
                s.lab.shelf.msg = "Shelf limit reached (800 items).".into();
            } else if n > 0 {
                if let Some(dir) = Temp::new() {
                    let dest = file(&dir.path);
                    let path = dir.path.clone();
                    s.lab.shelf.temp.push(dir);
                    s.lab.shelf.pending += 1;
                    ok = true;
                    // The entire drop shares a destination. A reader may be
                    // called more than once per provider. Finalize only once
                    // AppKit releases its last copy of the shared reader.
                    let batch = Incoming(path);
                    let reader = RcBlock::new(move |u: Id, err: Id| {
                        let item = if err.is_null() && m!(u,"isFileURL";bool) {
                            PathBuf::from(string(m!(u, "path")))
                        } else {
                            PathBuf::new()
                        };
                        let dest = batch.path();
                        post(move |s| {
                            let h = &mut s.lab.shelf;
                            let Some(dir) = h.temp.iter().find(|v| v.path == dest) else {
                                return;
                            };
                            if let Some(p) = dir.claim(&item) {
                                h.add(vec![p])
                            } else {
                                h.msg = "Attachment could not be imported.".into()
                            }
                        });
                    });
                    for receiver in each(receivers) {
                        v!(receiver,"receivePromisedFilesAtDestination:options:operationQueue:reader:",dest=>Id,dict(&[])=>Id,m!(cls("NSOperationQueue"),"mainQueue")=>Id,RcBlock::as_ptr(&reader)as Id=>Id);
                    }
                } else {
                    s.lab.shelf.msg = "Couldn’t create a temporary folder.".into();
                }
            }
        }
        s.select(1);
        s.tracking()
    });
    ok
}
extern "C" fn down(v: Id, _: Id, e: Id) {
    event(|s| s.lab.shelf.start = Some((m!(e,"locationInWindow";Point), m!(v,"tag";usize))))
}
extern "C" fn up(_: Id, _: Id, e: Id) {
    event(|s| {
        let h = &mut s.lab.shelf;
        let Some((_, i)) = h.start.take() else { return };
        let Some(p) = h.files.get(i).cloned() else {
            return;
        };
        if m!(e,"clickCount";isize) >= 2 {
            h.preview(&p);
            return;
        }
        let multi = m!(e,"modifierFlags";usize) & (1 << 20) != 0;
        let prev = h.selected.contains(&p);
        if !multi {
            h.selected.clear()
        }
        if multi && prev {
            h.selected.remove(&p);
        } else {
            h.selected.insert(p);
        }
        s.select(1)
    })
}
extern "C" fn drag(v: Id, _: Id, e: Id) {
    event(|s| {
        let h = &mut s.lab.shelf;
        let Some((p, i)) = h.start else { return };
        let q = m!(e,"locationInWindow";Point);
        if (q.x - p.x).hypot(q.y - p.y) < 4. {
            return;
        }
        h.start = None;
        let Some(f) = h.files.get(i) else { return };
        let urls = if h.selected.contains(f) {
            h.items()
        } else {
            vec![f.clone()]
        };
        let q = m!(v,"convertPoint:fromView:",q=>Point,NIL=>Id;Point);
        let items: Vec<_> = urls
            .iter()
            .filter(|p| p.exists())
            .map(|p| {
                let k =
                    m!(m!(cls("NSDraggingItem"),"alloc"),"initWithPasteboardWriter:",file(p)=>Id);
                v!(k,"setDraggingFrame:contents:",rect(q.x-27.,q.y-27.,54.,54.)=>Rect,icon(p)=>Id);
                m!(k, "autorelease")
            })
            .collect();
        if items.is_empty() {
            return;
        }
        h.outgoing = true;
        let session =
            m!(v,"beginDraggingSessionWithItems:event:source:",array(&items)=>Id,e=>Id,v=>Id);
        if session.is_null() {
            h.outgoing = false
        } else {
            v!(session,"setDraggingFormation:",2isize=>isize)
        }
    })
}
extern "C" fn mask(_: Id, _: Id, _: Id, c: isize) -> usize {
    (c == 0) as usize
}
extern "C" fn stop(_: Id, _: Id, _: Id, _: Point, _: usize) {
    post(|s| {
        s.lab.shelf.outgoing = false;
        s.tracking()
    })
}
extern "C" fn yes(_: Id, _: Id, _: Id) -> bool {
    true
}
pub fn install_classes() {
    make_class(
        "NSView",
        "CoveRustDropView",
        &[
            (sel!("draggingEntered:"), entered as *const (), c"Q@:@"),
            (sel!("draggingUpdated:"), updated as *const (), c"Q@:@"),
            (sel!("draggingExited:"), leave as *const (), c"v@:@"),
            (sel!("draggingEnded:"), leave as *const (), c"v@:@"),
            (sel!("prepareForDragOperation:"), yes as *const (), c"B@:@"),
            (sel!("performDragOperation:"), perform as *const (), c"B@:@"),
        ],
    );
    make_class(
        "NSControl",
        "CoveRustTile",
        &[
            (sel!("acceptsFirstMouse:"), yes as *const (), c"B@:@"),
            (sel!("mouseDown:"), down as *const (), c"v@:@"),
            (sel!("mouseUp:"), up as *const (), c"v@:@"),
            (sel!("mouseDragged:"), drag as *const (), c"v@:@"),
            (
                sel!("draggingSession:sourceOperationMaskForDraggingContext:"),
                mask as *const (),
                c"Q@:@q",
            ),
            (
                sel!("draggingSession:endedAtPoint:operation:"),
                stop as *const (),
                c"v@:@{CGPoint=dd}Q",
            ),
        ],
    );
}
fn thumbnail(path: &Path, i: usize, epoch: usize) {
    let req = m!(m!(cls("QLThumbnailGenerationRequest"),"alloc"),"initWithFileAtURL:size:scale:representationTypes:",file(path)=>Id,Size{w:68.,h:68.}=>Size,2f64=>f64,7usize=>usize);
    let cb = RcBlock::new(move |rep: Id, _: Id| {
        if !rep.is_null() {
            let rep = retain(rep) as usize;
            post(move |s| {
                let h = &s.lab.shelf;
                if h.epoch == epoch && !h.row.is_null() {
                    let v = m!(h.row,"viewWithTag:",(9000+i)as isize=>isize);
                    v!(v,"setImage:",m!(rep as Id,"NSImage")=>Id)
                }
                release(rep as Id)
            })
        }
    });
    v!(m!(cls("QLThumbnailGenerator"),"sharedGenerator"),"generateBestRepresentationForRequest:completionHandler:",req=>Id,RcBlock::as_ptr(&cb)as Id=>Id);
    release(req)
}
impl Scene {
    pub fn accept_files(&self) {
        let root = self.panel.root;
        v!(root, "unregisterDraggedTypes");
        if self.lab.cfg.enabled[1] {
            let types = m!(cls("NSFilePromiseReceiver"), "readableDraggedTypes");
            v!(root,"registerForDraggedTypes:",m!(types,"arrayByAddingObject:",ns("public.file-url")=>Id)=>Id)
        }
    }
    pub fn shelf_view(&mut self) {
        let h = &mut self.lab.shelf;
        let p = self.panel.content;
        let t = self.target;
        let c = self.lab.cfg.accent();
        h.epoch += 1;
        if h.incoming.is_some() {
            for i in 0..if h.direct { 2 } else { 1 } {
                let w = if h.direct { 208. } else { 426. };
                let on = h.air == (i == 1);
                let card = box_view(
                    p,
                    rect(17. + 218. * i as f64, 16., w, 174.),
                    if on { [c[0], c[1], c[2], 0.2] } else { DIM },
                    14.,
                );
                symbol(
                    card,
                    rect(w / 2. - 28., 81., 56., 52.),
                    if i == 0 {
                        "tray.and.arrow.down"
                    } else {
                        "airdrop"
                    },
                    30.,
                    if on { c } else { WHITE },
                );
                label(
                    card,
                    rect(0., 48., w, 25.),
                    if i == 0 { "Add to Shelf" } else { "AirDrop" },
                    15.,
                    0.3,
                    WHITE,
                    true,
                );
            }
            return;
        }
        let count = h.selected.len();
        let title = if count == 0 && h.files.len() == 1 {
            "1 file".to_owned()
        } else if count == 0 {
            format!("{} files", h.files.len())
        } else {
            format!("{count} selected  ×")
        };
        button(p, rect(16., 157., 108., 28.), t, 31, &title);
        button(p, rect(131., 157., 35., 28.), t, 30, "+");
        let preview = button(p, rect(172., 157., 78., 28.), t, 32, "Preview");
        v!(preview,"setEnabled:",count==1=>bool);
        let send = button(
            p,
            rect(256., 157., 111., 28.),
            t,
            33,
            if count == 0 { "AirDrop All" } else { "AirDrop" },
        );
        v!(send,"setEnabled:",!h.files.is_empty()&&!h.busy()=>bool);
        let clear = button(p, rect(373., 157., 69., 28.), t, 34, "Clear");
        v!(clear,"setEnabled:",!h.files.is_empty()&&!h.busy()=>bool);
        if h.files.is_empty() {
            let card = box_view(p, rect(18., 38., 424., 108.), DIM, 13.);
            symbol(
                card,
                rect(180., 49., 64., 46.),
                "tray.and.arrow.down",
                29.,
                c,
            );
            label(
                card,
                rect(0., 19., 424., 22.),
                "Drop files or click to browse",
                14.,
                0.18,
                WHITE,
                true,
            );
            hit(card, rect(0., 0., 424., 108.), t, 30, "Browse");
        } else {
            let doc = scroll(
                p,
                rect(18., 36., 424., 112.),
                h.files.len() as f64 * 106.,
                112.,
            );
            h.row = doc;
            for (i, f) in h.files.iter().enumerate() {
                let card = box_view(
                    doc,
                    rect(106. * i as f64, 4., 100., 106.),
                    if h.selected.contains(f) {
                        [c[0], c[1], c[2], 0.23]
                    } else {
                        DIM
                    },
                    11.,
                );
                let iv = image(card, rect(16., 29., 68., 68.), icon(f));
                v!(iv,"setTag:",(9000+i)as isize=>isize);
                label(
                    card,
                    rect(3., 5., 94., 18.),
                    &name(f),
                    11.,
                    0.14,
                    WHITE,
                    true,
                );
                let tile = alloc(cls("CoveRustTile"), rect(0., 0., 100., 106.));
                v!(tile,"setTag:",i as isize=>isize);
                v!(tile,"setToolTip:",ns(&f.to_string_lossy())=>Id);
                v!(card,"addSubview:",tile=>Id);
                button(card, rect(76., 81., 22., 22.), t, 1200 + i, "×");
                if i < 60 {
                    thumbnail(f, i, h.epoch)
                }
            }
        }
        label(
            p,
            rect(16., 8., 428., 19.),
            if h.pending > 0 {
                "Receiving attachment…"
            } else if !h.msg.is_empty() {
                &h.msg
            } else {
                "Session only  ·  Double-click to preview  ·  Drag out to copy"
            },
            11.,
            0.,
            MUTED,
            true,
        );
    }
    pub fn share(&mut self, list: Vec<PathBuf>) {
        if self.lab.fixture || self.lab.shelf.busy() || list.is_empty() {
            return;
        }
        let svc = m!(cls("NSSharingService"),"sharingServiceNamed:",unsafe{NSSharingServiceNameSendViaAirDrop}=>Id);
        let files = array(&list.iter().map(|p| file(p)).collect::<Vec<_>>());
        if list.iter().any(|p| !p.exists()) || !m!(svc,"canPerformWithItems:",files=>Id;bool) {
            self.lab.shelf.msg = "AirDrop unavailable for this selection.".into();
            self.select(1);
            return;
        }
        self.lab.shelf.share = retain(svc);
        v!(svc,"setDelegate:",self.target=>Id);
        activate();
        v!(svc,"performWithItems:",files=>Id)
    }
    pub fn share_end(&mut self, bad: bool) {
        let h = &mut self.lab.shelf;
        v!(h.share,"setDelegate:",NIL=>Id);
        release(h.share);
        h.share = NIL;
        h.msg = if bad {
            "AirDrop couldn’t share these files.".into()
        } else {
            String::new()
        };
        if self.panel.tab == 1 {
            self.select(1)
        }
        self.tracking()
    }
    pub fn shelf_action(&mut self, n: usize) {
        let h = &mut self.lab.shelf;
        if h.busy() {
            return;
        }
        match n {
            30 => {
                if self.lab.fixture {
                    return;
                }
                let panel = m!(cls("NSOpenPanel"), "openPanel");
                h.panel = retain(panel);
                v!(panel,"setCanChooseDirectories:",true=>bool);
                v!(panel,"setAllowsMultipleSelection:",true=>bool);
                let cb = RcBlock::new(|code: isize| {
                    post(move |s| {
                        let h = &mut s.lab.shelf;
                        if code == 1 {
                            h.add(paths(m!(h.panel, "URLs")))
                        }
                        release(h.panel);
                        h.panel = NIL;
                        if s.panel.tab == 1 {
                            s.select(1)
                        }
                        s.tracking()
                    })
                });
                activate();
                v!(panel,"beginWithCompletionHandler:",RcBlock::as_ptr(&cb)as Id=>Id);
                return;
            }
            31 => h.selected.clear(),
            32 => {
                if let Some(f) = h.selected.iter().next().cloned() {
                    h.preview(&f)
                }
                return;
            }
            33 => {
                let files = h.items();
                self.share(files);
                return;
            }
            34 => {
                for i in (0..h.files.len()).rev() {
                    h.remove(i)
                }
            }
            1200.. => h.remove(n - 1200),
            _ => (),
        }
        self.select(1)
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn private_attachments() {
        let _pool = Pool::new();
        let d = Temp::new().unwrap();
        let f = d.path.join("safe");
        fs::write(&f, "test").unwrap();
        let link = d.path.join("other");
        std::os::unix::fs::symlink(&f, &link).unwrap();
        assert_eq!(d.claim(&f), Some(f.clone()));
        assert!(d.claim(&link).is_none() && d.claim(Path::new("/etc/hosts")).is_none());
        drop(d);
        assert!(!f.exists())
    }
}
#[cfg(test)]
mod more_tests {
    use super::*;
    #[test]
    fn removing_references_keeps_originals_and_frees_temporary_data() {
        let _p = Pool::new();
        let base = Temp::new().unwrap();
        let path = base.path.join("Original");
        fs::write(&path, "source").unwrap();
        let tmp = Temp::new().unwrap();
        let a = tmp.path.join("a");
        let b = tmp.path.join("b");
        fs::write(&a, "a").unwrap();
        fs::write(&b, "b").unwrap();
        let mut h = Shelf::default();
        h.temp.push(tmp);
        h.add(vec![a.clone(), b.clone(), path.clone(), path.clone()]);
        assert_eq!(h.files.len(), 3);
        h.remove(0);
        assert!(b.exists() && h.sensitive());
        h.remove(0);
        assert!(!b.exists() && !h.sensitive());
        h.remove(0);
        assert_eq!(fs::read(&path).unwrap(), b"source");
    }
}
