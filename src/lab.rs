use crate::{
    app::*, board::Board, media::*, model::*, motion::*, native::*, planner::Planner,
    settings::Settings, shelf::Shelf, ui::*, updates::Updates,
};
#[derive(Default)]
pub struct Lab {
    pub fixture: bool,
    pub cfg: Config,
    pub book: Book,
    pub book_ok: bool,
    pub prefs_ok: bool,
    pub dirty: bool,
    pub modified: f64,
    pub note: Id,
    pub save_label: Id,
    pub want: bool,
    pub wait: Id,
    pub typing: bool,
    pub stroke: Stroke,
    pub pulse: Id,
    pub stopping: bool,
    pub status: Id,
    pub hidden: bool,
    pub board: Board,
    pub media: Media,
    pub planner: Planner,
    pub shelf: Shelf,
    pub settings: Settings,
    pub updates: Updates,
}
impl Lab {
    pub fn new(fixture: bool, island: bool) -> Self {
        let mut x = Self {
            fixture,
            book_ok: true,
            prefs_ok: true,
            ..Default::default()
        };
        if fixture {
            x.cfg = Config {
                delay: 0.,
                close: 0.,
                island,
                height: 31.,
                offset: false,
                glass: true,
                wave: true,
                automatic: false,
                ..Default::default()
            }
        } else {
            (x.cfg, x.prefs_ok) = read(&home().join("Settings.json"));
            (x.book, x.book_ok) = read(&home().join("Notebook.json"));
            x.cfg.check()
        }
        x
    }
}
pub fn run(a: Id) {
    let id = string(m!(m!(cls("NSBundle"), "mainBundle"), "bundleIdentifier"));
    if id != "local.cove.preview2" {
        eprintln!("Open Cove.app to start Cove.");
        return;
    }
    // During a verified replacement the old process waits for this bundle
    // to start. Don't read the notebook until the old process has quit.
    let restarting = std::env::args_os()
        .nth(1)
        .is_some_and(|arg| arg == "--cove-update");
    let _ready = if restarting {
        let Some(signal) = crate::updates::signal_start() else {
            return;
        };
        Some(signal)
    } else {
        None
    };
    let wait = std::time::Duration::from_secs(if restarting { 12 } else { 0 });
    let Ok(_profile) = lock_profile(&home(), wait) else {
        eprintln!("Cove is already running or cannot open its profile.");
        return;
    };
    install(false, true, false);
    with(|s| {
        v!(a,"setDelegate:",s.target=>Id);
        let status = m!(cls("NSStatusBar"), "systemStatusBar");
        s.lab.status = retain(m!(status,"statusItemWithLength:",-1f64=>f64));
        let b = m!(s.lab.status, "button");
        v!(b,"setTitle:",ns(" Cove")=>Id);
        v!(b,"setImage:",m!(cls("NSImage"),"imageWithSystemSymbolName:accessibilityDescription:",ns("waveform.path")=>Id,ns("Cove")=>Id)=>Id);
        v!(b,"setImagePosition:",2isize=>isize);
        s.menu();
        let center = m!(cls("NSNotificationCenter"), "defaultCenter");
        for (k, sel) in [
            ("NSApplicationWillTerminateNotification", sel!("willQuit:")),
            (
                "NSApplicationDidChangeScreenParametersNotification",
                sel!("screenChanged:"),
            ),
            ("NSSystemTimeZoneDidChangeNotification", sel!("changed:")),
            ("NSCalendarDayChangedNotification", sel!("changed:")),
            ("EKEventStoreChangedNotification", sel!("changed:")),
        ] {
            v!(center,"addObserver:selector:name:object:",s.target=>Id,sel=>Id,ns(k)=>Id,NIL=>Id)
        }
        v!(m!(workspace(),"notificationCenter"),"addObserver:selector:name:object:",s.target=>Id,sel!("changed:")=>Id,ns("NSWorkspaceDidWakeNotification")=>Id,NIL=>Id);
        let nc = m!(workspace(), "notificationCenter");
        for name in [
            "NSWorkspaceDidLaunchApplicationNotification",
            "NSWorkspaceDidTerminateApplicationNotification",
        ] {
            v!(nc,"addObserver:selector:name:object:",s.target=>Id,sel!("lifeChanged:")=>Id,ns(name)=>Id,NIL=>Id);
        }
        for name in [
            "NSWorkspaceActiveSpaceDidChangeNotification",
            "NSWorkspaceDidWakeNotification",
        ] {
            v!(nc,"addObserver:selector:name:object:",s.target=>Id,sel!("spaceChanged:")=>Id,ns(name)=>Id,NIL=>Id);
        }
        v!(nc,"addObserver:selector:name:object:",s.target=>Id,sel!("accessChanged:")=>Id,ns("NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification")=>Id,NIL=>Id);
        let distributed = m!(cls("NSDistributedNotificationCenter"), "defaultCenter");
        for name in [
            "com.apple.Music.playerInfo",
            "com.apple.iTunes.playerInfo",
            "com.spotify.client.PlaybackStateChanged",
        ] {
            v!(distributed,"addObserver:selector:name:object:",s.target=>Id,sel!("playbackChanged:")=>Id,ns(name)=>Id,NIL=>Id);
        }
        s.anchor();
        s.visibility();
        if !s.lab.hidden {
            v!(s.panel.win, "orderFrontRegardless")
        }
        s.poll();
        s.refresh_players();
        s.plan_work();
        if s.lab.cfg.automatic {
            s.check_update(true)
        }
    });
    v!(a, "run")
}
impl Scene {
    pub fn setup(&mut self) {
        if self.lab.fixture {
            self.lab.board.custom = retain(m!(cls("NSPasteboard"), "pasteboardWithUniqueName"))
        }
        let w = self.panel.win;
        v!(w,"setLevel:",25isize=>isize);
        self.configure_spaces();
        v!(w,"setExcludedFromWindowsMenu:",true=>bool);
        v!(w,"setBecomesKeyOnlyIfNeeded:",true=>bool);
        v!(w,"setIgnoresMouseEvents:",self.lab.fixture=>bool);
        v!(w,"setDelegate:",self.target=>Id);
        // Enter/exit, moved, activeAlways and inVisibleRect. Cove is usually
        // an inactive accessory while the pointer is moving over another app.
        let track = m!(m!(cls("NSTrackingArea"),"alloc"),"initWithRect:options:owner:userInfo:",Rect::default()=>Rect,0x283usize=>usize,self.target=>Id,NIL=>Id);
        v!(self.panel.root,"addTrackingArea:",track=>Id);
        release(track);
        self.panel.configure(&self.lab.cfg);
        self.accept_files();
        self.select(self.lab.cfg.tabs()[0]);
        self.idle_status();
        if self.lab.updates.status.is_empty() {
            self.lab.updates.status = "Ready to check.".into()
        }
        self.plan_work();
    }
    // The shell has no permanent polling timer. Use the short cadence only for
    // features which currently need it. A media fallback is independent.
    pub fn plan_work(&mut self) {
        if self.lab.stopping {
            return;
        }
        let fast = self.lab.dirty
            || self.lab.board.on
            || (self.open && self.panel.tab == 2 && (self.lab.fixture || self.lab.cfg.linked[2]))
            || self.panel.notice
            || self.lab.updates.pending
            || (self.lab.settings.visible && self.lab.settings.page == 0);
        if fast && self.lab.pulse.is_null() {
            self.lab.pulse = timer(0.65, self.target, sel!("poll:"), true);
            v!(self.lab.pulse,"setTolerance:",0.055f64=>f64);
        } else if !fast && !self.lab.pulse.is_null() {
            v!(self.lab.pulse, "invalidate");
            self.lab.pulse = NIL;
        }
        self.plan_players();
    }
    pub fn shutdown(&mut self) {
        if self.lab.stopping {
            return;
        }
        self.lab.stopping = true;
        if !self.lab.fixture {
            for center in [
                m!(cls("NSDistributedNotificationCenter"), "defaultCenter"),
                m!(cls("NSNotificationCenter"), "defaultCenter"),
                m!(workspace(), "notificationCenter"),
            ] {
                v!(center,"removeObserver:",self.target=>Id);
            }
        }
        v!(self.lab.media.fallback, "invalidate");
        self.flush();
        self.cancel_wait();
        self.lab.media.tap.select(None);
        v!(self.lab.media.timer, "invalidate");
        v!(self.lab.pulse, "invalidate");
        v!(self.panel.win,"setDelegate:",NIL=>Id);
        v!(self.lab.settings.timer, "invalidate");
        self.lab.shelf.cleanup();
        self.lab.board.close()
    }
    pub fn menu(&self) {
        if self.lab.status.is_null() {
            return;
        }
        let menu = m!(cls("NSMenu"), "new");
        for (n, k, key) in [
            ("Cove", 0, ""),
            (if self.pinned { "Unpin" } else { "Pin open" }, 1, ""),
            (
                if self.lab.cfg.island {
                    "Switch to Notch"
                } else {
                    "Switch to Dynamic Island"
                },
                3,
                "",
            ),
            ("Settings…", 2, ","),
            ("Check for Updates…", 4, ""),
            ("Quit Cove", 5, "q"),
        ] {
            let b = m!(menu,"addItemWithTitle:action:keyEquivalent:",ns(n)=>Id,if k==0{NIL}else{sel!("change:")}=>Id,ns(key)=>Id);
            v!(b,"setTarget:",self.target=>Id);
            v!(b,"setTag:",k as isize=>isize)
        }
        v!(self.lab.status,"setMenu:",menu=>Id);
        release(menu)
    }
    pub fn idle_status(&self) {
        self.panel
            .player_prompt(self.lab.cfg.linked[0] || self.lab.cfg.linked[1]);
        for (i, &b) in self.panel.status.iter().enumerate() {
            let x = self.lab.media.status[i];
            text(
                b,
                match x {
                    "" if self.lab.cfg.linked[i] => "Waiting for player",
                    "" => "Connect",
                    "Closed" => "Open app",
                    "Connected" => "Ready · play a track",
                    _ => x,
                },
            )
        }
    }
    pub fn anchor(&mut self) {
        let display = screen();
        let mut fr = frame(display);
        #[repr(C)]
        struct Insets {
            top: f64,
            left: f64,
            bottom: f64,
            right: f64,
        }
        let inset = m!(display,"safeAreaInsets";Insets).top;
        fr.size.h -= if self.lab.cfg.offset {
            inset + 84.
        } else if self.lab.cfg.island || self.panel.playing {
            inset
        } else {
            0.
        };
        self.panel.area = fr;
        self.refresh()
    }
    fn configure_spaces(&self) {
        // Full-screen Spaces do not consistently forward presentation flags
        // to background accessory apps. Let AppKit enforce the Space policy.
        const COMMON: usize = 1 | 16 | 64; // all Spaces, stationary, ignores cycle
        const FULLSCREEN_NONE: usize = 1 << 9;
        const FULLSCREEN_AUXILIARY: usize = 1 << 8;
        let behavior = COMMON
            | if self.lab.cfg.fullscreen {
                FULLSCREEN_NONE
            } else {
                FULLSCREEN_AUXILIARY
            };
        if m!(self.panel.win, "collectionBehavior";usize) != behavior {
            v!(self.panel.win,"setCollectionBehavior:",behavior=>usize)
        }
    }
    pub fn visibility(&mut self) {
        let hidden = self.lab.cfg.fullscreen
            && (m!(m!(cls("NSApplication"),"sharedApplication"),"currentSystemPresentationOptions";usize)
                & (1 << 10)
                != 0);
        if self.lab.hidden != hidden && !self.lab.fixture {
            self.lab.hidden = hidden;
            self.sync_media();
            if hidden {
                self.cancel_wait();
                self.lab.media.scrub = None;
                if !self.pinned {
                    self.hover(false);
                }
                v!(self.panel.win,"orderOut:",NIL=>Id)
            } else {
                v!(self.panel.win, "orderFrontRegardless")
            }
        }
    }
    pub fn persist(&mut self) {
        if !self.lab.fixture
            && self.lab.prefs_ok
            && save(&home().join("Settings.json"), &self.lab.cfg).is_err()
        {
            self.lab.prefs_ok = false
        }
    }
    pub fn flush(&mut self) {
        if self.lab.dirty && self.lab.book_ok {
            let ok =
                self.lab.fixture || save(&home().join("Notebook.json"), &self.lab.book).is_ok();
            self.lab.dirty = !ok;
            self.lab.modified = now();
            text(
                self.lab.save_label,
                if ok {
                    "Saved locally"
                } else {
                    "Save failed · keep open"
                },
            )
        }
    }
    pub fn poll(&mut self) {
        if self.lab.dirty && now() - self.lab.modified > 0.38 {
            self.flush()
        }
        if self.lab.fixture {
            if self.panel.tab == 2 && self.open {
                self.countdown()
            }
            if self.lab.board.on {
                self.lab.board.capture();
            }
            return;
        }
        self.notice_tick();
        if self.lab.board.on {
            if self.lab.board.capture() {
                self.clip_rows()
            } else if self.lab.board.denied && self.panel.tab == 5 {
                self.select(5)
            }
        }
        if self.open && self.panel.tab == 2 {
            self.countdown();
            if now() - self.lab.planner.last > 60. {
                self.planner_refresh()
            }
        }
        if self.lab.settings.visible && self.lab.settings.page == 0 {
            self.login_refresh()
        }
    }
    pub fn apply(&mut self) {
        self.lab.cfg.check();
        self.persist();
        self.cancel_wait();
        self.panel.configure(&self.lab.cfg);
        self.idle_status();
        self.accept_files();
        if !self.lab.cfg.enabled[5] {
            self.lab.board.stop_and_clear()
        }
        if !self.lab.cfg.enabled[2] {
            self.lab.planner.events.clear();
            self.lab.planner.rev[0] += 1
        }
        if !self.lab.cfg.enabled[4] {
            self.lab.planner.reminders.clear();
            self.lab.planner.rev[1] += 1
        }
        if !self.lab.cfg.enabled[0] {
            for i in 0..2 {
                self.lab.media.rev_disable(i)
            }
        } else if self.lab.media.fallback.is_null() {
            self.refresh_players()
        }
        self.sync_media();
        if !self.lab.cfg.enabled[self.panel.tab] {
            self.select(self.lab.cfg.tabs()[0])
        } else {
            self.panel.tabs(self.target, self.panel.tab, self.pinned);
            self.refresh()
        }
        if !self.lab.fixture {
            self.configure_spaces();
            self.anchor();
            self.visibility();
            self.menu()
        }
    }
    pub fn held(&self) -> bool {
        self.pinned
            || self.lab.typing
            || self.lab.media.scrub.is_some()
            || self.lab.shelf.busy()
            || self.lab.shelf.incoming.is_some()
            || self.lab.hidden
    }
    pub fn cancel_wait(&mut self) {
        v!(self.lab.wait, "invalidate");
        self.lab.wait = NIL
    }
    fn defer(&mut self, on: bool) {
        if !self.lab.wait.is_null() && self.lab.want == on {
            return;
        }
        self.cancel_wait();
        if on == self.open {
            return;
        }
        let delay = if on {
            self.lab.cfg.delay
        } else {
            self.lab.cfg.close
        };
        if delay == 0. {
            self.hover(on)
        } else {
            self.lab.want = on;
            self.lab.wait = timer(delay / 1000., self.target, sel!("delay:"), false)
        }
    }
    pub fn tracking(&mut self) {
        if self.lab.fixture || self.held() {
            return;
        }
        self.pointer(m!(cls("NSEvent"),"mouseLocation";Point))
    }
    pub fn pointer(&mut self, pos: Point) {
        if self.held() {
            return;
        }
        let r = frame(self.panel.win);
        let x = pos.x - r.origin.x;
        let y = pos.y - r.origin.y;
        if self.panel.notice {
            if r.contains(pos) {
                self.lab.updates.expires = now() + 8.
            }
            return;
        }
        if !r.contains(pos) {
            self.defer(false)
        } else if self.open {
            self.cancel_wait()
        } else if self.lab.cfg.trigger == 0 {
            if self.panel.playing && (x >= r.size.w - 117. || y <= 13.) {
                self.cancel_wait()
            } else {
                self.defer(true)
            }
        }
    }
    pub fn pin(&mut self) {
        self.dismiss();
        self.cancel_wait();
        self.pinned = !self.pinned;
        self.panel.tabs(self.target, self.panel.tab, self.pinned);
        self.menu();
        if self.pinned {
            self.hover(true)
        } else {
            self.tracking()
        }
    }
    pub fn end_edit(&mut self) {
        self.lab.typing = false;
        m!(self.panel.win,"makeFirstResponder:",NIL=>Id;bool);
        v!(self.panel.win, "resignKeyWindow");
        self.flush();
        self.tracking()
    }
    pub fn handle(&mut self, e: Id) -> bool {
        let kind = m!(e,"type";usize);
        let p = m!(e,"locationInWindow";Point);
        let size = frame(self.panel.win).size;
        if kind == 10 {
            if m!(e,"keyCode";u16) == 53 {
                self.end_edit();
                return true;
            }
            let flags = m!(e,"modifierFlags";usize);
            if flags & (1 << 20) != 0 {
                let r = m!(self.panel.win, "firstResponder");
                let key = string(m!(e, "charactersIgnoringModifiers")).to_lowercase();
                if m!(r,"isKindOfClass:",cls("NSTextView")=>Id;bool) {
                    match &*key {
                        "s" => self.flush(),
                        "a" => v!(r,"selectAll:",NIL=>Id),
                        "c" => v!(r,"copy:",NIL=>Id),
                        "x" => v!(r,"cut:",NIL=>Id),
                        "v" => v!(r,"pasteAsPlainText:",NIL=>Id),
                        "z" => {
                            let u = m!(r, "undoManager");
                            if flags & (1 << 17) != 0 {
                                v!(u, "redo")
                            } else {
                                v!(u, "undo")
                            }
                        }
                        _ => return false,
                    }
                    return true;
                }
            }
        }
        if self.panel.notice {
            return false;
        }
        if (kind == 22 || kind == 31)
            && self.lab.cfg.trigger == 2
            && !self.held()
            && (!self.open || p.y >= size.h - 54.)
        {
            let on = if kind == 31 {
                let y = m!(e,"deltaY";f64);
                (y.abs() > m!(e,"deltaX";f64).abs()).then_some((y < 0.) != self.lab.cfg.reverse)
            } else if m!(e,"hasPreciseScrollingDeltas";bool) && m!(e,"momentumPhase";usize) == 0 {
                self.lab.stroke.read(
                    now(),
                    m!(e,"scrollingDeltaX";f64),
                    m!(e,"scrollingDeltaY";f64)
                        * if m!(e,"isDirectionInvertedFromDevice";bool) {
                            1.
                        } else {
                            -1.
                        },
                    m!(e,"phase";usize),
                    &self.lab.cfg,
                )
            } else {
                None
            };
            if let Some(on) = on {
                self.cancel_wait();
                self.hover(on)
            }
            return true;
        }
        if kind == 1 {
            self.cancel_wait();
            if let (Some(frac), Some(t)) = (self.panel.seek(p, false), &self.lab.media.active) {
                if t.seekable() {
                    let x = t.duration * frac;
                    self.lab.media.scrub = Some((t.clone(), x));
                    self.panel.audio(self.panel.signal, x, true);
                    return true;
                }
            }
            if !self.open && (!self.panel.playing || p.x < size.w - 113.) {
                if self.lab.cfg.trigger == 1 {
                    self.hover(true)
                } else {
                    self.pin()
                }
                return true;
            }
            if self.open && p.y < size.h - 54. && matches!(self.panel.tab, 3..=5) {
                let v = m!(self.panel.root,"hitTest:",p=>Point);
                if m!(v,"isKindOfClass:",cls("NSText")=>Id;bool)
                    || m!(v,"isKindOfClass:",cls("NSTextField")=>Id;bool)
                    || m!(v,"isKindOfClass:",cls("NSDatePicker")=>Id;bool)
                {
                    self.lab.typing = true;
                    v!(self.panel.win, "makeKeyWindow")
                }
            }
        }
        if (kind == 6 || kind == 2) && self.lab.media.scrub.is_some() {
            let (t, mut x) = self.lab.media.scrub.take().unwrap();
            if let Some(f) = self.panel.seek(p, true) {
                x = t.duration * f
            }
            self.panel.audio(self.panel.signal, x, true);
            if kind == 6 {
                self.lab.media.scrub = Some((t, x))
            } else {
                if self
                    .lab
                    .media
                    .active
                    .as_ref()
                    .is_some_and(|v| v.player == t.player && v.id == t.id && v.title == t.title)
                {
                    self.player_request(t.player, Action::Seek(x))
                }
                self.tracking()
            }
            return true;
        }
        false
    }
    pub fn select(&mut self, i: usize) {
        if !self.lab.cfg.enabled[i] {
            return;
        }
        if self.lab.typing {
            self.end_edit()
        }
        self.lab.planner.capture_draft();
        self.cancel_wait();
        self.lab.note = NIL;
        self.lab.save_label = NIL;
        self.lab.board.rows = NIL;
        self.lab.board.search = NIL;
        self.lab.planner.reset_views();
        self.lab.shelf.row = NIL;
        clear(self.panel.content);
        self.panel.tabs(self.target, i, self.pinned);
        match i {
            1 => self.shelf_view(),
            2 => self.calendar_view(),
            3 => self.notes_view(),
            4 => self.tasks_view(),
            5 => self.clips_view(),
            _ => (),
        }
        self.refresh()
    }
    pub fn edited(&mut self, v: Id) {
        if v == self.lab.note && !v.is_null() {
            self.lab.book.notes = string(m!(v, "string"));
            self.dirty()
        } else if self.panel.tab == 5 && v == self.lab.board.search {
            self.clip_rows()
        }
    }
    pub fn dirty(&mut self) {
        self.lab.dirty = true;
        self.lab.modified = now();
        text(self.lab.save_label, "Saving…")
    }
    pub fn change(&mut self, n: usize, v: Id) {
        match n {
            1 => self.pin(),
            2 => self.open_settings(self.lab.settings.page),
            3 => {
                self.lab.cfg.island = !self.lab.cfg.island;
                self.apply();
                self.settings_refresh()
            }
            4 => {
                self.open_settings(5);
                self.check_update(false)
            }
            5 => request_quit(),
            10..=15 => {
                if self.lab.shelf.incoming.is_none() {
                    self.select(n - 10)
                }
            }
            20..=22 => {
                if let Some(a) = &self.lab.media.active {
                    self.player_request(
                        a.player,
                        Action::Transport([b"Prev", b"PlPs", b"Next"][n - 20]),
                    )
                }
            }
            23..=24 => self.player_request(n - 23, Action::Connect),
            30..=39 => self.shelf_action(n),
            42 => {
                self.lab.planner.apple = m!(v,"selectedSegment";usize) == 1;
                self.select(4)
            }
            40..=59 => self.plan_action(n),
            60..=69 => self.board_action(n, v),
            70..=79 => self.update_action(n),
            100..=999 => self.setting(n, v),
            1000..=1199 => self.board_action(n, v),
            1200..=3000 => self.shelf_action(n),
            _ => self.task_action(n),
        }
    }
}
pub fn scroll(parent: Id, r: Rect, w: f64, h: f64) -> Id {
    let sc = alloc(cls("NSScrollView"), r);
    v!(sc,"setDrawsBackground:",false=>bool);
    v!(sc,"setHasVerticalScroller:",h>r.size.h=>bool);
    v!(sc,"setHasHorizontalScroller:",w>r.size.w=>bool);
    v!(sc,"setScrollerStyle:",1isize=>isize);
    let doc = child(NIL, rect(0., 0., w.max(r.size.w), h.max(r.size.h)));
    v!(sc,"setDocumentView:",doc=>Id);
    v!(parent,"addSubview:",sc=>Id);
    v!(doc,"scrollPoint:",Point{x:0.,y:(h-r.size.h).max(0.)}=>Point);
    doc
}
pub fn field(parent: Id, r: Rect, t: Id, tag: usize, hint: &str) -> Id {
    let v = alloc(cls("NSTextField"), r);
    v!(v,"setBezelStyle:",1isize=>isize);
    v!(v,"setPlaceholderString:",ns(hint)=>Id);
    v!(v,"setDelegate:",t=>Id);
    attach(parent, v, r, t, tag)
}
pub fn intro(
    parent: Id,
    t: Id,
    icon: &str,
    title: &str,
    body: &str,
    tag: usize,
    action: &str,
    c: [f64; 4],
) {
    symbol(parent, rect(200., 165., 60., 48.), icon, 33., c);
    label(
        parent,
        rect(10., 134., 440., 25.),
        title,
        18.,
        0.29,
        WHITE,
        true,
    );
    label(
        parent,
        rect(14., 101., 432., 22.),
        body,
        12.,
        0.,
        MUTED,
        true,
    );
    button(parent, rect(123., 52., 214., 32.), t, tag, action);
}
