import Foundation

struct AgendaEvent: Identifiable, Sendable, Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let allDay: Bool
    let calendarName: String
    let location: String

    func live(at date: Date) -> Bool { !allDay && start <= date && end > date }

    func countdown(at now: Date) -> String {
        let seconds = max(0, Int(ceil(start.timeIntervalSince(now))))
        if seconds == 0 { return live(at: now) ? "Now" : "Ended" }
        if seconds < 60 { return "in \(seconds)s" }
        if seconds < 3600 { return String(format: "in %dm %02ds", seconds / 60, seconds % 60) }
        if seconds < 86400 { return "in \(seconds / 3600)h \(seconds / 60 % 60)m" }
        return "in \(seconds / 86400)d \(seconds / 3600 % 24)h"
    }
}

struct Agenda {
    let today: [AgendaEvent]
    let next: AgendaEvent?
    let day: DateInterval

    static func interval(at date: Date, calendar: Calendar = .autoupdatingCurrent) -> DateInterval {
        let start = calendar.startOfDay(for: date)
        return DateInterval(start: start, end: calendar.date(byAdding: .day, value: 1, to: start)!)
    }

    static func transitions(for events: [AgendaEvent], after now: Date,
                            calendar: Calendar = .autoupdatingCurrent) -> [Date] {
        let midnight = interval(at: now, calendar: calendar).end
        var dates = Set([now, midnight])
        for event in events {
            if event.start > now && event.start < midnight { dates.insert(event.start) }
            if event.end > now && event.end < midnight { dates.insert(event.end) }
        }
        return dates.sorted()
    }

    init(events: [AgendaEvent], now: Date, calendar: Calendar = .autoupdatingCurrent) {
        let interval = Self.interval(at: now, calendar: calendar)
        day = interval
        today = events.filter {
            $0.start < interval.end && ($0.end > interval.start || $0.start >= interval.start)
        }.sorted {
            if $0.allDay != $1.allDay { return $0.allDay }
            if $0.start != $1.start { return $0.start < $1.start }
            return $0.title < $1.title
        }
        next = events.filter { !$0.allDay && $0.start > now }.min { $0.start < $1.start }
    }
}

struct AppleTask: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let list: String
    let due: Date?
    let timed: Bool
    let writable: Bool
}

enum PlannerModule: String, CaseIterable, Sendable {
    case calendar, reminders

    var name: String { self == .calendar ? "Calendar" : "Reminders" }
    var symbol: String { self == .calendar ? "calendar" : "checklist" }
    var key: String { "planner.connected." + rawValue }
}

enum PlannerFailure: Error {
    case denied, missingList, unavailable
}

protocol PlannerSource: Sendable {
    func request(_ module: PlannerModule) async throws
    func events(from: Date, until: Date) async throws -> [AgendaEvent]
    func reminders() async throws -> [AppleTask]
    func create(title: String, due: Date?) async throws
    func complete(id: String) async throws
}
