#![cfg_attr(not(feature = "diagnostics"), allow(dead_code))]
use crate::{app::*, motion::Point, native::*};

fn gaps(v: &[f64]) -> Vec<f64> {
    v.windows(2).map(|p| (p[1] - p[0]) * 1000.).collect()
}
use std::cell::RefCell;
use std::collections::VecDeque;
use std::io::Write;

struct Phase {
    action: &'static str,
    cycle: i32,
    duration: f64,
    capture: Option<String>,
}
struct Measurement {
    action: &'static str,
    cycle: i32,
    submit: f64,
    t: f64,
    t0: f64,
}
struct Plan {
    activity: Id,
    steps: VecDeque<Phase>,
    current: Option<(Measurement, Option<String>)>,
}
thread_local! {static PLAN: RefCell<Option<Plan>>=const{RefCell::new(None)};}

fn begin(action: &'static str, cycle: i32) -> Measurement {
    with(|s| s.probe.reset());
    let t = now();
    let t0 = cpu();
    let submit = if action == "rest" || action == "warm" {
        0.
    } else {
        with(|s| {
            let old = frame(s.panel.win);
            let open = action == "open";
            let p = Point {
                x: old.origin.x + 25.,
                y: if open {
                    old.origin.y + 22.
                } else {
                    old.origin.y - 100.
                },
            };
            s.pointer(p);
            let first = (now() - t) * 1000.;
            assert_eq!(s.open, open);
            assert_ne!(frame(s.panel.win), old);
            first
        })
    };
    Measurement {
        action,
        cycle,
        submit,
        t,
        t0,
    }
}
fn finish(m: Measurement) {
    let Measurement {
        action,
        cycle,
        submit,
        t,
        t0,
    } = m;
    if action == "warm" {
        return;
    }
    let used = cpu() - t0;
    let elapsed = (now() - t) * 1000.;
    let (footprint, rss) = memory();
    with(|s| {
        if !s.link.is_null() || (action != "rest" && s.probe.times.len() <= 3) || elapsed > 2000. {
            eprintln!("Incomplete or interrupted timing window: {action} {cycle}, {elapsed:.1} ms, {} ticks",s.probe.times.len());
            std::process::exit(2);
        }
        assert!(!m!(s.panel.win,"isVisible";bool));
        if cycle == 0 {
            return;
        }
        let fr = frame(s.panel.win);
        let hz = fps();
        let mode = format!(
            "{}-{}",
            if s.panel.island { "island" } else { "notch" },
            if s.panel.playing { "playing" } else { "idle" }
        );
        let proc = m!(cls("NSProcessInfo"), "processInfo");
        let temp = m!(proc,"thermalState";isize);
        let low = m!(proc,"isLowPowerModeEnabled";bool);
        let first = s.probe.times.first().map_or(0., |x| (x - t) * 1000.);
        println!(
            r#"{{"mode":"{mode}","action":"{action}","cycle":{cycle},"cpu":{used},"elapsed":{elapsed},"footprint":{footprint},"rss":{rss},"submit":{submit},"hz":{hz},"thermal":{temp},"lowPower":{low},"firstTick":{first},"width":{},"height":{},"gaps":{:?},"targets":{:?},"work":{:?}}}"#,
            fr.size.w,
            fr.size.h,
            gaps(&s.probe.times),
            gaps(&s.probe.targets),
            s.probe.work
        );
    });
}
// Each observation is bounded by a one-shot timer in the normal AppKit
// application event loop. Never sleep inside the display callback.
fn schedule() {
    let step = PLAN.with(|cell| cell.borrow_mut().as_mut().unwrap().steps.pop_front());
    if let Some(next) = step {
        let measure = begin(next.action, next.cycle);
        PLAN.with(|cell| {
            cell.borrow_mut().as_mut().unwrap().current = Some((measure, next.capture))
        });
        let target = with(|s| s.target);
        let timer = m!(cls("NSTimer"),"timerWithTimeInterval:target:selector:userInfo:repeats:",
            next.duration=>f64,target=>Id,sel!("stage:")=>Id,NIL=>Id,false=>bool);
        v!(m!(cls("NSRunLoop"),"mainRunLoop"),"addTimer:forMode:",timer=>Id,unsafe{NSRunLoopCommonModes}=>Id);
    } else {
        let activity = PLAN.with(|cell| cell.borrow_mut().take().unwrap().activity);
        v!(m!(cls("NSProcessInfo"),"processInfo"),"endActivity:",activity=>Id);
        teardown();
        std::io::stdout().flush().unwrap();
        v!(m!(cls("NSApplication"),"sharedApplication"),"terminate:",NIL=>Id);
    }
}
pub extern "C" fn stage(_: Id, _: Id, _: Id) {
    let (m, cap) = PLAN.with(|cell| cell.borrow_mut().as_mut().unwrap().current.take().unwrap());
    finish(m);
    if let Some(file) = cap {
        with(|s| screenshot(s.panel.root, &file));
    }
    schedule();
}
pub fn run(args: &[String]) {
    let proc = m!(cls("NSProcessInfo"), "processInfo");
    let activity = m!(proc,"beginActivityWithOptions:reason:",0x00efffffusize=>usize,ns("Cove Rust offscreen benchmark")=>Id);
    let has = |k: &str| args.iter().any(|x| x == k);
    install(true, has("island"), has("playing"));
    for (i, tab) in crate::model::NAMES.iter().enumerate() {
        if has(&tab.to_lowercase()) {
            with(|s| crate::check::seed(s, i));
        }
    }
    let repeats: i32 = args.last().unwrap().parse().unwrap();
    let cap = |suffix: &str| {
        args.iter()
            .position(|s| s == "capture")
            .map(|i| format!("{}-{}.png", args[i + 1], suffix))
    };
    let mut steps = VecDeque::new();
    let mut push = |action, duration, cycle, capture| {
        steps.push_back(Phase {
            action,
            duration,
            cycle,
            capture,
        })
    };
    push("warm", 0.68, 0, cap("compact"));
    for i in 0..=repeats {
        push(
            "open",
            0.650,
            i,
            if i == 0 { cap("expanded") } else { None },
        );
        push("close", 0.370, i, None);
        if i == 0 {
            if has("steady") {
                push("warm", 0.7, 0, None);
                for k in 1..=3 {
                    push("rest", 1.6, k, None);
                }
            } else {
                push("rest", 0.4, -1, None);
            }
        }
    }
    PLAN.with(|cell| {
        *cell.borrow_mut() = Some(Plan {
            activity,
            steps,
            current: None,
        })
    });
    schedule();
    v!(m!(cls("NSApplication"), "sharedApplication"), "run");
}
