use crate::{app::*, native::*, signal::Spectrum, tap::Tap};
use std::sync::Arc;
pub const TITLES: [&str; 2] = ["Apple Music", "Spotify"];
pub(crate) const BUNDLES: [&str; 2] = ["com.apple.Music", "com.spotify.client"];
#[derive(Clone, Debug, Default)]
pub struct Track {
    pub player: usize,
    pub pid: i32,
    pub id: String,
    pub title: String,
    pub artist: String,
    pub album: String,
    pub duration: f64,
    pub pos: f64,
    pub at: f64,
    pub playing: bool,
    pub cover: Arc<Vec<u8>>,
}
impl Track {
    pub fn elapsed(&self) -> f64 {
        (self.pos + if self.playing { now() - self.at } else { 0. })
            .max(0.)
            .min(self.duration)
    }
    pub fn seekable(&self) -> bool {
        self.duration > 0. && !self.id.starts_with("spotify:ad:")
    }
    pub fn fixture() -> Self {
        Self {
            player: 1,
            title: "Cove Test Signal".into(),
            artist: "Local simulation".into(),
            duration: 224.,
            pos: 84.,
            playing: true,
            at: now(),
            ..Default::default()
        }
    }
}
#[link(name = "CoreServices", kind = "framework")]
extern "C" {
    fn AEDeterminePermissionToAutomateTarget(d: Id, c: u32, e: u32, prompt: u8) -> i32;
}
type Key = &'static [u8; 4];
fn cc(s: Key) -> u32 {
    u32::from_be_bytes(*s)
}
fn ae() -> Id {
    cls("NSAppleEventDescriptor")
}
fn code(s: Key) -> Id {
    m!(ae(),"descriptorWithTypeCode:",cc(s)=>u32)
}
fn obj(kind: Key, form: Key, value: Id, parent: Id) -> Id {
    let r = m!(ae(), "recordDescriptor");
    for (k, x) in [
        (b"want", code(kind)),
        (b"form", m!(ae(),"descriptorWithEnumCode:",cc(form)=>u32)),
        (b"seld", value),
        (
            b"from",
            if parent.is_null() {
                m!(ae(), "nullDescriptor")
            } else {
                parent
            },
        ),
    ] {
        if x.is_null() {
            return NIL;
        }
        v!(r,"setDescriptor:forKeyword:",x=>Id,cc(k)=>u32)
    }
    m!(r,"coerceToDescriptorType:",cc(b"obj ")=>u32)
}
fn prop(k: Key, p: Id) -> Id {
    obj(b"prop", b"prop", code(k), p)
}
struct Client {
    target: Id,
    i: usize,
}
impl Client {
    fn send(&self, suite: Key, cmd: Key, subject: Id, value: Id) -> Result<Id, ()> {
        let e = m!(ae(),"appleEventWithEventClass:eventID:targetDescriptor:returnID:transactionID:",cc(suite)=>u32,cc(cmd)=>u32,self.target=>Id,-1i16=>i16,0i32=>i32);
        for (key, x) in [(b"----", subject), (b"data", value)] {
            if !x.is_null() {
                v!(e,"setParamDescriptor:forKeyword:",x=>Id,cc(key)=>u32)
            }
        }
        let r = m!(e,"sendEventWithOptions:timeout:error:",0x20013usize=>usize,1.5f64=>f64,NIL=>Id);
        if r.is_null()
            || m!(m!(r,"paramDescriptorForKeyword:",cc(b"errn")=>u32),"int32Value";i32) != 0
        {
            return Err(());
        }
        let d = m!(r,"paramDescriptorForKeyword:",cc(b"----")=>u32);
        Ok(if m!(d,"descriptorType";u32) == cc(b"null") {
            NIL
        } else {
            d
        })
    }
    fn get(&self, k: Key, p: Id) -> Id {
        let x = prop(k, p);
        if x.is_null() {
            NIL
        } else {
            self.send(b"core", b"getd", x, NIL).unwrap_or(NIL)
        }
    }
    fn text(&self, k: Key, p: Id) -> String {
        string(m!(self.get(k, p), "stringValue"))
    }
    fn identity(&self, t: Id) -> (String, String) {
        (
            self.text(if self.i == 0 { b"pPIS" } else { b"ID  " }, t),
            self.text(b"pnam", t),
        )
    }
    fn read(
        &self,
        pid: i32,
        previous: Option<&Track>,
        action: Action,
    ) -> Result<Option<Track>, ()> {
        let t = prop(b"pTrk", NIL);
        if t.is_null() {
            return Err(());
        }
        match action {
            Action::Transport(k) => {
                self.send(if self.i == 0 { b"hook" } else { b"spfy" }, k, NIL, NIL)?;
            }
            Action::Seek(n) => {
                let old = previous.ok_or(())?;
                if !old.seekable()
                    || !n.is_finite()
                    || self.identity(t) != (old.id.clone(), old.title.clone())
                {
                    return Err(());
                }
                let p = prop(b"pPos", NIL);
                if p.is_null() {
                    return Err(());
                }
                self.send(
                    b"core",
                    b"setd",
                    p,
                    m!(ae(),"descriptorWithDouble:",n.clamp(0.,old.duration)=>f64),
                )?;
            }
            Action::Connect => {
                let d = m!(self.target, "aeDesc");
                if d.is_null()
                    || unsafe {
                        AEDeterminePermissionToAutomateTarget(d, cc(b"****"), cc(b"****"), 1)
                    } != 0
                {
                    return Err(());
                }
            }
            _ => (),
        }
        let st = m!(self.get(b"pPlS",NIL),"enumCodeValue";u32);
        if st == 0 {
            return Err(());
        }
        if st == cc(b"kPSS") {
            return Ok(None);
        }
        // For a paused player the state read is enough until the next
        // notification, interaction, or bounded metadata refresh.
        if matches!(action, Action::Heartbeat) && st == cc(b"kPSp") {
            if previous.is_none() {
                return Ok(None);
            }
            if let Some(prev) = previous.filter(|v| !v.playing && v.pid == pid) {
                return Ok(Some(prev.clone()));
            }
        }
        let (id, title) = self.identity(t);
        if title.is_empty() {
            return Ok(None);
        }
        let mut track = if let Some(c) = previous.filter(|c| {
            !id.is_empty() && c.id == id && c.title == title && c.duration > 0. && c.pid == pid
        }) {
            c.clone()
        } else {
            let d =
                m!(self.get(b"pDur",t),"doubleValue";f64) / if self.i == 1 { 1000. } else { 1. };
            Track {
                player: self.i,
                pid,
                id,
                title,
                artist: self.text(b"pArt", t),
                album: self.text(b"pAlb", t),
                duration: if d.is_finite() { d.max(0.) } else { 0. },
                ..Default::default()
            }
        };
        track.playing = st == cc(b"kPSP");
        track.pos = m!(self.get(b"pPos",NIL),"doubleValue";f64).max(0.);
        track.at = now();
        Ok(Some(track))
    }
    fn art(&self, track: &Track) -> Option<Vec<u8>> {
        let t = prop(b"pTrk", NIL);
        if t.is_null() || self.identity(t) != (track.id.clone(), track.title.clone()) {
            return None;
        }
        if self.i == 1 {
            return crate::net::fetch(&self.text(b"aUrl", t), 8 << 20, true);
        }
        let art = obj(
            b"cArt",
            b"indx",
            m!(ae(),"descriptorWithInt32:",1i32=>i32),
            t,
        );
        if art.is_null() {
            return None;
        }
        for k in [b"pRaw", b"pPCT"] {
            let v = bytes(m!(self.get(k, art), "data"), 8 << 20);
            if !v.is_empty() {
                return Some(v);
            }
        }
        None
    }
}
#[derive(Clone, Copy)]
pub enum Action {
    Connect,
    Poll,
    Heartbeat,
    Transport(Key),
    Seek(f64),
}
fn pid(i: usize) -> i32 {
    let a = m!(cls("NSRunningApplication"),"runningApplicationsWithBundleIdentifier:",ns(BUNDLES[i])=>Id);
    m!(m!(a,"firstObject"),"processIdentifier";i32)
}
// Keep a main-thread reference to the exact application instance.
// Cached process IDs are never used for transport, seek, or permission requests.
struct RunningPlayer {
    app: Id,
    pid: i32,
}
impl RunningPlayer {
    fn resolve(i: usize, pid: i32) -> Option<Self> {
        let app =
            m!(cls("NSRunningApplication"),"runningApplicationWithProcessIdentifier:",pid=>i32);
        if app.is_null()
            || string(m!(app, "bundleIdentifier")) != BUNDLES[i]
            || m!(app,"isTerminated";bool)
        {
            None
        } else {
            Some(Self {
                app: retain(app),
                pid,
            })
        }
    }
    fn current(&self) -> Option<i32> {
        (!m!(self.app,"isTerminated";bool)).then_some(self.pid)
    }
}
impl Drop for RunningPlayer {
    fn drop(&mut self) {
        release(self.app)
    }
}
#[derive(Default)]
pub struct Media {
    processes: [Option<RunningPlayer>; 2],
    player_visible: bool,
    again: [bool; 2],
    tracks: [Option<Track>; 2],
    rev: [u64; 2],
    start: [f64; 2],
    busy: [bool; 2],
    pub status: [&'static str; 2],
    pub active: Option<Track>,
    pub tap: Tap,
    pub spectrum: Spectrum,
    pub timer: Id,
    pub fallback: Id,
    cadence: u32,
    hint_time: [f64; 2],
    trailing: [bool; 2],
    full_read: [f64; 2],
    pub scrub: Option<(Track, f64)>,
    pub seen: f64,
}
impl Media {
    fn interval(&self, enabled: bool, linked: &[bool]) -> u32 {
        let connected = |i: usize| linked[i] && self.status[i] != "Closed";
        if !enabled || !(0..2).any(connected) {
            return 0;
        }
        if self.player_visible
            || (0..2).any(|i| connected(i) && self.tracks[i].as_ref().is_some_and(|t| t.playing))
        {
            3000
        } else {
            12000
        }
    }
    fn brief(&self, i: usize, clock: f64) -> bool {
        !self.player_visible
            && self.status[i] == "Connected"
            && clock - self.full_read[i] < 23.5
            && self.tracks[i].as_ref().is_none_or(|t| !t.playing)
    }
    fn chosen(&self, follow: usize) -> Option<Track> {
        if follow != 0 {
            return self.tracks[follow - 1].clone();
        }
        self.tracks
            .iter()
            .flatten()
            .max_by(|a, b| {
                a.playing
                    .cmp(&b.playing)
                    .then_with(|| self.start[a.player].total_cmp(&self.start[b.player]))
            })
            .cloned()
    }
}
impl Scene {
    pub fn plan_players(&mut self) {
        let visible = self.open && self.panel.tab == 0 && !self.lab.hidden;
        if self.lab.media.player_visible != visible {
            self.lab.media.player_visible = visible;
            if visible && !self.lab.fixture && self.lab.cfg.enabled[0] {
                for i in 0..2 {
                    if self.lab.cfg.linked[i]
                        && self.lab.media.status[i] != "Closed"
                        && now() - self.lab.media.full_read[i] > 2.5
                    {
                        self.player_request(i, Action::Poll)
                    }
                }
            }
        }
        let cadence = self.lab.media.interval(
            !self.lab.fixture && self.lab.cfg.enabled[0],
            &self.lab.cfg.linked,
        );
        let d = &mut self.lab.media;
        if d.cadence == cadence {
            return;
        }
        d.cadence = cadence;
        v!(d.fallback, "invalidate");
        d.fallback = NIL;
        if cadence != 0 {
            d.fallback = timer(
                cadence as f64 / 1000.,
                self.target,
                sel!("refreshPlayers:"),
                true,
            );
            v!(d.fallback,"setTolerance:",0.16f64=>f64);
        }
    }
    pub fn media_hint(&mut self, i: usize, lifecycle: bool) {
        if self.lab.fixture || !self.lab.cfg.enabled[0] || !self.lab.cfg.linked[i] {
            return;
        }
        // A relaunched player has a new process. Discard stale requests
        // even when the previous process was still replying at shutdown.
        if lifecycle {
            self.lab.media.rev_disable(i);
            self.lab.media.status[i] = "";
        }
        let now = now();
        let last = self.lab.media.hint_time[i];
        // Keep the last edge of a quick pause/restart. A burst of notifications
        // gets just one pending callback per player, even during another read.
        if !lifecycle && now - last < 0.35 {
            if !self.lab.media.trailing[i] {
                self.lab.media.trailing[i] = true;
                post_in(0.36 - (now - last), move |s| {
                    if s.lab.media.trailing[i]
                        && s.lab.media.hint_time[i] == last
                        && !s.lab.stopping
                    {
                        s.lab.media.trailing[i] = false;
                        s.media_hint(i, false)
                    }
                })
            }
            return;
        }
        self.lab.media.trailing[i] = false;
        self.lab.media.hint_time[i] = now;
        if self.lab.media.busy[i] {
            self.lab.media.again[i] = true;
            return;
        }
        self.player_request(i, Action::Poll)
    }
    pub fn refresh_players(&mut self) {
        if self.lab.fixture || !self.lab.cfg.enabled[0] {
            return;
        }
        for i in 0..2 {
            if !self.lab.cfg.linked[i] || self.lab.media.status[i] == "Closed" {
                continue;
            }
            let brief = self.lab.media.brief(i, now());
            self.player_request(
                i,
                if brief {
                    Action::Heartbeat
                } else {
                    Action::Poll
                },
            )
        }
    }
    pub fn disconnect(&mut self, i: usize) {
        self.lab.cfg.linked[i] = false;
        self.lab.media.rev_disable(i);
        self.sync_media();
        self.persist()
    }
    pub fn player_request(&mut self, i: usize, a: Action) {
        if self.lab.fixture || !self.lab.cfg.enabled[0] {
            return;
        }
        let auth = matches!(a, Action::Connect);
        let media = &mut self.lab.media;
        if !auth && !self.lab.cfg.linked[i]
            || media.busy[i] && matches!(a, Action::Poll | Action::Heartbeat)
        {
            return;
        }
        // Only background reads use a cached application. Commands still
        // resolve the selected process and check again before sending.
        let passive = matches!(a, Action::Poll | Action::Heartbeat);
        let known = media.processes[i]
            .as_ref()
            .filter(|_| passive)
            .and_then(RunningPlayer::current);
        let cached = known.is_some();
        let p = if passive { known.unwrap_or(0) } else { pid(i) };
        if !passive && p <= 0 && !auth {
            media.rev_disable(i);
            media.status[i] = "Closed";
            self.sync_media();
            self.idle_status();
            self.settings_refresh();
            return;
        }
        if auth && p <= 0 {
            let url = m!(workspace(),"URLForApplicationWithBundleIdentifier:",ns(BUNDLES[i])=>Id);
            if url.is_null() || !m!(workspace(),"openURL:",url=>Id;bool) {
                media.status[i] = "App unavailable";
                self.idle_status();
                self.settings_refresh();
                return;
            }
        }
        if !matches!(a, Action::Heartbeat) {
            media.full_read[i] = now()
        }
        media.busy[i] = true;
        media.rev[i] += 1;
        let rev = media.rev[i];
        let previous = media.tracks[i].clone();
        if auth {
            media.status[i] = "Connecting…";
            self.idle_status();
            self.settings_refresh()
        }
        background(move || {
            let mut p = if passive && !cached { pid(i) } else { p };
            if passive && p <= 0 {
                post(move |s| {
                    let media = &mut s.lab.media;
                    if media.rev[i] != rev {
                        return;
                    }
                    media.rev_disable(i);
                    media.status[i] = "Closed";
                    s.sync_media();
                    s.idle_status();
                    s.settings_refresh();
                });
                return;
            }
            if auth {
                for _ in 0..80 {
                    if p > 0 {
                        break;
                    }
                    std::thread::sleep(std::time::Duration::from_millis(100));
                    p = pid(i)
                }
            }
            let c = Client {
                i,
                target: m!(ae(),"descriptorWithProcessIdentifier:",p=>i32),
            };
            let r = if p > 0 && (passive || pid(i) == p) {
                c.read(p, previous.as_ref(), a)
            } else {
                Err(())
            };
            let art = r
                .as_ref()
                .ok()
                .and_then(|t| t.as_ref())
                .filter(|t| {
                    t.cover.is_empty()
                        && (auth
                            || previous
                                .as_ref()
                                .is_none_or(|o| o.id != t.id || o.title != t.title))
                })
                .cloned();
            post(move |s| {
                let media = &mut s.lab.media;
                if media.rev[i] != rev {
                    return;
                }
                media.busy[i] = false;
                if std::mem::take(&mut media.again[i]) {
                    post(move |s| {
                        let d = &s.lab.media;
                        if d.rev[i] == rev && !d.busy[i] {
                            s.player_request(i, Action::Poll)
                        }
                    })
                }
                if r.is_err() {
                    media.processes[i] = None;
                } else if !cached {
                    media.processes[i] = RunningPlayer::resolve(i, p);
                }
                let old = media.status[i];
                if let Ok(mut track) = r {
                    if matches!(a, Action::Poll | Action::Heartbeat) && old == "Connected" {
                        let unchanged = match (&track, &media.tracks[i]) {
                            (None, None) => true,
                            (Some(x), Some(y)) => {
                                !x.playing
                                    && !y.playing
                                    && x.pid == y.pid
                                    && x.id == y.id
                                    && x.title == y.title
                                    && x.pos == y.pos
                                    && x.duration == y.duration
                            }
                            _ => false,
                        };
                        if unchanged {
                            return;
                        }
                    }
                    if let Some(t) = track.as_mut() {
                        if let Some(c) = media.tracks[i]
                            .as_ref()
                            .filter(|c| c.id == t.id && c.title == t.title)
                        {
                            t.cover = c.cover.clone()
                        }
                        if t.playing && !media.tracks[i].as_ref().is_some_and(|o| o.playing) {
                            media.start[i] = now()
                        }
                    }
                    media.tracks[i] = track;
                    media.status[i] = "Connected";
                    s.lab.cfg.linked[i] = true;
                } else {
                    media.status[i] = "Retry";
                    media.tracks[i] = None
                }
                let change = old != media.status[i];
                if auth {
                    s.persist()
                }
                s.sync_media();
                if auth || change {
                    s.idle_status();
                    s.settings_refresh()
                }
            });
            if let Some(t) = art {
                if let Some(v) = c.art(&t) {
                    post(move |s| {
                        if let Some(cur) = s.lab.media.tracks[i]
                            .as_mut()
                            .filter(|x| x.id == t.id && x.title == t.title && x.pid == p)
                        {
                            cur.cover = Arc::new(v);
                            s.sync_media()
                        }
                    })
                }
            }
        });
    }
    pub fn sync_media(&mut self) {
        let c = &self.lab.cfg;
        let d = &mut self.lab.media;
        let active = if c.enabled[0] {
            d.chosen(c.follow)
        } else {
            None
        };
        let changed = match (&active, &d.active) {
            (Some(a), Some(b)) => {
                a.id != b.id
                    || a.player != b.player
                    || a.title != b.title
                    || a.playing != b.playing
                    || a.artist != b.artist
                    || a.duration != b.duration
                    || !Arc::ptr_eq(&a.cover, &b.cover)
            }
            (None, None) => false,
            _ => true,
        };
        let playing = active.as_ref().is_some_and(|t| t.playing);
        let wave = c.wave
            && playing
            && !self.lab.hidden
            && !m!(workspace(),"accessibilityDisplayShouldReduceMotion";bool);
        let key = active
            .as_ref()
            .filter(|_| wave && !self.lab.fixture)
            .map(|t| (t.pid, t.player));
        d.tap.select(key);
        let show = wave && !d.tap.failed;
        let playing_changed = playing != self.panel.playing;
        if !show || changed {
            d.spectrum = Spectrum::default();
        }
        if changed {
            self.panel.metadata(active.as_ref());
        }
        d.active = active;
        let interval = if self.lab.hidden {
            0.
        } else if show {
            1. / 30.
        } else if playing {
            0.25
        } else {
            0.
        };
        if !self.lab.fixture
            && (d.timer.is_null() && interval != 0.
                || !d.timer.is_null() && m!(d.timer,"timeInterval";f64) != interval)
        {
            v!(d.timer, "invalidate");
            d.timer = if interval > 0. {
                timer(interval, self.target, sel!("live:"), true)
            } else {
                NIL
            }
        }
        self.panel.show_bars(show);
        if playing_changed && !self.lab.fixture {
            self.animate(self.open)
        }
        if changed {
            if self.lab.fixture {
                self.refresh()
            } else {
                self.anchor()
            }
        }
        self.live_tick();
    }
    pub fn live_tick(&mut self) {
        let d = &mut self.lab.media;
        let Some(t) = &d.active else { return };
        if d.scrub.is_some() {
            return;
        }
        let elapsed = t.elapsed();
        let seek = now() - d.seen >= 0.24;
        if seek {
            d.seen = now()
        }
        d.spectrum.advance(&d.tap.take());
        self.panel.audio(d.spectrum.0, elapsed, seek);
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn no_fallback_when_all_sources_are_offline() {
        let mut m = Media::default();
        assert_eq!(m.interval(true, &[false, false]), 0);
        m.status = ["Closed", "Closed"];
        assert_eq!(m.interval(true, &[true, true]), 0);
        m.status[0] = "Connected";
        assert_eq!(m.interval(true, &[false, true]), 0);
        assert_eq!(m.interval(false, &[true, true]), 0);
    }
    #[test]
    fn cadence_tracks_live_sources() {
        let mut m = Media::default();
        m.tracks[1] = Some(Track::fixture());
        assert_eq!(m.interval(true, &[true, false]), 12000);
        assert_eq!(m.interval(true, &[true, true]), 3000);
        m.tracks[1].as_mut().unwrap().playing = false;
        assert_eq!(m.interval(true, &[true, true]), 12000);
    }
    #[test]
    fn paused_heartbeat_is_bounded_and_visible_player_refreshes() {
        let mut m = Media::default();
        m.status[0] = "Connected";
        m.full_read[0] = 10.;
        let mut t = Track::fixture();
        t.playing = false;
        m.tracks[0] = Some(t);
        assert!(m.brief(0, 28.));
        assert!(!m.brief(0, 34.));
        m.player_visible = true;
        assert!(!m.brief(0, 12.));
        assert_eq!(m.interval(true, &[true, false]), 3000);
        m.player_visible = false;
        m.tracks[0].as_mut().unwrap().playing = true;
        assert!(!m.brief(0, 12.));
        m.again[0] = true;
        m.trailing[0] = true;
        m.rev_disable(0);
        assert!(!m.trailing[0]);
        assert!(!m.again[0] && !m.brief(0, 2.) && m.tracks[0].is_none());
    }
    #[test]
    fn source_and_ad() {
        let mut m = Media::default();
        let mut a = Track::fixture();
        a.player = 0;
        a.id = "spotify:ad:1".into();
        assert!(!a.seekable());
        m.tracks = [Some(a), Some(Track::fixture())];
        m.start = [2., 3.];
        assert_eq!(m.chosen(0).unwrap().player, 1);
        m.tracks[1].as_mut().unwrap().playing = false;
        assert_eq!(m.chosen(0).unwrap().player, 0);
        assert_eq!(m.chosen(2).unwrap().player, 1)
    }
}

impl Media {
    pub fn rev_disable(&mut self, i: usize) {
        self.rev[i] += 1;
        self.busy[i] = false;
        self.tracks[i] = None;
        self.status[i] = "";
        self.full_read[i] = 0.;
        self.again[i] = false;
        self.trailing[i] = false;
        self.processes[i] = None;
    }
}
#[cfg(test)]
mod native_tests {
    use super::*;
    #[test]
    fn automation_objects_without_sending() {
        let _p = Pool::new();
        let target = m!(ae(),"descriptorWithProcessIdentifier:",std::process::id()as i32=>i32);
        assert!(!m!(target, "aeDesc").is_null());
        let t = prop(b"pTrk", NIL);
        assert!(!t.is_null());
        let artist = prop(b"pArt", t);
        assert_eq!(m!(artist,"descriptorType";u32), cc(b"obj "));
        let event = m!(ae(),"appleEventWithEventClass:eventID:targetDescriptor:returnID:transactionID:",cc(b"core")=>u32,cc(b"getd")=>u32,target=>Id,-1i16=>i16,0i32=>i32);
        assert!(!event.is_null() && respond(event, sel!("sendEventWithOptions:timeout:error:")));
    }
}
