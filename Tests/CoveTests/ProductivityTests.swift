import AppKit
import Testing
@testable import Cove

private func entry(_ title: String, _ start: Date, _ end: Date, allDay: Bool = false,
                   list: String = "Work", location: String = "") -> AgendaEvent {
    AgendaEvent(id: title, title: title, start: start, end: end, allDay: allDay,
                calendarName: list, location: location)
}

@Test func agendaDayBoundariesAndCountdown() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
    let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12)))
    let day = Agenda.interval(at: now, calendar: calendar)
    #expect(day.duration == 23 * 3600)
    let earlier = day.start.addingTimeInterval(-3600)
    let active = entry("Live", now.addingTimeInterval(-60), now.addingTimeInterval(120))
    let next = entry("Up next", now.addingTimeInterval(80), now.addingTimeInterval(300))
    let tomorrow = entry("Tomorrow", day.end, day.end.addingTimeInterval(120))
    let events = [
        tomorrow, next, active, entry("Holiday", day.start, day.end, allDay: true),
        entry("Previous", earlier, day.start), entry("Overnight", earlier, day.start.addingTimeInterval(60))
    ]
    let agenda = Agenda(events: events, now: now, calendar: calendar)
    #expect(agenda.today.map(\.title) == ["Holiday", "Overnight", "Live", "Up next"])
    #expect(agenda.next == next)
    #expect(next.countdown(at: now) == "in 1m 20s")
    #expect(next.countdown(at: now.addingTimeInterval(30)) == "in 50s")
    #expect(active.countdown(at: now) == "Now")
    #expect(Agenda(events: events, now: next.start, calendar: calendar).next == tomorrow)
}

private actor FixturePlanner: PlannerSource {
    var allow = true
    var permissionGate: AsyncStream<Void>?
    var created: [(String, Date?)] = []
    var finished: [String] = []
    var queried = Set<PlannerModule>()
    var items: [AppleTask] = [
        AppleTask(id: "1", title: "Pick up prints", list: "Personal", due: Date().addingTimeInterval(3600),
                  timed: true, writable: true),
        AppleTask(id: "2", title: "Review draft", list: "Studio", due: nil, timed: false, writable: false)
    ]

    func deny() { allow = false }
    func delayPermission(until gate: AsyncStream<Void>) { permissionGate = gate }
    func request(_ module: PlannerModule) async throws {
        if let gate = permissionGate { for await _ in gate { break } }
        if !allow { throw PlannerFailure.denied }
    }
    func events(from: Date, until: Date) throws -> [AgendaEvent] {
        guard allow else { throw PlannerFailure.denied }
        queried.insert(.calendar)
        let now = Date()
        return [
            entry("Studio day", from, Agenda.interval(at: now).end, allDay: true, list: "Personal"),
            entry("Project planning", now.addingTimeInterval(-900), now.addingTimeInterval(300),
                  location: "Meeting room 2"),
            entry("Design review", now.addingTimeInterval(812), now.addingTimeInterval(2600),
                  location: "Video call")
        ]
    }
    func reminders() -> [AppleTask] { queried.insert(.reminders); return items }
    func create(title: String, due: Date?) {
        created.append((title, due))
        items.append(AppleTask(id: "3", title: title, list: "Tasks", due: due, timed: due != nil, writable: true))
    }
    func complete(id: String) {
        finished.append(id)
        items.removeAll { $0.id == id }
    }
}

@Test @MainActor func disabledPlannerIgnoresLateAuthorization() async throws {
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let source = FixturePlanner()
    let gate = AsyncStream<Void>.makeStream()
    defer { gate.continuation.finish() }
    await source.delayPermission(until: gate.stream)
    let planner = Planner(source: source, defaults: defaults)
    let pending = Task { await planner.connect(.calendar) }
    let deadline = ContinuousClock.now + .seconds(2)
    while planner.access[.calendar] != .requesting && ContinuousClock.now < deadline {
        await Task.yield()
    }
    try #require(planner.access[.calendar] == .requesting)
    planner.setEnabled(false, for: .calendar)
    planner.setEnabled(true, for: .calendar)
    gate.continuation.finish()
    await pending.value
    #expect(planner.access[.calendar] == .off)
    #expect(await source.queried.isEmpty)
    #expect(!defaults.bool(forKey: PlannerModule.calendar.key))
}

@Test @MainActor func separatePlannerPermissionsAndWrites() async throws {
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let source = FixturePlanner()
    let planner = Planner(source: source, defaults: defaults)
    await planner.refresh(.calendar)
    await planner.refresh(.reminders)
    #expect(await source.queried.isEmpty)
    await planner.connect(.calendar)
    #expect(await source.queried == [.calendar])
    #expect(planner.events.count == 3)
    planner.setEnabled(false, for: .calendar)
    await planner.refresh(.calendar)
    #expect(planner.events.isEmpty && planner.access[.calendar] == .connected)
    planner.setEnabled(true, for: .calendar)
    await planner.refresh(.calendar)
    #expect(planner.events.count == 3)
    #expect(await !planner.create(title: "No consent", due: nil))
    await planner.connect(.reminders)
    #expect(planner.tasks.count == 2)
    let writable = planner.tasks.first(where: \.writable)
    let editable = try #require(writable)
    planner.setEnabled(false, for: .reminders)
    #expect(await !planner.create(title: "Disabled", due: nil))
    await planner.complete(editable)
    #expect(await source.finished.isEmpty)
    planner.setEnabled(true, for: .reminders)
    await planner.refresh(.reminders)
    let locked = try #require(planner.tasks.last)
    await planner.complete(locked)
    #expect(await source.finished.isEmpty)
    let due = Date().addingTimeInterval(1000)
    let components = EventKitSource.dueComponents(for: due)
    #expect(components.calendar?.identifier == .gregorian)
    #expect(components.second == nil)
    #expect(Calendar.current.isDate(try #require(components.date), equalTo: due, toGranularity: .minute))
    #expect(await planner.create(title: "  Take a break ", due: due))
    let newTask = try #require(planner.tasks.last)
    #expect(newTask.due == due)
    #expect(newTask.title == "Take a break")
    await planner.complete(newTask)
    #expect(await source.finished == ["3"])
    planner.disconnect(.reminders)
    #expect(planner.tasks.isEmpty)
    #expect(planner.access[.calendar] == .connected)
    await source.deny()
    await planner.connect(.reminders)
    await planner.refresh(.calendar)
    #expect(planner.access[.reminders] == .denied)
    #expect(planner.access[.calendar] == .denied)
    #expect(planner.events.isEmpty)
    #expect(!defaults.bool(forKey: PlannerModule.calendar.key))
}

@Test @MainActor func notebookRoundTripAndFailure() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "CoveTest-\(UUID())")
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appending(path: "Notes.json")
    let book = Notebook(file: url)
    book.load()
    book.text = "To remember\nBook a room"
    #expect(!book.add("  "))
    #expect(book.add("Coffee"))
    let first = try #require(book.items.first)
    book.toggle(first)
    book.save()
    let read = Notebook(file: url)
    read.load()
    #expect(read.text == book.text)
    #expect(read.items.first?.completed == true)
    read.remove(first)
    read.save()
    #expect(read.items.isEmpty)
    try Data("invalid".utf8).write(to: url)
    let broken = Notebook(file: url)
    broken.load()
    #expect(!broken.editable)
    #expect(broken.problem != nil)
    broken.save()
    #expect(try Data(contentsOf: url) == Data("invalid".utf8))
}

@Test @MainActor func clipboardOptInLimitsAndPause() throws {
    _ = NSApplication.shared
    let board = NSPasteboard.withUniqueName()
    let history = ClipboardHistory(pasteboard: board)
    defer { history.stop(); board.releaseGlobally() }
    func copy(_ value: String) {
        board.clearContents()
        board.setString(value, forType: .string)
        history.checkForChange()
    }
    copy("before")
    history.start()
    history.checkForChange()
    #expect(history.clips.isEmpty)
    copy("Café reservation")
    copy("Café reservation")
    #expect(history.clips.count == 1)
    let clip = try #require(history.clips.first)
    #expect(clip.matches("cafe", filter: .text))
    #expect(!clip.matches("cafe", filter: .images))
    for marker in ClipboardHistory.ignoredTypes {
        board.clearContents()
        let item = NSPasteboardItem()
        item.setString("hidden", forType: .string)
        item.setData(Data(), forType: marker)
        board.writeObjects([item])
        history.checkForChange()
    }
    #expect(history.clips.count == 1)
    history.pause()
    copy("while paused")
    history.start()
    history.checkForChange()
    #expect(history.clips.count == 1)
    history.copy(clip)
    #expect(board.string(forType: .string) == "Café reservation")
    history.checkForChange()
    #expect(history.clips.first?.id == clip.id)
    for value in 0..<43 { copy("entry \(value)") }
    #expect(history.clips.count == 40)
    #expect(history.storedBytes == history.clips.reduce(0) { $0 + $1.bytes })
    #expect(!history.clips.contains { $0.id == clip.id })
    copy(String(repeating: "a", count: ClipboardHistory.maximumText + 1))
    #expect(history.feedback != nil)
    history.clear()
    #expect(history.clips.isEmpty)
    #expect(history.storedBytes == 0)
    history.stop()
    #expect(!history.started && !history.recording)
}

@MainActor private func exampleImage() throws -> Data {
    let image = NSImage(size: NSSize(width: 500, height: 115))
    image.lockFocus()
    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: 500, height: 115).fill()
    ("Studio Notes" as NSString).draw(at: NSPoint(x: 30, y: 29), withAttributes: [
        .font: NSFont.systemFont(ofSize: 48, weight: .semibold), .foregroundColor: NSColor.black
    ])
    image.unlockFocus()
    let bytes = try #require(image.tiffRepresentation)
    return try #require(NSBitmapImageRep(data: bytes)?.representation(using: .png, properties: [:]))
}

@Test @MainActor func imageCaptureAndSearch() async throws {
    _ = NSApplication.shared
    let board = NSPasteboard.withUniqueName()
    let history = ClipboardHistory(pasteboard: board)
    defer { history.stop(); board.releaseGlobally() }
    history.start()
    let png = try exampleImage()
    board.clearContents()
    board.setData(png, forType: .png)
    history.checkForChange()
    for _ in 0..<120 {
        if history.clips.first?.recognizedText.isEmpty == false { break }
        try await Task.sleep(for: .milliseconds(50))
    }
    let clip = try #require(history.clips.first)
    #expect(clip.preview != nil)
    #expect(clip.matches("Studio", filter: .images))
    #expect(!clip.matches("Studio", filter: .text))
    board.clearContents()
    board.setData(png, forType: .png)
    history.checkForChange()
    #expect(history.clips.first?.id == clip.id)
    #expect(history.clips.first?.recognizedText == clip.recognizedText)
    #expect(history.storedBytes == png.count)
    history.copy(clip)
    #expect(board.data(forType: .png) == png)
    history.remove(clip)
    history.remove(clip)
    #expect(history.storedBytes == 0 && history.copiedID == nil)
    #expect(history.clips.isEmpty)
}

@Test func scheduleOnlyRebuildsAtEventBoundaries() {
    let now = Date(timeIntervalSince1970: 1_730_592_000)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let day = Agenda.interval(at: now, calendar: calendar)
    let start = now.addingTimeInterval(120)
    let end = now.addingTimeInterval(360)
    let events = [entry("Active", now.addingTimeInterval(-60), start),
                  entry("Next", start, end), entry("Later", day.end, day.end.addingTimeInterval(100))]
    #expect(Agenda.transitions(for: events, after: now, calendar: calendar) == [now, start, end, day.end])
}

@Test @MainActor func productivityWindows() async throws {
    _ = NSApplication.shared
    let board = NSPasteboard.withUniqueName()
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    let folder = FileManager.default.temporaryDirectory.appending(path: "CoveTest-\(name)")
    let book = Notebook(file: folder.appending(path: "Notes.json"))
    let planner = Planner(source: FixturePlanner(), defaults: defaults)
    let history = ClipboardHistory(pasteboard: board)
    let tools = Productivity(planner: planner, notebook: book, clipboard: history)
    defer {
        tools.shutdown()
        defaults.removePersistentDomain(forName: name)
        board.releaseGlobally()
        try? FileManager.default.removeItem(at: folder)
    }
    let store = SettingsStore(defaults: defaults)
    let island = IslandController(settings: store, productivity: tools, openSettings: {})
    island.position(on: try #require(NSScreen.screens.first))
    let view = try #require(island.panel.contentView)
    island.togglePin()
    island.showSection(.calendar)
    try await Task.sleep(for: .milliseconds(800))
    try recordIfRequested(view, as: "ConnectCalendar")
    await planner.connect(.calendar)
    try await Task.sleep(for: .milliseconds(80))
    try recordIfRequested(view, as: "Calendar")
    #expect(!island.panel.canBecomeKey)
    island.showSection(.notes)
    #expect(island.panel.canBecomeKey)
    #expect(!island.panel.isKeyWindow)
    book.text = "Design review\n\nCheck the new cover artwork and gather feedback.\nBring the printed samples to the studio."
    book.save()
    try await Task.sleep(for: .milliseconds(120))
    try recordIfRequested(view, as: "QuickNotes")
    func textEditor(in parent: NSView) -> NSTextView? {
        if let text = parent as? NSTextView { return text }
        for child in parent.subviews {
            if let text = textEditor(in: child) { return text }
        }
        return nil
    }
    let editor = try #require(textEditor(in: view))
    let responderAccepted = island.panel.makeFirstResponder(editor)
    #expect(responderAccepted)
    editor.insertText("Test edit", replacementRange: NSRange(location: 0, length: 0))
    // TextKit delivers binding changes asynchronously, then the debounce starts.
    for _ in 0..<100 {
        if book.text.hasPrefix("Test edit"), !book.unsaved { break }
        try await Task.sleep(for: .milliseconds(25))
    }
    #expect(book.text.hasPrefix("Test edit"))
    #expect(!book.unsaved)
    let savedCopy = Notebook(file: folder.appending(path: "Notes.json"))
    savedCopy.load()
    #expect(savedCopy.text.hasPrefix("Test edit"))
    island.showSection(.reminders)
    book.add("Send meeting notes")
    book.add("Pick up print samples")
    book.add("Confirm the design review")
    book.toggle(try #require(book.items.first))
    try await Task.sleep(for: .milliseconds(100))
    try recordIfRequested(view, as: "LocalChecklist")
    planner.useApple = true
    await planner.connect(.reminders)
    planner.includeTime = true
    planner.appleDraft = "Call the studio"
    try await Task.sleep(for: .milliseconds(100))
    try recordIfRequested(view, as: "Reminders")
    island.showSection(.clipboard)
    try await Task.sleep(for: .milliseconds(90))
    try recordIfRequested(view, as: "ClipboardIntro")
    history.start()
    board.clearContents()
    board.setString("Pick up prints before the design review", forType: .string)
    history.checkForChange()
    board.clearContents()
    board.setData(try exampleImage(), forType: .png)
    history.checkForChange()
    board.clearContents()
    board.setString("Bring the samples to meeting room 2.", forType: .string)
    history.checkForChange()
    try await Task.sleep(for: .milliseconds(500))
    try recordIfRequested(view, as: "Clipboard")
    let settings = SettingsView(store: store, state: island.state, media: MediaCenter(defaults: defaults),
                                togglePin: {}, page: .productivity).makeWindow()
    try recordIfRequested(try #require(settings.contentView), as: "ProductivitySettings")
    island.showSection(.shelf)
    #expect(!island.panel.canBecomeKey)
    #expect(island.panel.frame.height == island.state.headerHeight + IslandLayout.shelfHeight)
}
