import SwiftUI
import Testing
@testable import Cove

@Test @MainActor func appKitWindowFrames() async throws {
    _ = NSApplication.shared
    let screen = try #require(NSScreen.screens.first)
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let settings = SettingsStore(defaults: defaults)
    let island = IslandController(settings: settings, openSettings: {})
    island.position(on: screen)
    let panel = island.panel
    let content = try #require(panel.contentView)
    let compact = panel.frame
    #expect(abs(compact.midX - screen.frame.midX) <= 0.5)
    #expect(compact.maxY == screen.frame.maxY)
    #expect(content.frame.size == compact.size)
    try recordIfRequested(content, as: "Compact")

    island.togglePin()
    try await waitForUI { !island.isAnimating }
    let expanded = panel.frame
    #expect(expanded.maxY == compact.maxY)
    #expect(expanded.width > compact.width)
    #expect(expanded.height == island.state.headerHeight + IslandLayout.idleHeight)
    #expect(content.frame.size == expanded.size)
    try recordIfRequested(content, as: "Expanded")

    let root = SettingsView(store: settings, state: island.state, media: MediaCenter(defaults: defaults), togglePin: {})
    let window = root.makeWindow()
    let form = try #require(window.contentView)
    form.layoutSubtreeIfNeeded()
    let formSize = form.frame.size
    try #require(formSize == CGSize(width: 704, height: 616))
    try recordIfRequested(form, as: "Settings")

    island.togglePin()
    try await waitForUI { !island.isAnimating }
    #expect(panel.frame == compact)
}

// Render only the test's own offscreen views, never the desktop.
@MainActor func recordIfRequested(_ view: NSView, as name: String) throws {
    guard let directory = ProcessInfo.processInfo.environment["COVE_PREVIEWS"] else { return }
    view.layoutSubtreeIfNeeded()
    let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: rep)
    let png = try #require(rep.representation(using: .png, properties: [:]))
    try png.write(to: URL(filePath: directory).appending(path: name + ".png"))
}
