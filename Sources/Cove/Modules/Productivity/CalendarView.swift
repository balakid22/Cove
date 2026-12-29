import SwiftUI
import EventKit
import Combine

struct PanelAction: View {
    let title: String
    let icon: String
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.black)
                .padding(.horizontal, 14)
                .frame(height: 30)
                .background(accent, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct ModuleIntro: View {
    let icon: String
    let title: String
    let message: String
    let button: String
    let accent: Color
    let action: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 22, weight: .medium))
                .foregroundStyle(accent).frame(width: 46, height: 46)
                .background(accent.opacity(0.14), in: Circle())
            Text(title).font(.system(size: 18, weight: .semibold))
            Text(message).font(.system(size: 12)).foregroundStyle(.white.opacity(0.69))
                .multilineTextAlignment(.center).lineSpacing(2).frame(maxWidth: 328)
                .fixedSize(horizontal: false, vertical: true)
            PanelAction(title: button, icon: "arrow.right", accent: accent, action: action)
                .padding(.top, 3)
        }
        .foregroundStyle(.white)
        .padding(.bottom, 8)
    }
}

struct ConnectPlanner: View {
    let planner: Planner
    let module: PlannerModule
    let accent: Color

    var body: some View {
        let access = planner.access[module]
        let denied = access == .denied
        let description = module == .calendar
            ? "See today’s schedule and a live countdown to your next event. Cove only reads your calendars."
            : "Show unfinished Apple reminders, check them off or add one to your default list. Your local checklist stays separate."
        ModuleIntro(icon: module.symbol, title: denied ? "Access is off" : module == .calendar
                    ? "Your day at a glance" : "Apple Reminders",
                    message: denied ? "Allow Cove in Privacy & Security → \(module.name), then reconnect here."
                    : planner.error[module] ?? description,
                    button: denied ? "Open System Settings" : access == .requesting
                    ? "Connecting…" : "Connect \(module.name)", accent: accent) {
            Task { await planner.connect(module) }
        }
        .disabled(access == .requesting)
    }
}

extension View {
    // Query only the visible module. External edits, time changes and wake refresh it.
    func watching(_ planner: Planner, _ module: PlannerModule, enabled: Bool = true) -> some View {
        let center = NotificationCenter.default
        let changes = Publishers.MergeMany([
            center.publisher(for: .EKEventStoreChanged),
            center.publisher(for: .NSCalendarDayChanged),
            center.publisher(for: .NSSystemTimeZoneDidChange),
            center.publisher(for: NSApplication.didBecomeActiveNotification),
            NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
        ])
        return task(id: enabled) { if enabled { await planner.refresh(module) } }
            .onReceive(changes.debounce(for: .milliseconds(300), scheduler: RunLoop.main)) { _ in
                if enabled { Task { await planner.refresh(module) } }
            }
    }
}

struct CalendarView: View {
    let planner: Planner
    let accent: Color

    var body: some View {
        Group {
            if planner.access[.calendar] == .connected {
                // Rebuild the schedule only at a boundary. The small countdown
                // label below is the only part that needs a one-second clock.
                TimelineView(.explicit(Agenda.transitions(for: planner.events, after: .now))) { tick in
                    dayView(at: tick.date)
                }
            } else {
                ConnectPlanner(planner: planner, module: .calendar, accent: accent)
            }
        }
        .watching(planner, .calendar)
    }

    private func dayView(at now: Date) -> some View {
        let agenda = Agenda(events: planner.events, now: now)
        return VStack(spacing: 9) {
            HStack {
                Text(now, format: .dateTime.weekday(.wide).month().day())
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Text("\(agenda.today.count) today").foregroundStyle(.white.opacity(0.7))
                Button { Task { await planner.refresh(.calendar) } } label: {
                    Image(systemName: "arrow.clockwise").frame(width: 23, height: 22)
                }
                .buttonStyle(.plain).help("Refresh calendar")
            }
            if let error = planner.error[.calendar] {
                Text(error).foregroundStyle(.orange)
            } else if let event = agenda.next {
                HStack(spacing: 10) {
                    Image(systemName: "clock").foregroundStyle(accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(agenda.day.contains(event.start) && event.start < agenda.day.end ? "Up next"
                             : "Next · \(event.start.formatted(.dateTime.weekday(.abbreviated).hour().minute()))")
                            .font(.caption).foregroundStyle(accent)
                        Text(event.title).lineLimit(1).font(.system(size: 14, weight: .semibold))
                    }
                    Spacer(minLength: 0)
                    TimelineView(.periodic(from: .now, by: 1)) { tick in
                        Text(event.countdown(at: tick.date))
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .monospacedDigit().foregroundStyle(accent)
                    }
                }
                .padding(.horizontal, 13).frame(height: 55)
                .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            }
            if agenda.today.isEmpty {
                Spacer()
                Text(planner.refreshing.contains(.calendar) ? "Loading…" : "No events today")
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(agenda.today) { event in
                            eventRow(event, day: agenda.day, now: now)
                        }
                    }
                }
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(.white)
        .padding(.horizontal, 19).padding(.top, 6).padding(.bottom, 14)
    }

    private func eventRow(_ event: AgendaEvent, day: DateInterval, now: Date) -> some View {
        let live = event.live(at: now)
        let start = event.start < day.start ? "Earlier" : event.start.formatted(date: .omitted, time: .shortened)
        let end = event.end >= day.end ? "Tomorrow" : event.end.formatted(date: .omitted, time: .shortened)
        return HStack(spacing: 10) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(event.allDay ? "All day" : start)
                if !event.allDay && event.end > event.start {
                    Text(end).font(.system(size: 10)).foregroundStyle(.white.opacity(0.64))
                }
            }
            .monospacedDigit().frame(width: 78, alignment: .trailing)
            Capsule().fill(live ? accent : .white.opacity(0.27)).frame(width: 3, height: 29)
            VStack(alignment: .leading, spacing: 3) {
                Text(event.title).font(.system(size: 13, weight: .medium))
                Text([event.calendarName, event.location].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.64))
            }
            Spacer(minLength: 0)
            if live { Text("Now").foregroundStyle(accent) }
        }
        .frame(height: 45).lineLimit(1)
        .opacity(event.end <= now ? 0.55 : 1)
        .help([event.title, event.location].filter { !$0.isEmpty }.joined(separator: " · "))
    }
}
