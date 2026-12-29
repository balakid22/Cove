import SwiftUI
import Testing
@testable import Cove

@Test func previousSettingsAndDamagedTabOrders() throws {
    let data = Data(#"{"hoverDelay":500,"width":206,"height":34,"radius":10,"bounce":0.3,"accent":"lilac"}"#.utf8)
    let old = try JSONDecoder().decode(Preferences.self, from: data)
    #expect(old.width == 206 && old.height == 34 && old.radius == 10)
    #expect(old.accent == .lilac && old.hoverDelay == 500 && old.bounce == 0.3)
    #expect(old.trigger == .hover && old.surface == .black && !old.hideInFullscreen)
    #expect(old.form == .notch && old.topGap == 6)
    #expect(old.visibleSections == IslandSection.allCases)

    let damaged = Data("""
        {"order":["Notes","Retired","Notes","Shelf"],"trigger":"unknown","width":-30,"duration":10,
         "form":"Future Shape","topGap":-3,
         "hidden":["Notes","Player","Shelf","Calendar","Clipboard","Reminders"],"customRGB":20000000}
        """.utf8)
    var restored = try JSONDecoder().decode(Preferences.self, from: damaged)
    #expect(restored.order == [.notes, .shelf, .player, .calendar, .reminders, .clipboard])
    #expect(restored.visibleSections == [.notes])
    #expect(restored.width == 100 && restored.duration == 0.85 && restored.customRGB == nil)
    #expect(restored.form == .notch && restored.topGap == 3)
    restored.setEnabled(false, for: .notes)
    #expect(restored.visibleSections == [.notes])
}

@Test @MainActor func customizationRoundTripAndIndependentReset() throws {
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = SettingsStore(defaults: defaults)
    store.values.order.move(fromOffsets: [4], toOffset: 0)
    store.values.setEnabled(false, for: .shelf)
    store.values.surface = .glass
    store.values.form = .island
    store.values.topGap = 35
    store.values.glassShade = 0.75
    store.values.pick(Color(.sRGB, red: 1, green: 0.5, blue: 0))
    #expect(store.values.customRGB == 0xFF8000)
    store.values.trigger = .trackpad
    store.values.swipeDistance = 18
    store.values.reverseSwipe = true
    store.values.closeDelay = 620
    store.values.duration = 0.49
    store.values.hideInFullscreen = true
    let loaded = SettingsStore(defaults: defaults)
    #expect(loaded.values == store.values)
    let order = loaded.values.visibleSections
    #expect(order == [.reminders, .player, .calendar, .notes, .clipboard])
    loaded.values.resetAppearance()
    #expect(loaded.values.customRGB == nil && loaded.values.surface == .black)
    #expect(loaded.values.form == .notch && loaded.values.topGap == 6)
    #expect(loaded.values.trigger == .trackpad && loaded.values.duration == 0.49)
    loaded.values.resetBehavior()
    #expect(loaded.values.trigger == .hover && !loaded.values.hideInFullscreen)
    #expect(loaded.values.visibleSections == order)
}

@Test func trackpadDirectionMomentumAndThreshold() {
    var gesture = TrackpadGesture()
    var prefs = Preferences()
    prefs.swipeDistance = 32
    func read(_ x: Double, _ y: Double, _ phase: NSEvent.Phase, inverted: Bool = false,
              momentum: NSEvent.Phase = []) -> Bool? {
        gesture.read(x: x, y: y, inverted: inverted, phase: phase,
                     momentum: momentum, timestamp: 100, preferences: prefs)
    }
    #expect(read(0, -12, .began) == nil)
    #expect(read(1, -20, .changed) == true)
    #expect(read(1, 80, .changed) == nil)
    #expect(read(0, 0, .ended) == nil)
    #expect(read(0, 60, [], momentum: .changed) == nil)
    #expect(read(80, -34, .began) == nil)
    #expect(read(0, -50, .changed) == nil)
    #expect(read(0, 32, .began) == false)
    #expect(read(0, 32, .began, inverted: true) == true)
    prefs.reverseSwipe = true
    #expect(read(0, 32, .began, inverted: true) == false)
    #expect(read(0, -25, .began) == nil)
    #expect(read(0, 0, .cancelled) == nil)
    #expect(read(0, -10, .changed) == nil)
}

@Test @MainActor func switchingTriggersCancelsPendingHover() async throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = SettingsStore(defaults: defaults)
    store.values.hoverDelay = 20
    store.values.closeDelay = 20
    let island = IslandController(settings: store, openSettings: {})
    island.hoverChanged(true)
    store.values.trigger = .click
    island.hoverChanged(true)
    try await Task.sleep(for: .milliseconds(60))
    #expect(!island.state.expanded)
    island.trackpadChanged(true)
    #expect(!island.state.expanded)
    island.activateCompact()
    #expect(island.state.expanded && !island.state.pinned)
    island.hoverChanged(false)
    // Other offscreen windows render on the same main actor. Wait for the
    // scheduled change instead of assuming the actor is free at a fixed time.
    let deadline = ContinuousClock.now + .seconds(2)
    while island.state.expanded && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(10))
    }
    try #require(!island.state.expanded)
    store.values.trigger = .trackpad
    island.hoverChanged(true)
    try await Task.sleep(for: .milliseconds(60))
    #expect(!island.state.expanded)
    island.scrubbingChanged(true)
    island.trackpadChanged(true)
    #expect(!island.state.expanded)
    island.scrubbingChanged(false)
    island.trackpadChanged(true)
    #expect(island.state.expanded)
    island.togglePin()
    island.trackpadChanged(false)
    #expect(island.state.expanded)
    island.hoverChanged(true)
    island.togglePin()
    island.trackpadChanged(false)
    #expect(!island.state.expanded)
}

@Test(arguments: Preferences.Form.allCases) @MainActor func appKitScrollDelivery(form: Preferences.Form) throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = SettingsStore(defaults: defaults)
    store.values.trigger = .trackpad
    store.values.form = form
    let island = IslandController(settings: store, openSettings: {})
    island.position(on: try #require(NSScreen.screens.first))
    // Construct local AppKit events only. Never post input to the system.
    func wheel(_ unit: CGScrollEventUnit) throws -> NSEvent {
        let event = try #require(CGEvent(scrollWheelEvent2Source: nil, units: unit,
                                        wheelCount: 1, wheel1: -72, wheel2: 0, wheel3: 0))
        return try #require(NSEvent(cgEvent: event))
    }
    let mouse = try wheel(.line)
    #expect(island.panel.handleGesture?(mouse) == false)
    #expect(!island.state.expanded)
    let swipe = try wheel(.pixel)
    #expect(swipe.hasPreciseScrollingDeltas)
    store.values.reverseSwipe = swipe.isDirectionInvertedFromDevice
    island.panel.sendEvent(swipe)
    #expect(island.state.expanded)
}

@Test @MainActor func disabledSectionsRespectSessionData() throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    let board = NSPasteboard.withUniqueName()
    let clipboard = ClipboardHistory(pasteboard: board)
    defer { defaults.removePersistentDomain(forName: name); clipboard.stop(); board.releaseGlobally() }
    let store = SettingsStore(defaults: defaults)
    store.values.order.move(fromOffsets: [1], toOffset: 0)
    let notebook = Notebook(file: FileManager.default.temporaryDirectory.appending(path: name))
    let tools = Productivity(planner: Planner(defaults: defaults), notebook: notebook, clipboard: clipboard)
    let island = IslandController(settings: store, productivity: tools, openSettings: {})
    #expect(island.state.section == .shelf)
    island.targetChanged(.shelf, direct: true)
    #expect(island.state.expanded)
    store.values.setEnabled(false, for: .shelf)
    #expect(island.state.target == nil && island.state.section == .player)
    island.targetChanged(.shelf, direct: true)
    #expect(island.state.target == nil)
    #expect(!island.acceptDrop(.shelf, urls: [FileManager.default.temporaryDirectory]))
    island.showSection(.shelf)
    #expect(island.state.section == .player)
    clipboard.start()
    board.clearContents()
    board.setString("Sample", forType: .string)
    clipboard.checkForChange()
    store.values.setEnabled(false, for: .clipboard)
    #expect(!clipboard.recording && clipboard.clips.count == 1)
    store.values.setEnabled(true, for: .clipboard)
    #expect(!clipboard.recording)
    store.values.order.move(fromOffsets: [3], toOffset: 0)
    store.values.setEnabled(false, for: .player)
    #expect(island.state.section == .notes && notebook.editable)
}

@Test(arguments: Preferences.Form.allCases) @MainActor func fullscreenHonorsPinAndRestores(form: Preferences.Form) throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = SettingsStore(defaults: defaults)
    store.values.trigger = .click
    store.values.form = form
    let island = IslandController(settings: store, openSettings: {})
    island.position(on: try #require(NSScreen.screens.first))
    island.updateVisibility(.fullScreen)
    #expect(!island.hiddenForFullscreen)
    #expect(island.panel.collectionBehavior.contains(.fullScreenAuxiliary))
    store.values.hideInFullscreen = true
    #expect(island.panel.collectionBehavior.contains(.fullScreenNone))
    island.updateVisibility([])
    island.activateCompact()
    island.updateVisibility([.fullScreen, .autoHideMenuBar])
    #expect(island.hiddenForFullscreen && !island.state.expanded)
    island.activateCompact()
    #expect(!island.state.expanded)
    island.updateVisibility([.autoHideMenuBar, .autoHideDock])
    #expect(!island.hiddenForFullscreen)
    island.togglePin()
    island.updateVisibility(.fullScreen)
    #expect(island.hiddenForFullscreen && island.state.pinned)
    island.updateVisibility([])
    #expect(!island.hiddenForFullscreen && island.state.expanded)
    store.values.hideInFullscreen = false
    #expect(island.panel.collectionBehavior.contains(.fullScreenAuxiliary))
}

@Test @MainActor func customizationPreviews() async throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = SettingsStore(defaults: defaults)
    store.values.surface = .glass
    store.values.customRGB = 0xFFAD7D
    store.values.trigger = .trackpad
    store.values.width = 214
    store.values.height = 34
    store.values.order.move(fromOffsets: [2], toOffset: 0)
    store.values.setEnabled(false, for: .reminders)
    let media = MediaCenter(defaults: defaults)
    let tools = Productivity(planner: Planner(defaults: defaults))
    let island = IslandController(settings: store, media: media, productivity: tools, openSettings: {})
    island.position(on: try #require(NSScreen.screens.first))
    island.trackpadChanged(true)
    try await Task.sleep(for: .seconds(1))
    #expect(island.state.section == .calendar)
    #expect(island.panel.frame.height == island.state.headerHeight + 267)
    let panelView = try #require(island.panel.contentView)
    try recordIfRequested(panelView, as: "GlassIsland")
    for (page, title) in [(SettingsPage.appearance, "Appearance"), (.modules, "Modules"), (.general, "Trackpad")] {
        let settings = SettingsView(store: store, state: island.state, media: media,
                                    togglePin: {}, page: page).makeWindow()
        let content = try #require(settings.contentView)
        #expect(content.frame.size == CGSize(width: 704, height: 616))
        try recordIfRequested(content, as: title)
    }
    store.values.width = 340
    store.values.height = 48
    store.values.radius = 24
    store.values.customRGB = 0
    #expect(store.values.accentColor != store.values.chosenColor)
    let large = SettingsView(store: store, state: island.state, media: media,
                             togglePin: {}, page: .appearance).makeWindow()
    try recordIfRequested(try #require(large.contentView), as: "LargeAppearance")
}
