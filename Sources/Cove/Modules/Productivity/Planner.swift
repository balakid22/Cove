import AppKit
import Observation

enum PlannerAccess { case off, requesting, connected, denied }

@MainActor @Observable final class Planner {
    private let source: any PlannerSource
    private let defaults: UserDefaults
    private(set) var access: [PlannerModule: PlannerAccess] = [:]
    private(set) var events: [AgendaEvent] = []
    private(set) var tasks: [AppleTask] = []
    private(set) var error: [PlannerModule: String] = [:]
    private(set) var saving = false
    var useApple = false
    var localDraft = ""
    var appleDraft = ""
    var includeTime = false
    var due = Date.now.addingTimeInterval(3600)
    private(set) var refreshing: Set<PlannerModule> = []
    @ObservationIgnored private var revision: [PlannerModule: Int] = [:]
    @ObservationIgnored private var suspended = Set<PlannerModule>()

    init(source: any PlannerSource = EventKitSource(), defaults: UserDefaults = .standard) {
        self.source = source
        self.defaults = defaults
        for module in PlannerModule.allCases {
            access[module] = defaults.bool(forKey: module.key) ? .connected : .off
        }
    }

    func connect(_ module: PlannerModule) async {
        guard !suspended.contains(module), access[module] != .requesting else { return }
        if access[module] == .denied {
            let pane = module == .calendar ? "Privacy_Calendars" : "Privacy_Reminders"
            if let link = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
                NSWorkspace.shared.open(link)
            }
            access[module] = .off
            return
        }
        access[module] = .requesting
        error[module] = nil
        let request = revision[module, default: 0]
        do {
            try await source.request(module)
            guard revision[module, default: 0] == request, access[module] == .requesting else { return }
            defaults.set(true, forKey: module.key)
            access[module] = .connected
            await refresh(module)
        } catch {
            if revision[module, default: 0] == request, access[module] == .requesting {
                access[module] = .off
                report(error, module)
            }
        }
    }

    func setEnabled(_ enabled: Bool, for module: PlannerModule) {
        if enabled {
            suspended.remove(module)
        } else {
            guard suspended.insert(module).inserted else { return }
            if access[module] == .requesting { access[module] = .off }
            discardResults(module)
        }
    }

    private func discardResults(_ module: PlannerModule) {
        revision[module, default: 0] += 1
        refreshing.remove(module)
        error[module] = nil
        if module == .calendar { events = [] } else { tasks = [] }
    }

    func disconnect(_ module: PlannerModule) {
        discardResults(module)
        defaults.removeObject(forKey: module.key)
        access[module] = .off
    }

    func refresh(_ module: PlannerModule, now: Date = Date()) async {
        guard !suspended.contains(module), access[module] == .connected else { return }
        revision[module, default: 0] += 1
        let request = revision[module]
        refreshing.insert(module)
        defer { if revision[module] == request { refreshing.remove(module) } }
        do {
            switch module {
            case .calendar:
                let calendar = Calendar.autoupdatingCurrent
                let start = calendar.startOfDay(for: now)
                let end = calendar.date(byAdding: .day, value: 8, to: start)!
                let values = try await source.events(from: start, until: end)
                guard revision[module] == request else { return }
                events = values
            case .reminders:
                let values = try await source.reminders()
                guard revision[module] == request else { return }
                tasks = values
            }
            error[module] = nil
        } catch {
            if revision[module] == request { report(error, module) }
        }
    }

    func create(title: String, due: Date?) async -> Bool {
        let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !suspended.contains(.reminders), !text.isEmpty, access[.reminders] == .connected, !saving else { return false }
        saving = true
        defer { saving = false }
        do {
            try await source.create(title: text, due: due)
            await refresh(.reminders)
            return true
        } catch {
            report(error, .reminders)
            return false
        }
    }

    func complete(_ item: AppleTask) async {
        guard !suspended.contains(.reminders), item.writable, access[.reminders] == .connected, !saving else { return }
        saving = true
        defer { saving = false }
        do {
            try await source.complete(id: item.id)
            await refresh(.reminders)
        } catch { report(error, .reminders) }
    }

    private func report(_ reason: Error, _ module: PlannerModule) {
        switch reason as? PlannerFailure {
        case .denied:
            disconnect(module)
            access[module] = .denied
        case .missingList: error[module] = "Set a writable default list in Reminders."
        default: error[module] = "Couldn’t update \(module.name). Please try again."
        }
    }
}
