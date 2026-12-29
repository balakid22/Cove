import EventKit

// EventKit objects stay on the worker. Views receive only value snapshots.
actor EventKitSource: PlannerSource {
    private lazy var store = EKEventStore()

    func request(_ module: PlannerModule) async throws {
        let type: EKEntityType = module == .calendar ? .event : .reminder
        switch EKEventStore.authorizationStatus(for: type) {
        case .fullAccess: return
        case .denied, .restricted: throw PlannerFailure.denied
        default: break
        }
        let granted = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Bool, Error>) in
            let finish: @Sendable (Bool, Error?) -> Void = { allowed, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: allowed) }
            }
            if module == .calendar { store.requestFullAccessToEvents(completion: finish) }
            else { store.requestFullAccessToReminders(completion: finish) }
        }
        guard granted else { throw PlannerFailure.denied }
    }

    private func requireAccess(_ type: EKEntityType) throws {
        guard EKEventStore.authorizationStatus(for: type) == .fullAccess else {
            throw PlannerFailure.denied
        }
    }

    func events(from: Date, until: Date) throws -> [AgendaEvent] {
        try requireAccess(.event)
        let query = store.predicateForEvents(withStart: from, end: until, calendars: nil)
        return store.events(matching: query).compactMap { event in
            guard event.status != .canceled, let start = event.startDate, let end = event.endDate,
                  event.attendees?.contains(where: { $0.isCurrentUser && $0.participantStatus == .declined }) != true
            else { return nil }
            return AgendaEvent(id: "\(event.calendarItemIdentifier)-\(start.timeIntervalSinceReferenceDate)",
                title: event.title ?? "Untitled event", start: start, end: end, allDay: event.isAllDay,
                calendarName: event.calendar?.title ?? "", location: event.location ?? "")
        }
    }

    func reminders() async throws -> [AppleTask] {
        try requireAccess(.reminder)
        let query = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        return try await withCheckedThrowingContinuation { continuation in
            store.fetchReminders(matching: query) { @Sendable reminders in
                guard let reminders else { continuation.resume(throwing: PlannerFailure.unavailable); return }
                let tasks = reminders.map { reminder in
                    let parts = reminder.dueDateComponents
                    let due = parts.flatMap { ($0.calendar ?? Calendar.current).date(from: $0) }
                    return AppleTask(id: reminder.calendarItemIdentifier, title: reminder.title ?? "Untitled",
                        list: reminder.calendar?.title ?? "", due: due, timed: parts?.hour != nil,
                        writable: reminder.calendar?.allowsContentModifications == true)
                }
                continuation.resume(returning: tasks.sorted {
                    if $0.due == $1.due { return $0.title.localizedStandardCompare($1.title) == .orderedAscending }
                    return ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture)
                })
            }
        }
    }

    func create(title: String, due: Date?) throws {
        try requireAccess(.reminder)
        guard let list = store.defaultCalendarForNewReminders(), list.allowsContentModifications else {
            throw PlannerFailure.missingList
        }
        let item = EKReminder(eventStore: store)
        item.calendar = list
        item.title = title
        if let due {
            let components = Self.dueComponents(for: due)
            item.dueDateComponents = components
            item.addAlarm(EKAlarm(absoluteDate: components.date ?? due))
        }
        try store.save(item, commit: true)
    }

    // EventKit requires Gregorian components even when the user's display calendar differs.
    static func dueComponents(for date: Date) -> DateComponents {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return calendar.dateComponents([.calendar, .timeZone, .year, .month, .day, .hour, .minute], from: date)
    }

    func complete(id: String) throws {
        try requireAccess(.reminder)
        guard let item = store.calendarItem(withIdentifier: id) as? EKReminder,
              item.calendar?.allowsContentModifications == true else { throw PlannerFailure.unavailable }
        guard !item.isCompleted else { return }
        item.isCompleted = true
        do { try store.save(item, commit: true) }
        catch { item.reset(); throw error }
    }
}
