import AppKit
import Testing
@testable import Cove

// The main run loop can be busy drawing previews during parallel test runs.
// Wait for the actual state, with a deadline for a stalled animation.
@MainActor func waitForUI(_ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async throws {
    let deadline = ContinuousClock.now + .seconds(4)
    while !condition() && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(20))
    }
    try #require(condition(), sourceLocation: sourceLocation)
}

@Test @MainActor func hoverCancellationAndPinning() async throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = SettingsStore(defaults: defaults)
    store.values.hoverDelay = 50
    let controller = IslandController(settings: store, openSettings: {})
    #expect(!controller.panel.canBecomeKey)
    #expect(controller.panel.styleMask.contains(.nonactivatingPanel))

    controller.hoverChanged(true)
    controller.hoverChanged(false)
    try await Task.sleep(for: .milliseconds(100))
    #expect(!controller.state.expanded)

    controller.hoverChanged(true)
    try await waitForUI { controller.state.expanded }
    controller.togglePin()
    controller.hoverChanged(false)
    try await Task.sleep(for: .milliseconds(220))
    #expect(controller.state.expanded)
    controller.togglePin()
    #expect(!controller.state.expanded)

    controller.hoverChanged(true)
    try await waitForUI { controller.state.expanded }
    controller.hoverChanged(false)
    try await waitForUI { !controller.state.expanded }
}

@Test(arguments: Preferences.Form.allCases)
@MainActor func immediateHoverReversesAndStopsAtRest(form: Preferences.Form) async throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let settings = SettingsStore(defaults: defaults)
    settings.values.form = form
    settings.values.surface = .glass
    settings.values.hoverDelay = 0
    settings.values.closeDelay = 0
    let island = IslandController(settings: settings, openSettings: {})
    island.position(on: try #require(NSScreen.screens.first))
    let compact = island.panel.frame
    island.hoverChanged(true)
    // A zero delay should submit a frame before the next run loop turn.
    #expect(island.state.expanded && island.panel.frame.width > compact.width)
    #expect(island.panel.frame.maxY == compact.maxY)
    if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
        #expect(island.isAnimating && island.panel.frame.width < island.state.expandedWidth)
    }
    island.hoverChanged(false)
    island.hoverChanged(true)
    try await waitForUI { !island.isAnimating }
    #expect(island.state.expanded && island.panel.frame.width == island.state.expandedWidth)
    #expect(island.panel.frame.maxY == compact.maxY)
    island.hoverChanged(false)
    try await waitForUI { !island.isAnimating }
    #expect(!island.state.expanded && island.panel.frame == compact)
}

@Test(arguments: Preferences.Form.allCases)
@MainActor func glassMaskStretchesWithoutRebuilding(form: Preferences.Form) throws {
    _ = NSApplication.shared
    var prefs = Preferences()
    prefs.form = form
    let blur = BehindWindowBlur.Blur(frame: CGRect(x: 0, y: 0, width: 300, height: 80))
    blur.contour = IslandContour(prefs)
    blur.needsLayout = true
    blur.layoutSubtreeIfNeeded()
    let mask = try #require(blur.maskImage)
    #expect(mask.capInsets.left > 0 && mask.capInsets.left == mask.capInsets.right)
    #expect(mask.size.width == mask.capInsets.left + mask.capInsets.right + 1)
    blur.setFrameSize(CGSize(width: 460, height: 218))
    blur.needsLayout = true
    blur.layoutSubtreeIfNeeded()
    #expect(blur.maskImage === mask)
}
