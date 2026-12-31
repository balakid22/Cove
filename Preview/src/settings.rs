use crate::{app::*, model::*, motion::*, native::*, ui::*};
#[link(name = "ServiceManagement", kind = "framework")]
extern "C" {}
const PAGES: [&str; 6] = [
    "Behavior",
    "Appearance",
    "Modules",
    "Mini Player",
    "Productivity",
    "Updates",
];
const ICONS: [&str; 6] = [
    "cursorarrow.motionlines",
    "paintpalette",
    "square.grid.2x2",
    "music.note",
    "checklist",
    "arrow.triangle.2.circlepath",
];
#[derive(Default)]
pub struct Settings {
    pub win: Id,
    pub visible: bool,
    pub page: usize,
    pub login: usize,
    pub error: String,
    pub example: Id,
    pub timer: Id,
    pub start: f64,
    pub expanded: bool,
}
fn toggle(p: Id, t: Id, y: f64, k: usize, n: &str, on: bool) -> Id {
    let b =
        m!(cls("NSButton"),"checkboxWithTitle:target:action:",ns(n)=>Id,t=>Id,sel!("change:")=>Id);
    v!(b,"setState:",on as isize=>isize);
    attach(p, b, rect(20., y, 351., 24.), t, k)
}
fn small(p: Id, y: f64, s: &str) {
    label(p, rect(20., y, 435., 22.), s, 12., 0.05, MUTED, false);
}
fn title(p: Id, y: f64, s: &str) {
    label(p, rect(20., y, 438., 24.), s, 14., 0.28, WHITE, false);
}
fn line(p: Id, y: f64) {
    box_view(p, rect(20., y, 431., 1.), DIM, 0.);
}
fn value(k: usize, v: f64) -> String {
    match k {
        111 | 112 => format!("{v:.0} ms"),
        115 => format!("{:.0} ms", v * 1000.),
        116 | 132 => format!("{:.0}%", v * 100.),
        _ => format!("{v:.0} pt"),
    }
}
fn slider(p: Id, t: Id, y: f64, k: usize, n: &str, x: f64, min: f64, max: f64) {
    label(p, rect(20., y + 1., 147., 22.), n, 13., 0.12, WHITE, false);
    let b = m!(cls("NSSlider"),"sliderWithValue:minValue:maxValue:target:action:",x=>f64,min=>f64,max=>f64,t=>Id,sel!("change:")=>Id);
    v!(b,"setContinuous:",false=>bool);
    attach(p, b, rect(164., y, 207., 24.), t, k);
    let v = label(
        p,
        rect(376., y + 1., 80., 21.),
        &value(k, x),
        12.,
        0.19,
        MUTED,
        true,
    );
    v!(v,"setTag:",(k+5000)as isize=>isize)
}
fn login() -> Id {
    m!(cls("SMAppService"), "mainAppService")
}
impl Scene {
    pub fn open_settings(&mut self, page: usize) {
        if self.lab.settings.win.is_null() {
            let win = window(cls("NSWindow"), rect(0., 0., 642., 510.), 3);
            v!(win,"setTitle:",ns("Cove 2.0 Preview  ·  Settings")=>Id);
            v!(win,"setAppearance:",m!(cls("NSAppearance"),"appearanceNamed:",ns("NSAppearanceNameDarkAqua")=>Id)=>Id);
            v!(win,"setDelegate:",self.target=>Id);
            v!(win, "center");
            self.lab.settings.win = win
        }
        self.lab.settings.page = page;
        self.lab.settings.visible = true;
        self.settings_refresh();
        if !self.lab.fixture {
            activate();
            v!(self.lab.settings.win,"makeKeyAndOrderFront:",NIL=>Id)
        }
    }
    pub fn login_refresh(&mut self) {
        if self.lab.fixture {
            return;
        }
        if self.lab.settings.login != m!(login(),"status";usize) {
            self.settings_refresh()
        }
    }
    pub fn settings_refresh(&mut self) {
        let a = &mut self.lab.settings;
        if !a.visible {
            return;
        }
        v!(a.timer, "invalidate");
        a.timer = NIL;
        a.example = NIL;
        a.expanded = false;
        let root = child(NIL, rect(0., 0., 642., 510.));
        bg(root, [0.112, 0.117, 0.133, 1.]);
        v!(a.win,"setContentView:",root=>Id);
        let c = &self.lab.cfg;
        let t = self.target;
        let ink = c.accent();
        let side = box_view(
            root,
            rect(0., 0., 166., 510.),
            [0.082, 0.085, 0.098, 1.],
            0.,
        );
        let p = child(root, rect(171., 0., 471., 510.));
        symbol(side, rect(15., 449., 35., 38.), "waveform.path", 22., ink);
        label(
            side,
            rect(56., 457., 106., 24.),
            "Cove 2.0",
            17.,
            0.3,
            WHITE,
            false,
        );
        for i in 0..6 {
            let y = 390. - i as f64 * 43.;
            let r = rect(10., y, 146., 38.);
            let active = a.page == i;
            if active {
                box_view(side, r, [ink[0], ink[1], ink[2], 0.15], 10.);
            }
            symbol(
                side,
                rect(15., y, 31., 38.),
                ICONS[i],
                14.,
                if active { ink } else { MUTED },
            );
            label(
                side,
                rect(50., y + 8., 105., 21.),
                PAGES[i],
                13.,
                0.19,
                if active { ink } else { WHITE },
                false,
            );
            hit(side, r, t, 100 + i, PAGES[i]);
        }
        label(
            side,
            rect(16., 37., 140., 20.),
            "Preview  ·  2.0.0",
            12.,
            0.21,
            WHITE,
            false,
        );
        label(
            side,
            rect(16., 17., 142., 20.),
            if self.lab.prefs_ok {
                "Separate profile"
            } else {
                "Settings read-only"
            },
            11.,
            0.,
            MUTED,
            false,
        );
        label(
            p,
            rect(18., 450., 440., 34.),
            PAGES[a.page],
            24.,
            0.34,
            WHITE,
            false,
        );
        match a.page {
            0 => {
                segment(
                    p,
                    rect(19., 408., 433., 30.),
                    t,
                    110,
                    &["Hover", "Click", "Trackpad"],
                    c.trigger,
                );
                match c.trigger {
                    0 => slider(p, t, 373., 111, "Hover delay", c.delay, 0., 1200.),
                    1 => small(p, 373., "Click the island to open. Pin it to keep it open."),
                    _ => {
                        slider(p, t, 373., 113, "Swipe distance", c.distance, 8., 80.);
                        toggle(p, t, 344., 114, "Reverse swipe direction", c.reverse);
                    }
                }
                slider(p, t, 310., 112, "Close delay", c.close, 0., 1500.);
                line(p, 298.);
                slider(p, t, 265., 115, "Spring duration", c.duration, 0.18, 0.85);
                slider(p, t, 232., 116, "Bounce", c.bounce, 0., 0.4);
                let preview = box_view(p, rect(20., 159., 216., 62.), [0.13, 0.35, 0.41, 1.], 10.);
                a.example = box_view(preview, rect(68., 32., 80., 20.), BLACK, 10.);
                button(p, rect(245., 176., 207., 30.), t, 117, "Try spring");
                toggle(p, t, 121., 118, "Auto-hide in full screen", c.fullscreen);
                if !self.lab.fixture {
                    a.login = m!(login(),"status";usize)
                }
                toggle(
                    p,
                    t,
                    87.,
                    119,
                    if a.login == 2 {
                        "Remove pending login request"
                    } else {
                        "Launch at Login"
                    },
                    a.login == 1,
                );
                button(p, rect(293., 84., 159., 28.), t, 120, "Open Login Items…");
                small(
                    p,
                    56.,
                    if !a.error.is_empty() {
                        &a.error
                    } else if a.login == 2 {
                        "Approve Cove 2.0 Preview in Login Items to finish."
                    } else {
                        "Login applies only to Cove 2.0 Preview."
                    },
                );
                button(p, rect(285., 14., 167., 30.), t, 121, "Reset Behavior");
            }
            1 => {
                segment(
                    p,
                    rect(20., 403., 432., 31.),
                    t,
                    130,
                    &["Notch", "Dynamic Island"],
                    c.island as usize,
                );
                toggle(p, t, 367., 131, "Show below the original Cove", c.offset);
                segment(
                    p,
                    rect(20., 323., 432., 31.),
                    t,
                    133,
                    &["Solid black", "Glass"],
                    c.glass as usize,
                );
                slider(p, t, 285., 132, "Glass tint", c.shade, 0.20, 0.85);
                slider(p, t, 252., 134, "Width", c.width, 100., 340.);
                slider(p, t, 219., 135, "Height", c.height, 22., 48.);
                if c.island {
                    slider(p, t, 186., 136, "Top gap", c.gap, 3., 40.)
                } else {
                    slider(p, t, 186., 137, "Corner radius", c.radius, 0., 24.)
                }
                line(p, 170.);
                title(p, 136., "Accent color");
                for (i, name) in ["Mint", "Sky", "Lilac", "Peach"].iter().enumerate() {
                    button(
                        p,
                        rect(19. + 82. * i as f64, 93., 77., 30.),
                        t,
                        140 + i,
                        name,
                    );
                }
                let well = alloc(cls("NSColorWell"), rect(367., 93., 81., 30.));
                v!(well,"setColor:",color([(c.rgb>>16&255)as f64/255.,(c.rgb>>8&255)as f64/255.,(c.rgb&255)as f64/255.,1.])=>Id);
                attach(p, well, frame(well), t, 144);
                small(
                    p,
                    58.,
                    &format!(
                        "Custom sRGB   #{:06X}    ·    Dark accents are lifted for legibility.",
                        c.rgb
                    ),
                );
                button(p, rect(277., 15., 174., 31.), t, 145, "Reset Appearance");
            }
            2 => {
                small(
                    p,
                    411.,
                    "Drag the grips or use arrows. Keep at least one enabled.",
                );
                for (j, &i) in c.order.iter().enumerate() {
                    let y = 345. - 53. * j as f64;
                    let row = box_view(p, rect(18., y, 434., 46.), [1., 1., 1., 0.055], 10.);
                    let b = toggle(row, t, 11., 150 + i, NAMES[i], c.enabled[i]);
                    set_frame(b, rect(20., 11., 211., 24.));
                    let grip = rect(250., 6., 72., 34.);
                    symbol(row, grip, "line.3.horizontal", 15., MUTED);
                    let handle = alloc(cls("CoveRustGrip"), grip);
                    v!(handle,"setTag:",(800+j)as isize=>isize);
                    v!(handle,"setToolTip:",ns("Drag to reorder")=>Id);
                    v!(row,"addSubview:",handle=>Id);
                    v!(b,"setEnabled:",!c.enabled[i]||c.tabs().len()>1=>bool);
                    for d in 0..2 {
                        let b = button(
                            row,
                            rect(336. + 43. * d as f64, 8., 38., 30.),
                            t,
                            160 + j * 2 + d,
                            if d == 0 { "↑" } else { "↓" },
                        );
                        v!(b,"setEnabled:",if d==0{j>0}else{j<5}=>bool);
                    }
                }
                button(p, rect(296., 19., 156., 30.), t, 172, "Reset Order");
            }
            3 => {
                title(p, 408., "Follow");
                segment(
                    p,
                    rect(20., 365., 432., 31.),
                    t,
                    180,
                    &["Automatic", "Apple Music", "Spotify"],
                    c.follow,
                );
                for (i, name) in crate::media::TITLES.iter().enumerate() {
                    let y = 300. - 67. * i as f64;
                    title(p, y, name);
                    small(
                        p,
                        y - 21.,
                        if self.lab.media.status[i].is_empty() {
                            "Not connected"
                        } else {
                            self.lab.media.status[i]
                        },
                    );
                    button(
                        p,
                        rect(237., y - 12., 94., 30.),
                        t,
                        23 + i,
                        if c.linked[i] { "Retry" } else { "Connect" },
                    );
                    let off = button(p, rect(335., y - 12., 117., 30.), t, 181 + i, "Disconnect");
                    v!(off,"setEnabled:",c.linked[i]=>bool);
                }
                line(p, 193.);
                toggle(p, t, 150., 183, "Show waveform while playing", c.wave);
                button(p, rect(362., 149., 89., 29.), t, 184, "Retry");
                small(
                    p,
                    112.,
                    if self.lab.media.tap.failed {
                        "No signal. Check System Audio Recording and retry."
                    } else {
                        "Only the selected player’s audio is measured."
                    },
                );
                small(
                    p,
                    87.,
                    "No microphone, audio files or simulated bars in live mode.",
                );
                button(p, rect(20., 25., 227., 31.), t, 185, "Privacy & Security…");
            }
            4 => {
                for (i, n) in ["Calendar", "Apple Reminders"].iter().enumerate() {
                    let y = 393. - 81. * i as f64;
                    title(p, y, n);
                    small(
                        p,
                        y - 26.,
                        if c.linked[2 + i] {
                            "Connected"
                        } else {
                            "Optional full access"
                        },
                    );
                    button(
                        p,
                        rect(323., y - 10., 128., 31.),
                        t,
                        190 + i,
                        if c.linked[2 + i] {
                            "Disconnect"
                        } else {
                            "Connect"
                        },
                    );
                }
                line(p, 263.);
                title(p, 218., "Clipboard history");
                small(
                    p,
                    185.,
                    &format!(
                        "{} entries    ·    {}    ·    Cleared on quit",
                        self.lab.board.items.len(),
                        if self.lab.board.on {
                            "Recording"
                        } else {
                            "Paused"
                        }
                    ),
                );
                button(p, rect(22., 135., 158., 31.), t, 192, "Stop and Clear");
                small(
                    p,
                    82.,
                    "Notes and local tasks use a separate, unencrypted notebook.",
                );
                button(p, rect(21., 29., 205., 31.), t, 185, "Privacy & Security…");
            }
            _ => {
                toggle(
                    p,
                    t,
                    402.,
                    200,
                    "Check for updates when Cove opens",
                    c.automatic,
                );
                toggle(p, t, 366., 201, "Include public betas", c.beta);
                line(p, 338.);
                title(p, 289., "GitHub releases");
                small(p, 254., &self.lab.updates.status);
                let check = button(p, rect(19., 202., 210., 32.), t, 70, "Check for Updates");
                v!(check,"setEnabled:",!self.lab.updates.checking=>bool);
                button(p, rect(236., 202., 213., 32.), t, 71, "Release Notes");
                if self.lab.updates.installable() {
                    button(
                        p,
                        rect(19., 148., 304., 32.),
                        t,
                        74,
                        if self.lab.updates.confirm {
                            "Confirm update and restart"
                        } else {
                            "Update and Restart"
                        },
                    );
                }
                small(p, 94., "Only a signed preview release can update this app.");
                small(p, 69., "The regular Cove installer stays separate.");
                if self.lab.updates.confirm {
                    small(p, 32., "Restarting clears the Shelf and clipboard history.")
                }
            }
        }
    }
    pub fn preview_step(&mut self, t: Id) {
        let a = &mut self.lab.settings;
        if a.timer != t {
            return;
        }
        let x = if a.expanded { 1. } else { 0. };
        let c = &self.lab.cfg;
        let progress = if m!(workspace(),"accessibilityDisplayShouldReduceMotion";bool) {
            x
        } else {
            Motion::end(1. - x)
                .tuned(x, now() - a.start, c.duration, c.bounce)
                .x
        };
        set_frame(
            a.example,
            rect(
                68. - 48. * progress,
                32. - 26. * progress,
                80. + 96. * progress,
                20. + 26. * progress,
            ),
        );
        if x == progress {
            v!(t, "invalidate");
            a.timer = NIL
        }
    }
    pub fn setting(&mut self, k: usize, v: Id) {
        let c = &mut self.lab.cfg;
        let selected = || m!(v,"selectedSegment";usize);
        let on = || m!(v,"state";isize) == 1;
        let x = if matches!(k,111..=113|115|116|132|134..=137) {
            let raw = m!(v,"doubleValue";f64);
            let x = if matches!(k, 115 | 116 | 132) {
                (raw * 100.).round() / 100.
            } else {
                raw.round()
            };
            text(
                m!(m!(v,"superview"),"viewWithTag:",(5000+k)as isize=>isize),
                &value(k, x),
            );
            x
        } else {
            0.
        };
        match k {
            100..=105 => {
                self.open_settings(k - 100);
                return;
            }
            110 => c.trigger = selected(),
            111 => c.delay = x,
            112 => c.close = x,
            113 => c.distance = x,
            114 => c.reverse = on(),
            115 => c.duration = x,
            116 => c.bounce = x,
            117 => {
                let a = &mut self.lab.settings;
                if a.timer.is_null() {
                    a.expanded ^= true;
                    a.start = now();
                    a.timer = timer(1. / 60., self.target, sel!("previewStep:"), true)
                }
                return;
            }
            118 => c.fullscreen = on(),
            119 if !self.lab.fixture => {
                let b = login();
                let st = m!(b,"status";usize);
                let ok = if st == 2 || st == 1 {
                    m!(b,"unregisterAndReturnError:",NIL=>Id;bool)
                } else {
                    m!(b,"registerAndReturnError:",NIL=>Id;bool)
                };
                self.lab.settings.error = if ok {
                    String::new()
                } else {
                    "macOS couldn’t change this request. Check Login Items.".into()
                }
            }
            120 if !self.lab.fixture => {
                v!(cls("SMAppService"), "openSystemSettingsLoginItems");
                return;
            }
            121 => {
                let d = Config::default();
                c.trigger = d.trigger;
                c.delay = d.delay;
                c.close = d.close;
                c.distance = d.distance;
                c.reverse = false;
                c.fullscreen = false;
                c.duration = d.duration;
                c.bounce = d.bounce
            }
            130 => c.island = selected() == 1,
            131 => c.offset = on(),
            132 => c.shade = x,
            133 => c.glass = selected() == 1,
            134 => c.width = x,
            135 => c.height = x,
            136 => c.gap = x,
            137 => c.radius = x,
            140..=143 => c.rgb = COLORS[k - 140],
            144 => {
                let col = m!(m!(v,"color"),"colorUsingColorSpace:",m!(cls("NSColorSpace"),"sRGBColorSpace")=>Id);
                if col.is_null() {
                    return;
                }
                c.rgb = [
                    m!(col,"redComponent";f64),
                    m!(col,"greenComponent";f64),
                    m!(col,"blueComponent";f64),
                ]
                .into_iter()
                .fold(0, |sum, a| {
                    (sum << 8) | (a.clamp(0., 1.) * 255.).round() as u32
                })
            }
            145 => {
                let d = Config::default();
                c.width = d.width;
                c.height = d.height;
                c.gap = d.gap;
                c.radius = d.radius;
                c.island = d.island;
                c.rgb = d.rgb;
                c.glass = d.glass;
                c.shade = d.shade
            }
            150..=155 => {
                if on() || c.tabs().len() > 1 {
                    c.enabled[k - 150] = on()
                }
            }
            160..=171 => {
                let j = (k - 160) / 2;
                if k % 2 == 0 && j > 0 {
                    c.order.swap(j, j - 1)
                } else if k % 2 == 1 && j < 5 {
                    c.order.swap(j, j + 1)
                }
            }
            172 => c.order = Config::default().order,
            180 => c.follow = selected(),
            181 | 182 => self.disconnect(k - 181),
            183 => c.wave = on(),
            184 => self.lab.media.tap.select(None),
            185 => {
                open("x-apple.systempreferences:com.apple.preference.security?Privacy");
                return;
            }
            190 | 191 => {
                if c.linked[k - 188] {
                    self.plan_disconnect(k - 190)
                } else {
                    self.consent(k - 190)
                }
                return;
            }
            192 => {
                self.lab.board.stop_and_clear();
                if self.panel.tab == 5 {
                    self.select(5)
                }
            }
            200 => c.automatic = on(),
            201 => {
                c.beta = on();
                self.lab.updates.clear();
                self.dismiss()
            }
            _ => return,
        }
        self.apply();
        if !matches!(k,111..=113|115|116|132|134..=137|144) {
            self.settings_refresh()
        }
    }
}

// Only the grip participates in a reorder drag. The switch and arrows keep
// their own native click and accessibility actions.
pub fn register_grip() {
    make_class(
        "NSControl",
        "CoveRustGrip",
        &[
            (sel!("mouseDown:"), press as *const (), c"v@:@"),
            (sel!("mouseDragged:"), slide as *const (), c"v@:@"),
            (sel!("mouseUp:"), lift as *const (), c"v@:@"),
        ],
    );
}
extern "C" fn press(v: Id, _: Id, _: Id) {
    let row = m!(v, "superview");
    edge(row, 0.6)
}
extern "C" fn slide(v: Id, _: Id, e: Id) {
    let ix = m!(v,"tag";usize) - 800;
    let p = m!(e,"locationInWindow";Point);
    let dy = (p.y - (368. - 53. * ix as f64)).clamp(-53. * (5 - ix) as f64, 53. * ix as f64);
    let row = m!(v, "superview");
    let mut r = frame(row);
    r.origin.y = 345. - 53. * ix as f64 + dy;
    set_frame(row, r)
}
fn reorder(order: &mut [usize; 6], from: usize, to: usize) {
    if from < to {
        order[from..=to].rotate_left(1)
    } else if to < from {
        order[to..=from].rotate_right(1)
    }
}
extern "C" fn lift(v: Id, _: Id, e: Id) {
    let from = m!(v,"tag";usize) - 800;
    let y = m!(e,"locationInWindow";Point).y;
    let to = ((368. - y) / 53.).round().clamp(0., 5.) as usize;
    post(move |s| {
        if from < 6 {
            reorder(&mut s.lab.cfg.order, from, to);
            s.apply();
            s.settings_refresh()
        }
    })
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn reordered() {
        let mut v = [0, 1, 2, 3, 4, 5];
        reorder(&mut v, 4, 1);
        assert_eq!(v, [0, 4, 1, 2, 3, 5]);
        reorder(&mut v, 1, 4);
        assert_eq!(v, [0, 1, 2, 3, 4, 5])
    }
}
