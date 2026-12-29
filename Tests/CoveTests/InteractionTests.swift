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
