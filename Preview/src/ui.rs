use crate::{motion::*, native::*};

pub const WHITE: [f64; 4] = [1., 1., 1., 1.];
pub const MUTED: [f64; 4] = [1., 1., 1., 0.69];
pub const MINT: [f64; 4] = [0.37, 0.94, 0.78, 1.];
pub const BLACK: [f64; 4] = [0., 0., 0., 1.];
pub const DIM: [f64; 4] = [1., 1., 1., 0.10];
pub fn color(c: [f64; 4]) -> Id {
    m!(cls("NSColor"),"colorWithSRGBRed:green:blue:alpha:",c[0]=>f64,c[1]=>f64,c[2]=>f64,c[3]=>f64)
}
fn cg(c: [f64; 4]) -> Id {
    m!(color(c), "CGColor")
}
pub fn hidden(view: Id, hide: bool) {
    if m!(view,"isHidden";bool) != hide {
        v!(view,"setHidden:",hide=>bool);
    }
}
fn layer(view: Id) -> Id {
    m!(view, "layer")
}
pub fn bg(view: Id, c: [f64; 4]) {
    v!(layer(view),"setBackgroundColor:",cg(c)=>Id)
}
pub fn corner(view: Id, r: f64) {
    if m!(layer(view),"cornerRadius";f64) != r {
        v!(layer(view),"setCornerRadius:",r=>f64)
    }
}
pub fn edge(view: Id, a: f64) {
    v!(layer(view),"setBorderWidth:",if a>0.{1.}else{0.}=>f64);
    v!(layer(view),"setBorderColor:",cg([1.,1.,1.,a])=>Id);
}
fn fade(view: Id, amount: f64) {
    let opacity = amount.clamp(0., 1.);
    if m!(view,"alphaValue";f64) != opacity {
        v!(view,"setAlphaValue:",opacity=>f64);
    }
}
pub fn begin() {
    v!(cls("CATransaction"), "begin");
    v!(cls("CATransaction"),"setDisableActions:",true=>bool);
}
pub fn commit() {
    v!(cls("CATransaction"), "commit");
}
pub fn alloc(c: Id, frame: Rect) -> Id {
    let obj = m!(m!(c,"alloc"),"initWithFrame:",frame=>Rect);
    assert!(!obj.is_null());
    m!(obj, "autorelease")
}
pub fn child(parent: Id, frame: Rect) -> Id {
    let obj = alloc(cls("NSView"), frame);
    v!(obj,"setWantsLayer:",true=>bool);
    v!(obj,"setAutoresizesSubviews:",false=>bool);
    if !parent.is_null() {
        v!(parent,"addSubview:",obj=>Id);
    }
    obj
}
pub fn box_view(parent: Id, frame: Rect, c: [f64; 4], r: f64) -> Id {
    let obj = child(parent, frame);
    bg(obj, c);
    corner(obj, r);
    obj
}
pub fn label(
    parent: Id,
    fr: Rect,
    title: &str,
    pt: f64,
    weight: f64,
    tint: [f64; 4],
    center: bool,
) -> Id {
    let text = m!(cls("NSTextField"),"labelWithString:",ns(title)=>Id);
    v!(text,"setWantsLayer:",true=>bool);
    let font = m!(cls("NSFont"),"systemFontOfSize:weight:",pt=>f64,weight=>f64);
    v!(text,"setFont:",font=>Id);
    v!(text,"setTextColor:",color(tint)=>Id);
    v!(text,"setLineBreakMode:",4isize=>isize);
    v!(text,"setAlignment:",if center{1isize}else{0isize}=>isize);
    set_frame(text, fr);
    v!(parent,"addSubview:",text=>Id);
    text
}
pub fn symbol(parent: Id, fr: Rect, name: &str, pt: f64, tint: [f64; 4]) -> Id {
    let iv = alloc(cls("NSImageView"), fr);
    v!(iv,"setWantsLayer:",true=>bool);
    let img = m!(cls("NSImage"),"imageWithSystemSymbolName:accessibilityDescription:",ns(name)=>Id,NIL=>Id);
    let config = m!(cls("NSImageSymbolConfiguration"),"configurationWithPointSize:weight:",pt=>f64,0.18f64=>f64);
    v!(iv,"setImage:",m!(img,"imageWithSymbolConfiguration:",config=>Id)=>Id);
    v!(iv,"setContentTintColor:",color(tint)=>Id);
    v!(parent,"addSubview:",iv=>Id);
    // Only the enclosing shelf owns incoming files. NSImageView registers
    // promise and image types even for non-editable SF Symbol decorations.
    v!(iv, "unregisterDraggedTypes");
    iv
}
pub fn attach(parent: Id, v: Id, r: Rect, target: Id, tag: usize) -> Id {
    set_frame(v, r);
    if !target.is_null() {
        v!(v,"setTarget:",target=>Id);
        v!(v,"setAction:",sel!("change:")=>Id);
    }
    v!(v,"setTag:",tag as isize=>isize);
    v!(parent,"addSubview:",v=>Id);
    v
}
pub fn hit(parent: Id, r: Rect, t: Id, tag: usize, title: &str) -> Id {
    let b = alloc(cls("NSButton"), r);
    v!(b,"setTitle:",ns("")=>Id);
    v!(b,"setBordered:",false=>bool);
    v!(b,"setTransparent:",true=>bool);
    v!(b,"setToolTip:",ns(title)=>Id);
    v!(b,"setAccessibilityLabel:",ns(title)=>Id);
    attach(parent, b, r, t, tag)
}
pub fn button(parent: Id, r: Rect, t: Id, tag: usize, title: &str) -> Id {
    let b = m!(cls("NSButton"),"buttonWithTitle:target:action:",ns(title)=>Id,t=>Id,sel!("change:")=>Id);
    let tool = match tag {
        30 => Some(("plus", "Add files")),
        41 => Some(("arrow.clockwise", "Refresh")),
        44 => Some((
            if title.starts_with("−") {
                "bell.fill"
            } else {
                "bell"
            },
            "Toggle reminder alert",
        )),
        45 => Some(("plus", "Add reminder")),
        1100..=1199 => Some(("xmark", "Remove clipboard entry")),
        1200..=1999 => Some(("xmark", "Remove from Shelf")),
        4000.. if tag % 2 == 1 => Some(("xmark", "Remove local reminder")),
        4000.. if title == "🔒" => Some(("lock", "Read only")),
        4000.. => Some((
            if title == "✓" {
                "checkmark.circle.fill"
            } else {
                "circle"
            },
            "Toggle reminder",
        )),
        _ => None,
    };
    if let Some((name, label)) = tool {
        let icon = m!(cls("NSImage"),"imageWithSystemSymbolName:accessibilityDescription:",ns(name)=>Id,ns(label)=>Id);
        if !icon.is_null() {
            v!(b,"setImage:",icon=>Id);
            v!(b,"setImagePosition:",1isize=>isize);
            v!(b,"setToolTip:",ns(label)=>Id);
            v!(b,"setAccessibilityLabel:",ns(label)=>Id);
        }
    }
    v!(b,"setBezelStyle:",11isize=>isize);
    v!(b,"setFont:",m!(cls("NSFont"),"systemFontOfSize:weight:",12f64=>f64,0.18f64=>f64)=>Id);
    attach(parent, b, r, t, tag)
}
pub fn segment(parent: Id, r: Rect, t: Id, tag: usize, items: &[&str], sel: usize) -> Id {
    let b = m!(cls("NSSegmentedControl"),"segmentedControlWithLabels:trackingMode:target:action:",array(&items.iter().map(|x|ns(x)).collect::<Vec<_>>())=>Id,0usize=>usize,t=>Id,sel!("change:")=>Id);
    v!(b,"setSelectedSegment:",sel as isize=>isize);
    attach(parent, b, r, t, tag)
}
pub fn text(v: Id, x: &str) {
    v!(v,"setStringValue:",ns(x)=>Id)
}
pub fn clock(sec: f64) -> String {
    let n = sec as u64;
    format!("{}:{:02}", n / 60, n % 60)
}
pub fn image(parent: Id, r: Rect, img: Id) -> Id {
    let v = alloc(cls("NSImageView"), r);
    v!(v,"setImageScaling:",3usize=>usize);
    v!(v,"setImage:",img=>Id);
    v!(v,"setWantsLayer:",true=>bool);
    v!(parent,"addSubview:",v=>Id);
    v!(v, "unregisterDraggedTypes");
    v
}
pub fn cover(parent: Id, x: f64, y: f64, w: f64) -> Id {
    let t = box_view(
        parent,
        rect(x, y, w, w),
        [0.37, 0.94, 0.78, 0.23],
        (w * 0.2).min(12.),
    );
    edge(t, 0.16);
    v!(layer(t),"setMasksToBounds:",true=>bool);
    symbol(t, rect(0., 0., w, w), "music.note", w * 0.44, MINT);
    image(t, rect(0., 0., w, w), NIL)
}
fn transport(parent: Id, x: f64, y: f64, small: bool, t: Id) -> Id {
    let size = if small { 27. } else { 40. };
    let step = if small { 30. } else { 55. };
    let mut pause = NIL;
    for (i, k) in ["backward.fill", "pause.fill", "forward.fill"]
        .into_iter()
        .enumerate()
    {
        let r = rect(x + step * i as f64, y, size, size);
        if i == 1 {
            box_view(parent, r, WHITE, size / 2.);
        }
        let v = symbol(
            parent,
            r,
            k,
            if small { 13. } else { 18. },
            if i == 1 { BLACK } else { WHITE },
        );
        if i == 1 {
            pause = v
        }
        hit(
            parent,
            r,
            t,
            20 + i,
            ["Previous", "Play or pause", "Next"][i],
        );
    }
    pause
}

struct Bars {
    items: Vec<Id>,
    x: f64,
    y: f64,
    small: bool,
}
impl Bars {
    fn new(parent: Id, x: f64, y: f64, small: bool) -> Self {
        let count = if small { 6 } else { 12 };
        let items = (0..count)
            .map(|_| box_view(parent, rect(0., 0., 2., 2.), MINT, 1.2))
            .collect();
        Self { items, x, y, small }
    }
    fn update(&self, levels: &[f64; 12]) {
        let w = if self.small { 2. } else { 2.5 };
        for (i, &item) in self.items.iter().enumerate() {
            let h = 2.5
                + if self.small {
                    15. * levels[2 * i].max(levels[2 * i + 1])
                } else {
                    24. * levels[i]
                };
            set_frame(
                item,
                rect(self.x + i as f64 * (w + 2.), self.y - h / 2., w, h),
            );
        }
    }
}
struct Player {
    root: Id,
    bars: Bars,
    fill: Id,
    track: Rect,
    time: Id,
    total: Id,
    source: Id,
    title: Id,
    artist: Id,
    art: Id,
    pause: Id,
    duration: f64,
}
impl Player {
    fn new(parent: Id, compact: bool, island: bool, t: Id) -> Self {
        let (w, h) = if !compact {
            (460., 164.)
        } else if island {
            (322., 46.)
        } else {
            (316., 42.)
        };
        let root = child(parent, rect(0., 0., w, h));
        let (art, source, title, artist, total, pause, track) = if compact {
            let x = if island { 50. } else { 46. };
            (
                cover(
                    root,
                    if island { 9. } else { 14. },
                    if island { 7. } else { 14. },
                    if island { 32. } else { 25. },
                ),
                NIL,
                label(
                    root,
                    rect(x - 2., 26., w - 194., 15.),
                    "",
                    11.5,
                    0.29,
                    WHITE,
                    false,
                ),
                label(
                    root,
                    rect(x - 2., 13., w - 194., 14.),
                    "",
                    10.,
                    0.15,
                    MUTED,
                    false,
                ),
                NIL,
                transport(root, w - 100., (h - 27.) / 2., true, t),
                if island {
                    rect(50., 7.5, 125., 2.5)
                } else {
                    rect(14., 5., 138., 2.5)
                },
            )
        } else {
            (
                cover(root, 21., 94., 68.),
                label(
                    root,
                    rect(101., 139., 267., 16.),
                    "",
                    11.,
                    0.25,
                    MINT,
                    false,
                ),
                label(
                    root,
                    rect(101., 114., 267., 23.),
                    "",
                    17.,
                    0.29,
                    WHITE,
                    false,
                ),
                label(root, rect(101., 95., 267., 18.), "", 13., 0.1, MUTED, false),
                label(root, rect(404., 61., 42., 16.), "", 11., 0.17, MUTED, true),
                transport(root, 155., 12., false, t),
                rect(65., 67., 330., 4.),
            )
        };
        box_view(root, track, [1., 1., 1., 0.22], track.size.h / 2.);
        let time = if compact {
            NIL
        } else {
            label(root, rect(20., 61., 44., 16.), "", 11., 0.17, MUTED, false)
        };
        let bars = if compact {
            Bars::new(root, w - 135., h / 2., true)
        } else {
            Bars::new(root, 387., 128., false)
        };
        let fill = box_view(root, track, MINT, track.size.h / 2.);
        Self {
            root,
            bars,
            fill,
            track,
            time,
            total,
            source,
            title,
            artist,
            art,
            pause,
            duration: 0.,
        }
    }
    fn position(&self, sec: f64) {
        let mut r = self.track;
        r.size.w *= if self.duration > 0. {
            (sec / self.duration).clamp(0., 1.)
        } else {
            0.
        };
        set_frame(self.fill, r);
        if !self.time.is_null() {
            text(self.time, &clock(sec))
        }
    }
    fn populate(&mut self, t: &crate::media::Track, art: Id) {
        self.duration = t.duration;
        text(self.source, crate::media::TITLES[t.player]);
        text(self.title, &t.title);
        text(self.artist, &t.artist);
        text(self.total, &clock(t.duration));
        v!(self.title,"setToolTip:",ns(&t.album)=>Id);
        v!(self.art,"setImage:",art=>Id);
        hidden(self.art, art.is_null());
        let action = ns(if t.playing { "Pause" } else { "Play" });
        v!(m!(m!(self.pause,"superview"),"viewWithTag:",21isize=>isize),"setAccessibilityLabel:",action=>Id);
        let name = if t.playing { "pause.fill" } else { "play.fill" };
        let icon = m!(cls("NSImage"),"imageWithSystemSymbolName:accessibilityDescription:",ns(name)=>Id,NIL=>Id);
        let cfg = m!(cls("NSImageSymbolConfiguration"),"configurationWithPointSize:weight:",if self.time.is_null(){13.}else{18.}=>f64,0.18f64=>f64);
        v!(self.pause,"setImage:",m!(icon,"imageWithSymbolConfiguration:",cfg=>Id)=>Id);
        self.position(t.elapsed())
    }
}
fn idle_view(parent: Id, t: Id) -> (Id, [Id; 2]) {
    let p = child(parent, rect(0., 0., 460., 132.));
    let heading = label(
        p,
        rect(14., 95., 432., 25.),
        "Connect a player",
        18.,
        0.28,
        WHITE,
        true,
    );
    v!(heading,"setTag:",9001isize=>isize);
    let subtitle = label(
        p,
        rect(14., 72., 432., 19.),
        "Allow Automation to see and control playback.",
        12.,
        0.,
        MUTED,
        true,
    );
    v!(subtitle,"setTag:",9002isize=>isize);
    let buttons = std::array::from_fn(|i| {
        let b = box_view(p, rect(22. + 213. * i as f64, 13., 203., 48.), DIM, 12.);
        label(
            b,
            rect(0., 23., 203., 18.),
            crate::media::TITLES[i],
            13.,
            0.27,
            WHITE,
            true,
        );
        let status = label(b, rect(0., 6., 203., 16.), "Connect", 11., 0., MINT, true);
        hit(
            b,
            rect(0., 0., 203., 48.),
            t,
            23 + i,
            crate::media::TITLES[i],
        );
        status
    });
    (p, buttons)
}

#[repr(C)]
#[derive(Clone, Copy)]
struct Insets(f64, f64, f64, f64);
fn mask(r: f64, island: bool) -> Id {
    let cap = r.ceil();
    let dim = 2. * cap + 1.;
    let tile = m!(m!(cls("NSImage"),"alloc"),"initWithSize:",Size{w:dim,h:dim}=>Size);
    v!(tile, "lockFocus");
    v!(color(BLACK), "setFill");
    let path = m!(cls("NSBezierPath"),"bezierPathWithRoundedRect:xRadius:yRadius:",
        rect(0.,0.,dim,if island{dim}else{dim+cap})=>Rect,r=>f64,r=>f64);
    v!(path, "fill");
    v!(tile, "unlockFocus");
    v!(tile,"setCapInsets:",Insets(cap,cap,cap,cap)=>Insets);
    v!(tile,"setResizingMode:",1isize=>isize);
    m!(tile, "autorelease")
}
pub fn window(class: Id, fr: Rect, style: usize) -> Id {
    let w = m!(m!(class,"alloc"),"initWithContentRect:styleMask:backing:defer:",fr=>Rect,style=>usize,2usize=>usize,false=>bool);
    v!(w,"setReleasedWhenClosed:",false=>bool);
    v!(w,"setAnimationBehavior:",2isize=>isize);
    w
}
// AppKit owns the view frames. Scale the composite layer as one object so
// labels and symbol images never receive a different layout proposal.
#[repr(C)]
#[derive(Clone, Copy)]
struct Transform([f64; 16]);
fn composite(view: Id, w: f64, h: f64, s: f64, x: f64, y: f64) {
    let l = layer(view);
    let anchor = m!(l,"anchorPoint";Point);
    let dx = x + (0.5 - anchor.x) * w * (1. - s);
    let dy = y + (1. - anchor.y) * h * (1. - s);
    let affine = Transform([s, 0., 0., 0., 0., s, 0., 0., 0., 0., 1., 0., dx, dy, 0., 1.]);
    v!(l,"setSublayerTransform:",affine=>Transform);
}
pub struct Panel {
    pub activity: f64,
    pub cfg: crate::model::Config,
    pub status: [Id; 2],
    pub content: Id,
    pub notice: bool,
    pub notice_view: Id,
    pub tab: usize,
    pub has: bool,
    pub win: Id,
    pub root: Id,
    blur: Id,
    tint: Id,
    edge: Id,
    expanded: Id,
    toolbar: Id,
    idle: Id,
    island_player: Player,
    notch_player: Player,
    detail: Player,
    last_scene: Option<(Rect, bool, bool, bool)>,
    last_mask: Option<(f64, bool)>,
    last_layout: Option<(usize, bool, bool, bool, bool, bool)>,
    last_scale: Option<(f64, f64, f64)>,
    reduce_transparency: bool,
    meters: Option<bool>,
    last_shade: Option<(f64, bool)>,
    pub island: bool,
    pub playing: bool,
    pub glass: bool,
    pub area: Rect,
    pub reveal: f64,
    pub signal: [f64; 12],
    pub elapsed: f64,
}
impl Panel {
    pub fn new(target: Id, class: Id, area: Rect, island: bool, playing: bool) -> Self {
        let win = window(class, rect(0., 0., 156., 31.), 128);
        v!(win,"setOpaque:",false=>bool);
        v!(win,"setBackgroundColor:",m!(cls("NSColor"),"clearColor")=>Id);
        v!(win,"setIgnoresMouseEvents:",true=>bool);
        v!(win,"setHidesOnDeactivate:",false=>bool);
        v!(win,"setMovable:",false=>bool);
        v!(win,"setLevel:",0isize=>isize);
        let root = alloc(cls("CoveRustDropView"), rect(0., 0., 156., 31.));
        v!(root,"setWantsLayer:",true=>bool);
        v!(root,"setAutoresizesSubviews:",false=>bool);
        v!(layer(root),"setMasksToBounds:",true=>bool);
        v!(win,"setContentView:",root=>Id);
        let blur = alloc(cls("NSVisualEffectView"), rect(0., 0., 156., 31.));
        v!(blur,"setBlendingMode:",0isize=>isize);
        v!(blur,"setMaterial:",13isize=>isize);
        v!(blur,"setState:",1isize=>isize);
        let appearance =
            m!(cls("NSAppearance"),"appearanceNamed:",ns("NSAppearanceNameDarkAqua")=>Id);
        v!(win,"setAppearance:",appearance=>Id);
        v!(blur,"setAppearance:",appearance=>Id);
        v!(root,"addSubview:",blur=>Id);
        let tint = child(root, Rect::default());
        let edge = child(root, Rect::default());
        let island_player = Player::new(root, true, true, target);
        let notch_player = Player::new(root, true, false, target);
        let expanded = child(root, rect(0., 0., 460., 218.));
        // The root clips to the real window. Preserve the spring overshoot
        // beyond the fixed content bounds, including the top of the tabs.
        v!(expanded,"setClipsToBounds:",false=>bool);
        let toolbar = child(expanded, rect(0., 164., 460., 54.));
        let (idle, status) = idle_view(expanded, target);
        let detail = Player::new(expanded, false, false, target);
        let content = child(expanded, rect(0., 0., 460., 267.));
        let notice_view = child(root, rect(0., 0., 352., 56.));
        let mut p = Self {
            activity: playing as u8 as f64,
            cfg: Default::default(),
            status,
            content,
            notice: false,
            notice_view,
            tab: 0,
            has: playing,
            win,
            root,
            blur,
            tint,
            edge,
            expanded,
            toolbar,
            idle,
            island_player,
            notch_player,
            detail,
            last_scene: None,
            last_mask: None,
            last_layout: None,
            last_scale: None,
            reduce_transparency: m!(workspace(),"accessibilityDisplayShouldReduceTransparency";bool),
            meters: None,
            last_shade: None,
            island,
            playing,
            glass: true,
            area,
            reveal: 0.,
            signal: [0.; 12],
            elapsed: 84.,
        };
        p.render(0.);
        p
    }
    pub fn metadata(&mut self, t: Option<&crate::media::Track>) {
        self.playing = t.is_some_and(|x| x.playing);
        self.has = t.is_some();
        self.last_scene = None;
        if let Some(t) = t {
            let image = if t.cover.is_empty() {
                NIL
            } else {
                crate::images::thumb(&t.cover, 192).map_or(NIL, |x| x.0)
            };
            for player in [
                &mut self.island_player,
                &mut self.notch_player,
                &mut self.detail,
            ] {
                player.populate(t, image)
            }
            self.elapsed = t.elapsed();
        }
    }
    pub fn show_bars(&mut self, show: bool) {
        if self.meters == Some(show) {
            return;
        }
        self.meters = Some(show);
        for p in [&self.detail, &self.notch_player, &self.island_player] {
            for &b in &p.bars.items {
                hidden(b, !show)
            }
        }
    }
    pub fn accessibility_changed(&mut self) {
        self.reduce_transparency =
            m!(workspace(),"accessibilityDisplayShouldReduceTransparency";bool);
        self.last_scene = None;
    }
    pub fn player_prompt(&self, linked: bool) {
        text(
            m!(self.idle,"viewWithTag:",9001isize=>isize),
            if linked {
                "Ready to play"
            } else {
                "Connect a player"
            },
        );
        text(
            m!(self.idle,"viewWithTag:",9002isize=>isize),
            if linked {
                "Play a track in Music or Spotify to see it here."
            } else {
                "Allow Automation to see and control playback."
            },
        );
    }
    pub fn configure(&mut self, c: &crate::model::Config) {
        self.island = c.island;
        self.glass = c.glass;
        self.cfg = c.clone();
        self.last_scene = None;
        self.last_shade = None;

        for p in [&self.detail, &self.notch_player, &self.island_player] {
            for &b in &p.bars.items {
                bg(b, c.accent())
            }
            bg(p.fill, c.accent());
            v!(p.source,"setTextColor:",color(c.accent())=>Id)
        }
    }
    pub fn tabs(&mut self, t: Id, idx: usize, pin: bool) {
        self.tab = idx;
        self.last_scene = None;
        let row = self.toolbar;
        clear(row);
        let c = self.cfg.accent();
        for (x, k, tag, tip) in [
            (5., if pin { "pin.fill" } else { "pin" }, 1, "Keep open"),
            (423., "gearshape.fill", 2, "Settings"),
        ] {
            let r = rect(x, 12., 32., 30.);
            symbol(row, r, k, 13., if tag == 1 { c } else { MUTED });
            hit(row, r, t, tag, tip);
        }
        let tabs = self.cfg.tabs();
        let x0 = (460. - 63.5 * tabs.len() as f64) / 2.;
        for (i, k) in tabs.into_iter().enumerate() {
            let x = x0 + i as f64 * 63.5;
            let ink = if k == idx { c } else { MUTED };
            let r = rect(x, 6., 61., 42.);
            if k == idx {
                box_view(row, r, [c[0], c[1], c[2], 0.16], 10.);
            }
            symbol(
                row,
                rect(x, 25., 61., 18.),
                crate::model::ICONS[k],
                14.,
                ink,
            );
            label(
                row,
                rect(x - 3., 9., 67., 14.),
                crate::model::NAMES[k],
                10.,
                0.16,
                ink,
                true,
            );
            hit(row, r, t, 10 + k, crate::model::NAMES[k]);
        }
    }
    pub fn seek(&self, p: Point, force: bool) -> Option<f64> {
        if !self.has || self.notice || self.reveal > 0. && self.tab != 0 {
            return None;
        }
        let pl = if self.reveal >= 0.95 {
            &self.detail
        } else if self.playing && self.reveal < 0.1 {
            self.player()
        } else {
            return None;
        };
        let q = m!(pl.root,"convertPoint:fromView:",p=>Point,NIL=>Id;Point);
        let r = pl.track;
        if !force
            && ((q.y - r.origin.y - 1.).abs() > 6.
                || q.x < r.origin.x - 3.
                || q.x > r.origin.x + r.size.w + 3.)
        {
            return None;
        }
        Some(((q.x - r.origin.x) / r.size.w).clamp(0., 1.))
    }

    fn player(&self) -> &Player {
        if self.island {
            &self.island_player
        } else {
            &self.notch_player
        }
    }
    pub fn audio(&mut self, levels: [f64; 12], sec: f64, seek: bool) {
        self.signal = levels;
        self.elapsed = sec;
        if !self.has || self.tab != 0 && self.reveal >= 0.36 {
            return;
        }
        let active = if self.reveal >= 0.36 {
            &self.detail
        } else {
            self.player()
        };
        begin();
        active.bars.update(&levels);
        if seek {
            active.position(sec);
        }
        commit();
    }
    pub fn render(&mut self, progress: f64) {
        let mut model = Layout::new(self.area, self.island);
        model.width = self.cfg.width;
        model.height = self.cfg.height;
        if self.island {
            model.inset = self.cfg.gap - 6.
        }
        let (fr, bar, _, _) = model.metrics(
            progress,
            self.has,
            self.tab,
            self.activity,
            self.notice as u8 as f64,
        );
        let Size { w, h } = fr.size;
        let detail_h = match self.tab {
            0 if self.has => 164.,
            0 => 132.,
            1 => 196.,
            _ => 267.,
        };
        let full = 54. + detail_h;
        let r = if self.island {
            24f64.min(h / 2.)
        } else {
            self.cfg.radius
        };
        let reveal = ((h - bar) / (full - bar)).clamp(0., 1.);
        let changed = (self.reveal < 0.36) != (reveal < 0.36);
        self.reveal = reveal;
        let amount = if self.playing {
            1.
        } else {
            (reveal * 2.).min(1.)
        };
        let glass = self.glass && amount > 0. && !self.reduce_transparency;
        let key = (fr, self.island, self.playing, glass);
        if self.last_scene == Some(key) {
            return;
        }
        // Submit the real panel bounds first. AppKit can resize the backing
        // store while we update the layer tree for this same display tick.
        let resized = self.last_scene.is_none_or(|prev| prev.0 != fr);
        self.last_scene = Some(key);
        if resized && frame(self.win) != fr {
            v!(self.win,"setFrame:display:",fr=>Rect,false=>bool);
        }
        let layout = (
            self.tab,
            self.has,
            self.island,
            self.playing,
            self.notice,
            if self.playing {
                reveal > 0.3
            } else {
                reveal > 0.
            },
        );
        let relayout = self.last_layout != Some(layout);
        self.last_layout = Some(layout);
        begin();
        let rect0 = rect(0., 0., w, h);
        if relayout && m!(self.win,"hasShadow";bool) != self.island {
            v!(self.win,"setHasShadow:",self.island=>bool);
        }
        hidden(self.blur, !glass);
        if glass {
            set_frame(self.blur, rect0);
            if self.last_mask != Some((r, self.island)) {
                v!(self.blur,"setMaskImage:",mask(r,self.island)=>Id);
                self.last_mask = Some((r, self.island));
            }
        }
        set_frame(
            self.tint,
            rect(0., 0., w, h + if self.island { 0. } else { 28. }),
        );
        corner(self.root, if self.island { r } else { 0. });
        corner(self.tint, r);
        let shade = if glass { amount } else { 0. };
        if self.last_shade != Some((shade, self.island)) {
            bg(self.tint, [0., 0., 0., 1. - shade * (1. - self.cfg.shade)]);
            edge(self.tint, 0.16 * shade);
            bg(self.edge, [1., 1., 1., 0.16 * shade]);
            v!(self.edge,"setHidden:",self.island||!glass=>bool);
            self.last_shade = Some((shade, self.island));
        }
        if !self.island {
            set_frame(self.edge, rect(0., h - 1., w, 1.));
        }
        let p = self.player();
        let cw = if self.island { 322. } else { 316. };
        if relayout {
            hidden(self.notice_view, !self.notice);
            // Prepare the AppKit subtree on the first resize while it is
            // transparent. Leave the compact player interactive until its fade.
            hidden(self.expanded, self.notice || !layout.5);
            set_frame(self.expanded, rect(0., 0., 460., full));
            set_frame(self.toolbar, rect(0., detail_h, 460., 54.));
            hidden(self.idle, self.has || self.tab != 0);
            hidden(self.content, self.tab == 0);
            set_frame(self.content, rect(0., 0., 460., detail_h));
            hidden(self.detail.root, !self.has || self.tab != 0);
            hidden(
                self.island_player.root,
                self.notice || reveal > 0.3 || !self.playing || !self.island,
            );
            hidden(
                self.notch_player.root,
                self.notice || reveal > 0.3 || !self.playing || self.island,
            );
        }
        if self.notice {
            set_frame(self.notice_view, rect((w - 352.) / 2., 0., 352., 56.));
        }
        if self.playing {
            if reveal < 0.3 {
                set_frame(
                    p.root,
                    rect(
                        (w - cw) / 2.,
                        h - bar + (bar - if self.island { 46. } else { 42. }) / 2.,
                        cw,
                        if self.island { 46. } else { 42. },
                    ),
                );
            }
            fade(
                p.root,
                (1. - reveal / 0.30) * ((self.activity - 0.55) / 0.45).clamp(0., 1.),
            );
            if changed {
                let active = if reveal >= 0.36 { &self.detail } else { p };
                active.bars.update(&self.signal);
                active.position(self.elapsed);
            }
        }
        let scale = (w / 460.).min(1.);
        // The text views and file grid keep one AppKit layout for the whole
        // spring. At the resting geometry this transform is the identity.
        if reveal > 0.3 && self.last_scale != Some((w, h, full)) {
            composite(self.expanded, 460., full, scale, (w - 460.) / 2., h - full);
            self.last_scale = Some((w, h, full));
        }
        fade(self.expanded, (reveal - 0.3) / 0.5);
        fade(
            if self.tab != 0 {
                self.content
            } else if self.has {
                self.detail.root
            } else {
                self.idle
            },
            (reveal - 0.55) / 0.45,
        );
        commit();
    }
}
