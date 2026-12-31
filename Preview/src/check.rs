use crate::{app::*, motion::*, native::*, planner::Item, ui::*};
pub fn seed(s: &mut Scene, idx: usize) {
    assert!(s.lab.fixture);
    match idx {
        1 => s.lab.shelf.add(
            ["README.md", "LICENSE", "Cargo.toml"]
                .map(|n| std::env::current_dir().unwrap().join(n))
                .to_vec(),
        ),
        2 => {
            s.lab.cfg.linked[2] = true;
            let t = m!(m!(cls("NSDate"),"date"),"timeIntervalSince1970";f64);
            s.lab.planner.events=["Team check-in","Design review","Focus time"].iter().enumerate().map(|(i,title)|{
 let start=t+i as f64*2400.-300.;let fmt=|v:f64|string(m!(cls("NSDateFormatter"),"localizedStringFromDate:dateStyle:timeStyle:",m!(cls("NSDate"),"dateWithTimeIntervalSince1970:",v=>f64)=>Id,0usize=>usize,1usize=>usize));
 Item{title:title.to_string(),start,end:start+1200.,subtitle:format!("{} – {}  ·  Studio",fmt(start),fmt(start+1200.)),..Default::default()}
 }).collect()
        }
        3 | 4 => {
            s.lab.book.notes="Ideas for the next release\n\n• Check the new motion settings\n• Prepare a short demo\n• Share the release notes".into();
            s.lab.book.tasks = ["Send the draft", "Test the player", "Design review"]
                .map(|s| (s.to_owned(), false))
                .to_vec()
        }
        5 => {
            let b = &mut s.lab.board;
            b.start();
            for line in [
                "Morning sketch",
                "Release checklist",
                "Review the animation",
            ] {
                b.copy_text(line);
                assert!(b.capture());
            }
        }
        _ => (),
    }
    s.select(idx)
}
pub fn run(args: &[String]) {
    let dir = args.get(2).cloned().unwrap_or_else(|| "Results".into());
    let snap = |v: Id, name: &str| screenshot(v, &format!("{dir}/{name}.png"));
    install(true, true, true);
    // Validate the real native service selectors without asking for permissions.
    for (name, method) in [
        (
            "EKEventStore",
            sel!("requestFullAccessToEventsWithCompletion:"),
        ),
        (
            "EKEventStore",
            sel!("requestFullAccessToRemindersWithCompletion:"),
        ),
        (
            "EKEventStore",
            sel!("fetchRemindersMatchingPredicate:completion:"),
        ),
        (
            "NSFilePromiseReceiver",
            sel!("receivePromisedFilesAtDestination:options:operationQueue:reader:"),
        ),
        ("NSSharingService", sel!("performWithItems:")),
        ("QLPreviewView", sel!("setPreviewItem:")),
        ("SMAppService", sel!("registerAndReturnError:")),
    ] {
        assert!(
            m!(cls(name),"instancesRespondToSelector:",method=>Id;bool),
            "{name} selector unavailable"
        )
    }
    run_for(0.35);
    with(|s| {
        assert!(!m!(s.panel.win,"isVisible";bool));
        assert!(s.panel.signal.iter().any(|&x| x > 0.));
        let r = frame(s.panel.win);
        assert_eq!(r.size.w, 322.);
        s.pointer(Point {
            x: r.origin.x + 290.,
            y: r.origin.y + 23.,
        });
        assert!(!s.open);
        let test = m!(s.panel.root,"hitTest:",Point{x:265.,y:23.}=>Point);
        assert_eq!(m!(test,"tag";isize), 21, "compact play button");
        snap(s.panel.root, "Playing");
        s.pointer(Point {
            x: r.origin.x + 27.,
            y: r.origin.y + 23.,
        });
        assert!(s.open);
    });
    run_for(0.08);
    with(|s| {
        s.hover(false);
        s.hover(true)
    });
    run_for(0.75);
    with(|s| {
        assert!(s.link.is_null());
        assert_eq!(frame(s.panel.win).size.w, 460.);
        assert_eq!(frame(s.panel.win).size.h, 218.);
        snap(s.panel.root, "Player");
        let test = m!(s.panel.root,"hitTest:",Point{x:230.,y:30.}=>Point);
        assert_eq!(m!(test,"tag";isize), 21, "expanded play button");
        let gear = m!(s.panel.root,"hitTest:",Point{x:437.,y:190.}=>Point);
        assert_eq!(m!(gear,"tag";isize), 2);
        assert!((s.panel.seek(Point { x: 230., y: 68. }, false).unwrap() - 0.5).abs() < 0.01);
        s.pin();
        assert!(s.pinned);
        s.pin();
        s.playing(false);
        s.refresh();
        assert_eq!(frame(s.panel.win).size.h, 186.);
        snap(s.panel.root, "Connect");
    });
    let tab = with(|s| m!(s.panel.root,"hitTest:",Point{x:132.,y:159.}=>Point));
    assert_eq!(m!(tab,"tag";isize), 11);
    v!(tab,"performClick:",NIL=>Id);
    with(|s| assert_eq!(s.panel.tab, 1));
    for i in 1..6 {
        with(|s| seed(s, i));
        run_for(0.26);
        with(|s| {
            assert_eq!(frame(s.panel.win).size.h, if i == 1 { 250. } else { 321. });
            snap(s.panel.root, crate::model::NAMES[i]);
            match i {
                1 => {
                    assert_eq!(s.lab.shelf.files.len(), 3);
                    s.shelf_action(1200);
                    assert_eq!(s.lab.shelf.files.len(), 2);
                    assert!(std::path::Path::new("README.md").exists());
                    s.lab.shelf.incoming = Some(1);
                    s.lab.shelf.direct = true;
                    s.select(1);
                    fn check_icons(parent: Id) -> usize {
                        let mut count = 0;
                        for v in each(m!(parent, "subviews")) {
                            if m!(v,"isKindOfClass:",cls("NSImageView")=>Id;bool) {
                                assert_eq!(m!(m!(v,"registeredDraggedTypes"),"count";usize), 0);
                                count += 1;
                            }
                            count += check_icons(v);
                        }
                        count
                    }
                    assert_eq!(check_icons(s.panel.content), 2);
                    snap(s.panel.root, "Drop");
                    s.lab.shelf.incoming = None
                }
                2 => assert_eq!(s.lab.planner.events.len(), 3),
                3 => {
                    let v = s.lab.note;
                    v!(v,"setString:",ns("Edited note")=>Id);
                    s.edited(v);
                    assert_eq!(s.lab.book.notes, "Edited note");
                    s.board_action(60, NIL);
                    assert_eq!(
                        string(
                            m!(s.lab.board.pb(),"stringForType:",ns("public.utf8-plain-text")=>Id)
                        ),
                        "Edited note"
                    )
                }
                4 => {
                    text(s.lab.planner.entry, "Local draft");
                    s.lab.planner.apple = true;
                    s.lab.cfg.linked[3] = true;
                    s.select(4);
                    assert_eq!(string(m!(s.lab.planner.entry, "stringValue")), "");
                    text(s.lab.planner.entry, "Apple draft");
                    s.plan_action(44);
                    let due = m!(m!(s.lab.planner.date,"dateValue"),"timeIntervalSince1970";f64);
                    s.lab.planner.apple = false;
                    s.select(4);
                    assert_eq!(
                        string(m!(s.lab.planner.entry, "stringValue")),
                        "Local draft"
                    );
                    s.select(1);
                    s.select(4);
                    assert_eq!(
                        string(m!(s.lab.planner.entry, "stringValue")),
                        "Local draft"
                    );
                    s.lab.planner.apple = true;
                    s.select(4);
                    assert_eq!(
                        string(m!(s.lab.planner.entry, "stringValue")),
                        "Apple draft"
                    );
                    assert!(
                        (m!(m!(s.lab.planner.date,"dateValue"),"timeIntervalSince1970";f64) - due)
                            .abs()
                            < 1.
                    );
                    text(s.lab.planner.entry, "");
                    s.lab.planner.apple = false;
                    s.lab.cfg.linked[3] = false;
                    s.select(4);
                    text(s.lab.planner.entry, "Sample");
                    s.plan_action(45);
                    assert_eq!(s.lab.book.tasks.len(), 4);
                    s.task_action(4000);
                    assert!(s.lab.book.tasks[0].1);
                    s.task_action(4001);
                    assert_eq!(s.lab.book.tasks.len(), 3);
                    s.lab.planner.apple = true;
                    s.select(4);
                    snap(s.panel.root, "AppleReminders");
                    s.lab.cfg.linked[3] = true;
                    s.lab.planner.alarm = true;
                    s.select(4);
                    assert!(!m!(s.lab.planner.date, "dateValue").is_null());
                    snap(s.panel.root, "AppleAlert");
                    s.lab.planner.apple = false
                }
                5 => {
                    assert_eq!(s.lab.board.items.len(), 3);
                    s.board_action(1001, NIL);
                    assert!(!s.lab.board.capture());
                    let pb = s.lab.board.pb();
                    s.lab.board.copy_text("Ignore me");
                    m!(pb,"setString:forType:",ns("1")=>Id,ns("org.nspasteboard.ConcealedType")=>Id;bool);
                    assert!(!s.lab.board.capture());
                    let png = std::fs::read(format!("{dir}/Player.png")).unwrap();
                    m!(pb,"clearContents";isize);
                    m!(pb,"setData:forType:",data(&png)=>Id,ns("public.png")=>Id;bool);
                    assert!(s.lab.board.capture());
                    s.clip_rows();
                    snap(s.panel.root, "Image");
                    text(s.lab.board.search, "Release");
                    s.clip_rows();
                    assert_eq!(s.lab.board.query, "Release");
                    s.board_action(63, NIL);
                    assert!(s.lab.board.items.is_empty());
                    assert!(s.lab.board.query.is_empty());
                    assert_eq!(s.lab.board.filter, 0);
                    s.lab.board.copy_text("private clipboard");
                    assert!(s.lab.board.capture());
                    s.lab.cfg.enabled[5] = false;
                    s.apply();
                    assert!(
                        !s.lab.board.on && !s.lab.board.started && s.lab.board.items.is_empty()
                    );
                    s.lab.cfg.enabled[5] = true;
                    s.apply();
                    s.select(5);
                }
                _ => (),
            }
        });
    }
    for i in 0..6 {
        with(|s| s.open_settings(i));
        run_for(0.05);
        with(|s| {
            let w = s.lab.settings.win;
            assert!(!m!(w,"isVisible";bool));
            snap(m!(w, "contentView"), &format!("Settings{i}"));
            if i == 0 {
                s.setting(117, NIL)
            } else if i == 1 {
                let well = m!(m!(w,"contentView"),"viewWithTag:",144isize=>isize);
                assert!(m!(well,"isKindOfClass:",cls("NSColorWell")=>Id;bool));
                let old = m!(well, "color");
                let saved = retain(old);
                v!(well,"setColor:",color([0.2,0.4,0.6,1.])=>Id);
                s.setting(144, well);
                assert_eq!(s.lab.cfg.rgb, 0x336699);
                v!(well,"setColor:",saved=>Id);
                s.setting(144, well);
                release(saved);
            }
        })
    }
    with(|s| {
        s.setting(161, NIL);
        assert_eq!(s.lab.cfg.order[0], 1);
        s.setting(172, NIL);
        assert_eq!(s.lab.cfg.order[0], 0);
        s.lab.cfg.enabled[5] = false;
        s.apply();
        assert_eq!(s.panel.tab, 0);
        s.lab.cfg.island = false;
        s.lab.cfg.glass = false;
        s.apply();
        s.hover(false)
    });
    run_for(0.69);
    with(|s| {
        assert_eq!(frame(s.panel.win).size, Size { w: 156., h: 31. });
        snap(s.panel.root, "Idle");
        assert!(!m!(s.panel.win,"isVisible";bool));
        s.updates_fixture();
        snap(s.panel.root, "Notice");
        s.dismiss();
        assert!(!s.panel.notice)
    });
    // Exercise a real native delay and leave during the opening animation.
    with(|s| {
        s.lab.cfg.delay = 30.;
        s.lab.cfg.close = 50.;
        let r = frame(s.panel.win);
        s.pointer(Point {
            x: r.center(),
            y: r.top() - 10.,
        });
        assert!(!s.open)
    });
    run_for(0.08);
    with(|s| {
        assert!(s.open);
        s.pointer(Point::default())
    });
    run_for(0.62);
    with(|s| assert!(!s.open && s.link.is_null()));
    // Exercise scheduler transitions through the actual event path.
    event(|s| {
        s.lab.board.on = false;
        s.flush();
    });
    with(|s| assert!(s.lab.pulse.is_null() && s.lab.media.fallback.is_null()));
    event(|s| s.dirty());
    with(|s| assert!(!s.lab.pulse.is_null()));
    run_for(0.86);
    with(|s| assert!(!s.lab.dirty && s.lab.pulse.is_null()));
    event(|s| s.lab.board.on = true);
    with(|s| assert!(!s.lab.pulse.is_null()));
    event(|s| s.lab.board.on = false);
    with(|s| assert!(s.lab.pulse.is_null()));
    event(|s| {
        s.select(2);
        s.hover(true)
    });
    run_for(0.095);
    with(|s| assert!(!s.link.is_null() && !s.lab.pulse.is_null()));
    event(|s| s.hover(false));
    run_for(0.72);
    with(|s| assert!(s.link.is_null() && s.lab.pulse.is_null()));
    // Repeated transitions and settings rebuilds under drained autorelease pools.
    for round in 0..40 {
        let _pool = Pool::new();
        with(|s| {
            s.lab.cfg.island = round % 2 == 0;
            s.lab.cfg.glass = round % 3 != 0;
            s.lab.cfg.trigger = round % 3;
            s.lab.cfg.enabled = [true; 6];
            s.lab.cfg.order.rotate_left(1);
            s.apply();
            for i in 0..6 {
                s.select(i);
                assert_eq!(s.panel.tab, i);
            }
            s.open_settings(round % 6);
            s.hover(true);
            s.hover(false);
        });
    }
    run_for(0.9);
    with(|s| assert!(s.link.is_null() && !s.open && !s.lab.board.on));
    println!("Passed draft isolation, date preservation, clipboard purge, 240 tab selections, 40 settings rebuilds and interrupted animations.");
    teardown();
    println!(
        "Passed timer start and stop for autosave, clipboard, calendar and interrupted hover."
    );
    println!("Passed native panel, spring reversals, seek target, pinning, 6 populated tabs, private pasteboard, redaction, local editing, file references, settings, update notice and idle checks.");
}
