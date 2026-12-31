use crate::{app::*, lab::*, motion::*, native::*, ui::*};
use block2::RcBlock;
#[link(name = "EventKit", kind = "framework")]
extern "C" {}
#[derive(Clone, Default)]
pub struct Item {
    pub title: String,
    pub subtitle: String,
    pub start: f64,
    pub end: f64,
    pub day: bool,
    pub id: String,
    pub locked: bool,
}
#[derive(Default)]
pub struct Planner {
    pub events: Vec<Item>,
    pub reminders: Vec<Item>,
    pub apple: bool,
    pub alarm: bool,
    pub last: f64,
    pub store: Id,
    pub rev: [usize; 2],
    pub message: [String; 2],
    pub entry: Id,
    editing_apple: bool,
    drafts: [String; 2],
    draft_due: Option<f64>,
    pub date: Id,
    pub rows: Id,
    pub heading: Id,
    pub next: Id,
    pub stamp: i64,
    pub status: Id,
}
impl Planner {
    // Remember which list owned the previous editor, even after a segment change.
    pub fn capture_draft(&mut self) {
        if self.entry.is_null() {
            return;
        }
        self.drafts[self.editing_apple as usize] = string(m!(self.entry, "stringValue"));
        if !self.date.is_null() {
            self.draft_due = Some(stamp(m!(self.date, "dateValue")))
        }
    }
    pub fn reset_views(&mut self) {
        self.entry = NIL;
        self.date = NIL;
        self.rows = NIL;
        self.heading = NIL;
        self.next = NIL;
        self.status = NIL;
        self.stamp = 0
    }
    fn db(&mut self) -> Id {
        if self.store.is_null() {
            self.store = m!(cls("EKEventStore"), "new")
        }
        self.store
    }
}
impl Drop for Planner {
    fn drop(&mut self) {
        release(self.store)
    }
}
fn full(i: usize) -> bool {
    m!(cls("EKEventStore"),"authorizationStatusForEntityType:",i=>usize;isize) == 3
}
fn day() -> Id {
    m!(cls("NSCalendar"), "currentCalendar")
}
fn date() -> Id {
    m!(cls("NSDate"), "date")
}
fn stamp(d: Id) -> f64 {
    m!(d,"timeIntervalSince1970";f64)
}
fn when(t: f64) -> Id {
    m!(cls("NSDate"),"dateWithTimeIntervalSince1970:",t=>f64)
}
fn fmt(d: Id, dates: usize, times: usize) -> String {
    string(
        m!(cls("NSDateFormatter"),"localizedStringFromDate:dateStyle:timeStyle:",d=>Id,dates=>usize,times=>usize),
    )
}
fn bounds() -> (Id, Id, Id) {
    let cal = day();
    let start = m!(cal,"startOfDayForDate:",date()=>Id);
    let add = |n: isize| m!(cal,"dateByAddingUnit:value:toDate:options:",16usize=>usize,n=>isize,start=>Id,0usize=>usize);
    (start, add(1), add(8))
}
fn title(v: Id) -> String {
    let s = string(m!(v, "title"));
    if s.is_empty() {
        "Untitled".into()
    } else {
        s
    }
}
fn agenda(db: Id) -> Vec<Item> {
    let (from, _, until) = bounds();
    let pred =
        m!(db,"predicateForEventsWithStartDate:endDate:calendars:",from=>Id,until=>Id,NIL=>Id);
    let mut items = vec![];
    for v in each(m!(db,"eventsMatchingPredicate:",pred=>Id)) {
        if m!(v,"status";isize) == 3
            || each(m!(v, "attendees"))
                .any(|p| m!(p,"isCurrentUser";bool) && m!(p,"participantStatus";isize) == 3)
        {
            continue;
        }
        let a = m!(v, "startDate");
        let b = m!(v, "endDate");
        let all = m!(v,"isAllDay";bool);
        let loc = string(m!(v, "location"));
        let info = if all {
            "All day".into()
        } else {
            format!("{} – {}", fmt(a, 0, 1), fmt(b, 0, 1))
        };
        let mut subtitle = format!("{info}  ·  {}", title(m!(v, "calendar")));
        if !loc.is_empty() {
            subtitle.push_str(&format!("  ·  {loc}"))
        }
        items.push(Item {
            title: title(v),
            start: stamp(a),
            end: stamp(b),
            day: all,
            subtitle,
            ..Default::default()
        })
    }
    items.sort_by(|a, b| a.start.total_cmp(&b.start));
    items
}
fn tasks(a: Id) -> Vec<Item> {
    let mut items: Vec<_> = each(a)
        .map(|v| {
            let c = m!(v, "calendar");
            let parts = m!(v, "dueDateComponents");
            let d = m!(parts, "date");
            let mut subtitle = title(c);
            if !d.is_null() {
                subtitle.push_str(&format!(
                    "  ·  {}",
                    fmt(d, 1, if m!(parts,"hour";isize) > 23 { 0 } else { 1 })
                ))
            }
            Item {
                title: title(v),
                subtitle,
                id: string(m!(v, "calendarItemIdentifier")),
                start: if d.is_null() { f64::INFINITY } else { stamp(d) },
                locked: !m!(c,"allowsContentModifications";bool),
                ..Default::default()
            }
        })
        .collect();
    items.sort_by(|a, b| a.start.total_cmp(&b.start).then(a.title.cmp(&b.title)));
    items
}
fn update_task(db: Id, name: &str, due: Id, id: Option<&str>) -> bool {
    if !full(1) {
        return false;
    }
    let item = if let Some(id) = id {
        let v = m!(db,"calendarItemWithIdentifier:",ns(id)=>Id);
        if !m!(v,"isKindOfClass:",cls("EKReminder")=>Id;bool)
            || !m!(m!(v,"calendar"),"allowsContentModifications";bool)
        {
            return false;
        }
        if m!(v,"isCompleted";bool) {
            return true;
        }
        v!(v,"setCompleted:",true=>bool);
        v
    } else {
        let list = m!(db, "defaultCalendarForNewReminders");
        if !m!(list,"allowsContentModifications";bool) {
            return false;
        }
        let v = m!(cls("EKReminder"),"reminderWithEventStore:",db=>Id);
        v!(v,"setCalendar:",list=>Id);
        v!(v,"setTitle:",ns(name)=>Id);
        if !due.is_null() {
            let cal = m!(cls("NSCalendar"),"calendarWithIdentifier:",ns("gregorian")=>Id);
            let parts = m!(cal,"components:fromDate:",(2|4|8|16|32|64|(1<<20)|(1<<21))as usize=>usize,due=>Id);
            if parts.is_null() || stamp(m!(parts, "date")) <= stamp(date()) {
                return false;
            }
            v!(v,"setDueDateComponents:",parts=>Id);
            v!(v,"addAlarm:",m!(cls("EKAlarm"),"alarmWithAbsoluteDate:",m!(parts,"date")=>Id)=>Id)
        }
        v
    };
    let ok = m!(db,"saveReminder:commit:error:",item=>Id,true=>bool,NIL=>Id;bool);
    if !ok {
        v!(item, "reset")
    }
    ok
}
fn next(items: &[Item], t: f64) -> String {
    if let Some(item) = items
        .iter()
        .filter(|v| !v.day && v.start > t)
        .min_by(|a, b| a.start.total_cmp(&b.start))
    {
        let seconds = (item.start - t).ceil() as usize;
        let minutes = seconds / 60;
        let d = if minutes > 1440 {
            format!("{}d {}h", minutes / 1440, minutes / 60 % 24)
        } else if minutes >= 60 {
            format!("{}h {}m", minutes / 60, minutes % 60)
        } else if minutes > 0 {
            format!("{minutes}m {:02}s", seconds % 60)
        } else {
            format!("{seconds}s")
        };
        format!("In {d}   ·   {}", item.title)
    } else {
        "No upcoming timed events in the next 7 days".into()
    }
}
impl Scene {
    pub fn consent(&mut self, i: usize) {
        if self.lab.fixture {
            return;
        }
        let p = &mut self.lab.planner;
        p.rev[i] += 1;
        let rev = p.rev[i];
        let db = p.db();
        let cb = RcBlock::new(move |yes: u8, _: Id| {
            post(move |s| {
                if s.lab.planner.rev[i] != rev {
                    return;
                }
                let yes = yes != 0;
                s.lab.cfg.linked[2 + i] = yes;
                s.lab.planner.message[i] = if yes {
                    String::new()
                } else {
                    "Access denied. Check Privacy & Security.".into()
                };
                s.persist();
                s.settings_refresh();
                if s.panel.tab == [2, 4][i] {
                    s.select(s.panel.tab)
                }
            })
        });
        if i == 0 {
            v!(db,"requestFullAccessToEventsWithCompletion:",RcBlock::as_ptr(&cb)as Id=>Id)
        } else {
            v!(db,"requestFullAccessToRemindersWithCompletion:",RcBlock::as_ptr(&cb)as Id=>Id)
        }
    }
    pub fn planner_refresh(&mut self) {
        let i = match self.panel.tab {
            2 => 0,
            4 if self.lab.planner.apple => 1,
            _ => return,
        };
        if self.lab.fixture || !self.lab.cfg.enabled[self.panel.tab] || !self.lab.cfg.linked[i + 2]
        {
            return;
        }
        if !full(i) {
            self.plan_disconnect(i);
            return;
        }
        let p = &mut self.lab.planner;
        p.last = now();
        p.rev[i] += 1;
        let rev = p.rev[i];
        if i == 0 {
            std::thread::spawn(move || {
                let _pool = Pool::new();
                let db = m!(cls("EKEventStore"), "new");
                let list = agenda(db);
                release(db);
                post(move |s| {
                    if s.lab.planner.rev[0] == rev && s.lab.cfg.linked[2] && s.lab.cfg.enabled[2] {
                        s.lab.planner.events = list;
                        s.calendar_rows()
                    }
                });
            });
        } else {
            let db = p.db();
            let pred = m!(db,"predicateForIncompleteRemindersWithDueDateStarting:ending:calendars:",NIL=>Id,NIL=>Id,NIL=>Id);
            let cb = RcBlock::new(move |a: Id| {
                let _pool = Pool::new();
                let list = tasks(a);
                let bad = a.is_null();
                post(move |s| {
                    if s.lab.planner.rev[1] == rev && s.lab.cfg.linked[3] && s.lab.cfg.enabled[4] {
                        s.lab.planner.reminders = list;
                        if bad {
                            text(s.lab.planner.status, "Couldn’t load reminders.")
                        }
                        s.task_rows()
                    }
                })
            });
            m!(db,"fetchRemindersMatchingPredicate:completion:",pred=>Id,RcBlock::as_ptr(&cb)as Id=>Id);
        }
    }
    pub fn plan_disconnect(&mut self, i: usize) {
        self.lab.cfg.linked[2 + i] = false;
        self.lab.planner.rev[i] += 1;
        if i == 0 {
            self.lab.planner.events.clear()
        } else {
            self.lab.planner.reminders.clear()
        }
        self.persist();
        if self.panel.tab == [2, 4][i] {
            self.select(self.panel.tab)
        }
        self.settings_refresh()
    }
    pub fn calendar_view(&mut self) {
        let base = self.panel.content;
        let p = &mut self.lab.planner;
        if !self.lab.cfg.linked[2] {
            intro(
                base,
                self.target,
                "calendar",
                "Today’s schedule",
                if p.message[0].is_empty() {
                    "See today’s events and count down to your next meeting."
                } else {
                    &p.message[0]
                },
                40,
                "Connect Calendar",
                self.lab.cfg.accent(),
            );
            return;
        }
        p.heading = label(
            base,
            rect(18., 227., 370., 25.),
            &fmt(date(), 3, 0),
            17.,
            0.3,
            WHITE,
            false,
        );
        button(base, rect(403., 226., 38., 28.), self.target, 41, "↻");
        p.next = label(
            base,
            rect(19., 196., 426., 24.),
            "",
            14.,
            0.25,
            self.lab.cfg.accent(),
            false,
        );
        p.rows = child(base, rect(18., 14., 424., 175.));
        self.calendar_rows();
        self.planner_refresh()
    }
    pub fn countdown(&mut self) {
        let p = &mut self.lab.planner;
        if p.next.is_null() {
            return;
        }
        let t = stamp(date());
        if p.stamp == t as i64 {
            return;
        }
        p.stamp = t as i64;
        text(p.next, &next(&p.events, t))
    }
    pub fn calendar_rows(&mut self) {
        if self.panel.tab != 2 || self.lab.planner.rows.is_null() {
            return;
        }
        text(self.lab.planner.heading, &fmt(date(), 3, 0));
        self.lab.planner.stamp = 0;
        self.countdown();
        let p = &self.lab.planner;
        clear(p.rows);
        let (start, end, _) = bounds();
        let t = stamp(date());
        let today: Vec<_> = p
            .events
            .iter()
            .filter(|x| x.end > stamp(start) && x.start < stamp(end))
            .collect();
        if today.is_empty() {
            label(
                p.rows,
                rect(0., 81., 424., 20.),
                "No events today",
                14.,
                0.1,
                MUTED,
                true,
            );
            return;
        }
        let h = (today.len() as f64 * 53.).max(175.);
        let doc = scroll(p.rows, rect(0., 0., 424., 175.), 424., h);
        for (i, x) in today.iter().enumerate() {
            let row = box_view(doc, rect(0., h - 49. - i as f64 * 53., 421., 48.), DIM, 10.);
            let live = !x.day && x.start <= t && x.end > t;
            box_view(
                row,
                rect(8., 8., 3., 32.),
                if live { self.lab.cfg.accent() } else { MUTED },
                1.5,
            );
            label(
                row,
                rect(18., 23., 396., 19.),
                &format!("{}{}", if live { "Now  ·  " } else { "" }, x.title),
                13.5,
                0.24,
                WHITE,
                false,
            );
            label(
                row,
                rect(18., 5., 396., 17.),
                &x.subtitle,
                11.5,
                0.,
                MUTED,
                false,
            );
        }
    }
    pub fn tasks_view(&mut self) {
        let base = self.panel.content;
        let p = &mut self.lab.planner;
        let t = self.target;
        segment(
            base,
            rect(18., 230., 348., 28.),
            t,
            42,
            &["On My Mac", "Apple Reminders"],
            p.apple as usize,
        );
        if p.apple && !self.lab.cfg.linked[3] {
            intro(
                base,
                t,
                "checklist",
                "Apple Reminders",
                if p.message[1].is_empty() {
                    "See open reminders and add items to your default list."
                } else {
                    &p.message[1]
                },
                43,
                "Connect Reminders",
                self.lab.cfg.accent(),
            );
            return;
        }
        if p.apple {
            button(base, rect(403., 229., 38., 28.), t, 41, "↻");
            button(
                base,
                rect(352., 192., 47., 29.),
                t,
                44,
                if p.alarm { "− ⏰" } else { "⏰" },
            );
        }
        p.entry = field(
            base,
            rect(18., 194., if p.apple { 330. } else { 379. }, 26.),
            t,
            45,
            "Add a reminder…",
        );
        p.editing_apple = p.apple;
        text(p.entry, &p.drafts[p.apple as usize]);
        let add = button(base, rect(403., 192., 38., 29.), t, 45, "+");
        if !p.apple && !self.lab.book_ok {
            v!(p.entry,"setEnabled:",false=>bool);
            v!(add,"setEnabled:",false=>bool);
        }
        let h = if p.apple && p.alarm {
            let d = alloc(cls("NSDatePicker"), rect(18., 157., 312., 29.));
            v!(d,"setDatePickerStyle:",0usize=>usize);
            v!(d,"setDatePickerElements:",0xe0usize|0x0cusize=>usize);
            v!(d,"setDateValue:",when(p.draft_due.unwrap_or_else(||stamp(date())+3600.))=>Id);
            v!(base,"addSubview:",d=>Id);
            p.date = d;
            122.
        } else {
            155.
        };
        p.status = label(
            base,
            rect(18., 6., 425., 19.),
            if !p.apple && !self.lab.book_ok {
                "Notebook unavailable. Original kept."
            } else if p.apple {
                "Apple Reminders"
            } else {
                "Saved on this Mac"
            },
            11.5,
            0.,
            MUTED,
            false,
        );
        if !p.apple {
            self.lab.save_label = p.status
        }
        p.rows = child(base, rect(18., 29., 424., h));
        self.task_rows();
        self.planner_refresh()
    }
    pub fn task_rows(&mut self) {
        if self.panel.tab != 4 {
            return;
        }
        let p = &self.lab.planner;
        if p.rows.is_null() {
            return;
        }
        clear(p.rows);
        let count = if p.apple {
            p.reminders.len()
        } else {
            self.lab.book.tasks.len()
        };
        let r = frame(p.rows);
        if count == 0 {
            label(
                p.rows,
                rect(0., r.size.h / 2. - 7., 424., 22.),
                "No open reminders",
                14.,
                0.,
                MUTED,
                true,
            );
            return;
        }
        let step = if p.apple { 45. } else { 36. };
        let h = (count as f64 * step).max(r.size.h);
        let doc = scroll(p.rows, rect(0., 0., 424., r.size.h), 424., h);
        for i in 0..count {
            let row = box_view(
                doc,
                rect(0., h - (i + 1) as f64 * step + 2., 421., step - 3.),
                DIM,
                8.,
            );
            let (name, done, lock) = if p.apple {
                let v = &p.reminders[i];
                label(
                    row,
                    rect(41., 2., 366., 16.),
                    &v.subtitle,
                    11.,
                    0.,
                    MUTED,
                    false,
                );
                (&v.title, false, v.locked)
            } else {
                let (title, done) = &self.lab.book.tasks[i];
                button(
                    row,
                    rect(385., 3., 31., 26.),
                    self.target,
                    4001 + 2 * i,
                    "×",
                );
                (title, *done, false)
            };
            let b = button(
                row,
                rect(4., (step - 30.) / 2., 32., 27.),
                self.target,
                4000 + 2 * i,
                if lock {
                    "🔒"
                } else if done {
                    "✓"
                } else {
                    "○"
                },
            );
            v!(b,"setEnabled:",!lock=>bool);
            label(
                row,
                rect(41., if p.apple { 18. } else { 7. }, 340., 20.),
                name,
                13.,
                0.14,
                if done { MUTED } else { WHITE },
                false,
            );
        }
    }
    pub fn task_action(&mut self, n: usize) {
        if self.panel.tab != 4 || n < 4000 {
            return;
        }
        let i = (n - 4000) / 2;
        if self.lab.planner.apple {
            if self.lab.fixture {
                return;
            }
            let p = &mut self.lab.planner;
            let db = p.db();
            if let Some(x) = p.reminders.get(i) {
                if !x.locked && update_task(db, "", NIL, Some(&x.id)) {
                    self.planner_refresh()
                } else {
                    text(p.status, "Couldn’t complete this reminder.")
                }
            }
        } else if self.lab.book_ok && i < self.lab.book.tasks.len() {
            if n % 2 == 0 {
                self.lab.book.tasks[i].1 ^= true
            } else {
                self.lab.book.tasks.remove(i);
            }
            self.dirty();
            self.task_rows()
        }
    }
    pub fn plan_action(&mut self, n: usize) {
        match n {
            40 => self.consent(0),
            41 => self.planner_refresh(),
            43 => self.consent(1),
            44 => {
                let title = string(m!(self.lab.planner.entry, "stringValue"));
                self.lab.planner.alarm ^= true;
                self.select(4);
                text(self.lab.planner.entry, &title)
            }
            45 => {
                let p = &mut self.lab.planner;
                let input = string(m!(p.entry, "stringValue"));
                let s = input.trim();
                if s.is_empty() {
                    return;
                }
                if p.apple {
                    if self.lab.fixture {
                        return;
                    }
                    let due = m!(p.date, "dateValue");
                    if !update_task(p.db(), s, due, None) {
                        text(p.status, "Check the future date and your default list.");
                        return;
                    }
                    text(p.entry, "");
                    p.drafts[1].clear();
                    p.draft_due = None;
                    if !p.date.is_null() {
                        v!(p.date,"setDateValue:",when(stamp(date())+3600.)=>Id);
                    }
                    self.planner_refresh()
                } else if self.lab.book_ok {
                    text(p.entry, "");
                    self.lab.book.tasks.insert(0, (s.into(), false));
                    self.dirty();
                    self.task_rows()
                }
            }
            _ => (),
        }
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn countdown() {
        let all = Item {
            day: true,
            start: 2.,
            ..Default::default()
        };
        let timed = Item {
            title: "Design".into(),
            start: 3610.,
            ..Default::default()
        };
        assert_eq!(next(&[all, timed], 0.), "In 1h 0m   ·   Design");
        assert_eq!(
            next(
                &[Item {
                    title: "Short".into(),
                    start: 61.,
                    ..Default::default()
                }],
                0.
            ),
            "In 1m 01s   ·   Short"
        );
    }
}
