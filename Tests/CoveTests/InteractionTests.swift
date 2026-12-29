import AppKit
import Testing
@testable import Cove

@Test @MainActor func hoverCancellationAndPinning() async throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = SettingsStore(defaults: defaults)
    store.values.hoverDelay = 50
    let controller = IslandController(settings: store, openSettings: {})
    func waitForExpansion(_ expected: Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(2)
        while controller.state.expanded != expected && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(controller.state.expanded == expected)
    }
    #expect(!controller.panel.canBecomeKey)
    #expect(controller.panel.styleMask.contains(.nonactivatingPanel))

    controller.hoverChanged(true)
    controller.hoverChanged(false)
    try await Task.sleep(for: .milliseconds(100))
    #expect(!controller.state.expanded)

    controller.hoverChanged(true)
    try await waitForExpansion(true)
    controller.togglePin()
    controller.hoverChanged(false)
    try await Task.sleep(for: .milliseconds(220))
    #expect(controller.state.expanded)
    controller.togglePin()
    #expect(!controller.state.expanded)

    controller.hoverChanged(true)
    try await waitForExpansion(true)
    controller.hoverChanged(false)
    try await waitForExpansion(false)
}
