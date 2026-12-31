use crate::{motion::*, native::*, signal::*, ui::*};
use std::cell::RefCell;

// All AppKit callbacks run on the main run loop. A synchronous notification
// during setFrame must not create a second mutable reference to this driver.
thread_local! {static SCENE:RefCell<Option<Scene>>=const{RefCell::new(None)};}
pub fn with<T>(f: impl FnOnce(&mut Scene) -> T) -> T {
    SCENE.with(|cell| f(cell.borrow_mut().as_mut().expect("scene installed")))
}
pub fn event(f: impl FnOnce(&mut Scene)) {
    SCENE.with(|cell| {
        if let Ok(mut guard) = cell.try_borrow_mut() {
            if let Some(s) = guard.as_mut() {
                f(s);
                s.plan_work();
            }
        }
    })
}
pub fn screen() -> Id {
    m!(m!(cls("NSScreen"), "screens"), "firstObject")
}
fn runloop() -> Id {
    m!(cls("NSRunLoop"), "mainRunLoop")
}
fn common() -> Id {
    unsafe { NSRunLoopCommonModes }
}
pub fn fps() -> usize {
    m!(screen(),"maximumFramesPerSecond";usize)
}
#[derive(Default)]
pub struct Probe {
    pub times: Vec<f64>,
    pub work: Vec<f64>,
    pub targets: Vec<f64>,
}
impl Probe {
    pub fn reset(&mut self) {
        self.times.clear();
        self.work.clear();
        self.targets.clear();
    }
}

struct Feed {
    meter: Meter,
    input: Vec<f32>,
    spectrum: Spectrum,
    step: usize,
    start: f64,
    timer: Id,
}
impl Feed {
    fn start(target: Id) -> Self {
        let t = m!(cls("NSTimer"),"timerWithTimeInterval:target:selector:userInfo:repeats:",
            (1./30.)=>f64,target=>Id,sel!("audio:")=>Id,NIL=>Id,true=>bool);
        v!(runloop(),"addTimer:forMode:",t=>Id,common()=>Id);
        Self {
            meter: Meter::new(48000.),
            input: samples(48000, 2, 123),
            spectrum: Spectrum::default(),
            step: 0,
            start: now(),
            timer: t,
        }
    }
    fn tick(&mut self, panel: &mut Panel) {
        let offset = self.step % 30 * 3200;
        let pcm = &self.input[offset..offset + 3200];
        self.meter.process(pcm, 1600, 2, 0);
        self.meter.process(&pcm[1..], 1600, 2, 1);
        self.spectrum.advance(&self.meter.take());
        let elapsed = (84. + (now() - self.start)) % 224.;
        let seek = (self.step * 4) / 30 != ((self.step + 1) * 4) / 30;
        panel.audio(self.spectrum.0, elapsed, seek);
        self.step += 1;
    }
}
impl Drop for Feed {
    fn drop(&mut self) {
        v!(self.timer, "invalidate")
    }
}

pub struct Scene {
    pub lab: crate::lab::Lab,
    pub panel: Panel,
    pub probe: Probe,
    pub target: Id,
    pub link: Id,
    pub open: bool,
    activity: Motion,
    source: Motion,
    pub pinned: bool,
    pub benchmark: bool,
    pub step: f64,
    origin: Motion,
    position: Motion,
    start: f64,
    feed: Option<Feed>,
}
impl Scene {
    pub fn playing(&mut self, on: bool) {
        self.panel.activity = on as u8 as f64;
        self.activity = Motion::end(self.panel.activity);
        self.panel.metadata(
            if on {
                Some(crate::media::Track::fixture())
            } else {
                None
            }
            .as_ref(),
        );
        self.feed = if on {
            Some(Feed::start(self.target))
        } else {
            None
        };
        if let Some(f) = &mut self.feed {
            f.tick(&mut self.panel);
        }
        self.panel.render(self.position.x);
    }
    pub fn refresh(&mut self) {
        self.panel.render(self.position.x);
        self.panel
            .audio(self.panel.signal, self.panel.elapsed, true);
    }
    pub fn hover(&mut self, open: bool) {
        if self.open == open {
            return;
        }
        self.cancel_wait();
        self.animate(open)
    }
    pub fn animate(&mut self, open: bool) {
        self.source = self.activity;
        self.open = open;
        self.start = now();
        self.origin = self.position;
        let reduce = m!(m!(cls("NSWorkspace"),"sharedWorkspace"),"accessibilityDisplayShouldReduceMotion";bool);
        if reduce && !self.benchmark {
            self.stop_link();
            self.activity = Motion::end(self.panel.playing as u8 as f64);
            self.panel.activity = self.activity.x;
            self.position = Motion::end(if open { 1. } else { 0. });
            self.panel.render(self.position.x);
            return;
        }
        // Reversals retain the active display link and spring velocity.
        if !self.link.is_null() {
            self.advance(self.step);
            return;
        }
        let mut display = m!(self.panel.win, "screen");
        if display.is_null() || self.benchmark {
            display = screen();
        }
        let link =
            m!(display,"displayLinkWithTarget:selector:",self.target=>Id,sel!("advance:")=>Id);
        if link.is_null() {
            self.advance(10.);
            return;
        }
        self.link = link;
        v!(link,"addToRunLoop:forMode:",runloop()=>Id,common()=>Id);
        self.advance(self.step);
    }
    fn stop_link(&mut self) {
        if !self.link.is_null() {
            let old = self.link;
            self.link = NIL;
            v!(old, "invalidate");
        }
    }
    fn advance(&mut self, t: f64) {
        let stop = if self.open { 1. } else { 0. };
        let dst = self.panel.playing as u8 as f64;
        if self.source.x != dst || self.source.v != 0. {
            self.activity = self
                .source
                .tuned(dst, t, self.lab.cfg.duration, self.lab.cfg.bounce);
            self.panel.activity = self.activity.x;
        }
        self.position = self
            .origin
            .tuned(stop, t, self.lab.cfg.duration, self.lab.cfg.bounce);
        self.panel.render(self.position.x);
        if self.position.v == 0.
            && self.position.x == stop
            && self.activity.x == dst
            && self.activity.v == 0.
        {
            self.stop_link();
        }
    }
}
extern "C" fn tick(_: Id, _: Id, link: Id) {
    event(|s| {
        if link != s.link {
            return;
        }
        let start = now();
        let _pool = Pool::new();
        let target = m!(link,"targetTimestamp";f64);
        let elapsed = target - s.start;
        if elapsed > s.step {
            let closing = !s.open && s.position.x > 0.;
            s.advance(elapsed);
            // A synchronous tracking callback during setFrame cannot borrow
            // the scene. Reconcile at the final close, never poll while idle.
            if closing && s.position.x == 0. && !s.benchmark && s.lab.cfg.trigger == 0 {
                s.tracking();
            }
        }
        if s.benchmark {
            v!(s.panel.root, "layoutSubtreeIfNeeded");
            v!(s.panel.root, "displayIfNeeded");
            s.probe.times.push(start);
            s.probe.targets.push(target);
            s.probe.work.push((now() - start) * 1000.);
        }
    });
}
extern "C" fn audio(_: Id, _: Id, timer: Id) {
    let _pool = Pool::new();
    event(|s| {
        if let Some(f) = &mut s.feed {
            if f.timer == timer {
                f.tick(&mut s.panel)
            }
        }
    })
}
type Work = Box<dyn FnOnce(&mut Scene) + Send>;
extern "C" {
    static _dispatch_main_q: u8;
    fn dispatch_async_f(q: Id, context: Id, invoke: extern "C" fn(Id));
    fn dispatch_after_f(when: u64, q: Id, context: Id, invoke: extern "C" fn(Id));
    fn dispatch_time(when: u64, delta: i64) -> u64;
    fn objc_msgSendSuper();
    fn dispatch_get_global_queue(priority: isize, flags: usize) -> Id;
}
extern "C" fn deliver(item: Id) {
    let _pool = Pool::new();
    SCENE.with(|cell| {
        if let Ok(mut lock) = cell.try_borrow_mut() {
            let task = unsafe { Box::from_raw(item.cast::<Work>()) };
            if let Some(s) = lock.as_mut() {
                task(s);
                s.plan_work();
            }
        } else {
            unsafe { dispatch_async_f(std::ptr::addr_of!(_dispatch_main_q) as Id, item, deliver) }
        }
    })
}
type Background = Box<dyn FnOnce() + Send>;
extern "C" fn work(item: Id) {
    let _pool = Pool::new();
    let task = unsafe { Box::from_raw(item.cast::<Background>()) };
    task()
}
pub fn background(f: impl FnOnce() + Send + 'static) {
    let task: Background = Box::new(f);
    unsafe {
        dispatch_async_f(
            dispatch_get_global_queue(0, 0),
            Box::into_raw(Box::new(task)).cast(),
            work,
        )
    }
}
pub fn post_in(seconds: f64, f: impl FnOnce(&mut Scene) + Send + 'static) {
    let task: Work = Box::new(f);
    unsafe {
        let when = dispatch_time(0, (seconds * 1e9) as i64);
        dispatch_after_f(
            when,
            std::ptr::addr_of!(_dispatch_main_q) as Id,
            Box::into_raw(Box::new(task)).cast(),
            deliver,
        )
    }
}
pub fn post(f: impl FnOnce(&mut Scene) + Send + 'static) {
    let task: Work = Box::new(f);
    unsafe {
        dispatch_async_f(
            std::ptr::addr_of!(_dispatch_main_q) as Id,
            Box::into_raw(Box::new(task)).cast(),
            deliver,
        )
    }
}
extern "C" fn change(_: Id, _: Id, sender: Id) {
    event(|s| s.change(m!(sender,"tag";usize), sender))
}
extern "C" fn live(_: Id, _: Id, _: Id) {
    event(|s| s.live_tick())
}
extern "C" fn poll(_: Id, _: Id, _: Id) {
    event(|s| s.poll())
}
extern "C" fn hover_timer(_: Id, _: Id, t: Id) {
    event(|s| {
        if s.lab.wait == t {
            s.lab.wait = NIL;
            let on = s.lab.want;
            if !s.held() {
                if !s.lab.fixture && !s.benchmark && s.lab.cfg.trigger == 0 {
                    let pos = m!(cls("NSEvent"),"mouseLocation";Point);
                    if frame(s.panel.win).contains(pos) != on {
                        return;
                    }
                }
                s.hover(on)
            }
        }
    })
}
extern "C" fn edited(_: Id, _: Id, n: Id) {
    event(|s| s.edited(m!(n, "object")))
}
extern "C" fn store_changed(_: Id, _: Id, _: Id) {
    post(|s| s.planner_refresh())
}
extern "C" fn screen_changed(_: Id, _: Id, _: Id) {
    event(|s| {
        s.anchor();
        s.visibility()
    })
}
extern "C" fn access_changed(_: Id, _: Id, _: Id) {
    post(|s| {
        s.panel.accessibility_changed();
        s.sync_media();
        s.refresh()
    })
}
extern "C" fn space_changed(_: Id, _: Id, _: Id) {
    post(|s| {
        s.visibility();
        if !s.lab.hidden {
            s.tracking()
        }
    })
}
extern "C" fn life_changed(_: Id, _: Id, n: Id) {
    let app = m!(m!(n,"userInfo"),"objectForKey:",ns("NSWorkspaceApplicationKey")=>Id);
    let id = string(m!(app, "bundleIdentifier"));
    if let Some(i) = crate::media::BUNDLES.iter().position(|&k| k == id) {
        post(move |s| s.media_hint(i, true))
    }
}
extern "C" fn playback_changed(_: Id, _: Id, n: Id) {
    // A notification is only a hint. Never read its metadata or trust its sender.
    let name = string(m!(n, "name"));
    let i = usize::from(name == "com.spotify.client.PlaybackStateChanged");
    post(move |s| s.media_hint(i, false))
}
extern "C" fn refresh_players(_: Id, _: Id, t: Id) {
    event(|s| {
        if t == s.lab.media.fallback {
            s.refresh_players()
        }
    })
}
extern "C" fn should_quit(_: Id, _: Id, _: Id) -> usize {
    let mut ok = false;
    event(|s| {
        s.flush();
        ok = !s.lab.dirty;
        if !ok {
            s.pinned = true;
            s.select(if s.lab.cfg.enabled[3] {
                3
            } else {
                s.lab.cfg.tabs()[0]
            });
            s.hover(true);
            text(
                s.lab.save_label,
                "Save failed. Copy your changes before quitting.",
            );
            s.menu();
        }
    });
    if !ok {
        activate();
        let alert = m!(cls("NSAlert"), "new");
        v!(alert,"setMessageText:",ns("Cove couldn’t save your changes.")=>Id);
        v!(alert,"setInformativeText:",ns("Keep Cove open to retry saving. If you quit now, recent edits to notes and local reminders will be lost.")=>Id);
        m!(alert,"addButtonWithTitle:",ns("Keep Open")=>Id);
        let discard = m!(alert,"addButtonWithTitle:",ns("Quit Without Saving")=>Id);
        v!(discard,"setHasDestructiveAction:",true=>bool);
        ok = m!(alert,"runModal";isize) == 1001;
        release(alert);
    }
    usize::from(ok)
}
pub fn request_quit() {
    // NSApp must ask the delegate outside the mutable scene callback.
    v!(m!(cls("NSApplication"),"sharedApplication"),"performSelector:withObject:afterDelay:",sel!("terminate:")=>Id,NIL=>Id,0.0f64=>f64);
}
extern "C" fn save(_: Id, _: Id, _: Id) {
    event(|s| s.shutdown())
}
extern "C" fn key(_: Id, _: Id) -> bool {
    true
}
#[repr(C)]
struct Super {
    this: Id,
    base: Id,
}
extern "C" fn send(win: Id, cmd: Id, e: Id) {
    let mut handled = false;
    event(|s| {
        if s.panel.win == win {
            handled = s.handle(e)
        }
    });
    if !handled {
        let mut base = Super {
            this: win,
            base: cls("NSPanel"),
        };
        let call: unsafe extern "C" fn(*mut Super, Id, Id) =
            unsafe { std::mem::transmute(objc_msgSendSuper as *const ()) };
        unsafe { call(&mut base, cmd, e) }
    }
}
extern "C" fn pointer(_: Id, _: Id, _: Id) {
    event(|s| {
        if !s.lab.fixture {
            s.tracking()
        }
    })
}
extern "C" fn on_resign(_: Id, _: Id, n: Id) {
    event(|s| {
        if m!(n, "object") == s.panel.win {
            s.lab.typing = false;
            s.flush();
            s.tracking()
        }
    })
}
extern "C" fn order_out(_: Id, _: Id, _: Id) {
    event(|s| {
        s.lab.settings.visible = false;
        s.tracking()
    })
}
extern "C" fn share(_: Id, _: Id, _: Id, _: Id) {
    post(|s| s.share_end(false))
}
extern "C" fn share_failed(_: Id, _: Id, _: Id, _: Id, err: Id) {
    let failed = m!(err,"code";isize) != 3072;
    post(move |s| s.share_end(failed))
}
extern "C" fn preview_step(_: Id, _: Id, t: Id) {
    event(|s| s.preview_step(t))
}

extern "C" fn unconstrained(_: Id, _: Id, r: Rect, _: Id) -> Rect {
    r
}
pub fn install(bench: bool, island: bool, playing: bool) {
    let target_class = make_class(
        "NSObject",
        "CoveRustLocalDriver",
        &[
            #[cfg(feature = "diagnostics")]
            (sel!("stage:"), crate::bench::stage as *const (), c"v@:@"),
            (sel!("audio:"), audio as *const (), c"v@:@"),
            (sel!("advance:"), tick as *const (), c"v@:@"),
            (sel!("mouseEntered:"), pointer as *const (), c"v@:@"),
            (sel!("mouseMoved:"), pointer as *const (), c"v@:@"),
            (sel!("mouseExited:"), pointer as *const (), c"v@:@"),
            (sel!("change:"), change as *const (), c"v@:@"),
            (sel!("live:"), live as *const (), c"v@:@"),
            (sel!("poll:"), poll as *const (), c"v@:@"),
            (sel!("accessChanged:"), access_changed as *const (), c"v@:@"),
            (sel!("spaceChanged:"), space_changed as *const (), c"v@:@"),
            (sel!("lifeChanged:"), life_changed as *const (), c"v@:@"),
            (
                sel!("playbackChanged:"),
                playback_changed as *const (),
                c"v@:@",
            ),
            (
                sel!("refreshPlayers:"),
                refresh_players as *const (),
                c"v@:@",
            ),
            (sel!("delay:"), hover_timer as *const (), c"v@:@"),
            (sel!("textDidChange:"), edited as *const (), c"v@:@"),
            (sel!("controlTextDidChange:"), edited as *const (), c"v@:@"),
            (sel!("changed:"), store_changed as *const (), c"v@:@"),
            (sel!("screenChanged:"), screen_changed as *const (), c"v@:@"),
            (sel!("willQuit:"), save as *const (), c"v@:@"),
            (
                sel!("applicationShouldTerminate:"),
                should_quit as *const (),
                c"Q@:@",
            ),
            (sel!("windowDidResignKey:"), on_resign as *const (), c"v@:@"),
            (sel!("windowWillClose:"), order_out as *const (), c"v@:@"),
            (
                sel!("sharingService:didShareItems:"),
                share as *const (),
                c"v@:@@",
            ),
            (
                sel!("sharingService:didFailToShareItems:error:"),
                share_failed as *const (),
                c"v@:@@@",
            ),
            (sel!("previewStep:"), preview_step as *const (), c"v@:@"),
        ],
    );
    let panel_class = make_class(
        "NSPanel",
        "CoveRustLocalPanel",
        &[
            (sel!("canBecomeKeyWindow"), key as *const (), c"B@:"),
            (sel!("sendEvent:"), send as *const (), c"v@:@"),
            (
                sel!("constrainFrameRect:toScreen:"),
                unconstrained as *const (),
                c"{CGRect={CGPoint=dd}{CGSize=dd}}@:{CGRect={CGPoint=dd}{CGSize=dd}}@",
            ),
        ],
    );
    let target = m!(target_class, "new");
    crate::settings::register_grip();
    crate::shelf::install_classes();
    let panel = Panel::new(target, panel_class, frame(screen()), island, playing);
    let mut scene = Scene {
        lab: crate::lab::Lab::new(bench, island),
        panel,
        probe: Probe::default(),
        target,
        link: NIL,
        open: false,
        activity: Motion::end(playing as u8 as f64),
        source: Motion::default(),
        pinned: false,
        benchmark: bench,
        step: 1. / fps().max(60) as f64,
        origin: Motion::default(),
        position: Motion::default(),
        start: now(),
        feed: None,
    };
    scene.setup();
    if playing {
        scene.playing(true);
    }
    SCENE.with(|c| *c.borrow_mut() = Some(scene));
}
pub fn teardown() {
    SCENE.with(|cell| {
        if let Some(mut s) = cell.borrow_mut().take() {
            s.shutdown();
            s.stop_link();
            s.feed = None;

            v!(s.panel.win, "release");
            v!(s.target, "release");
            if !s.lab.settings.win.is_null() {
                v!(s.lab.settings.win,"setDelegate:",NIL=>Id);
                release(s.lab.settings.win);
            }
        }
    });
}
