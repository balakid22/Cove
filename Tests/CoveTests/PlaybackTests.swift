import AppKit
import Testing
@testable import Cove

private func example(_ player: Player) -> Track {
    Track(player: player, id: player.name, title: "Glass Horizon", artist: "Indigo Vale",
          album: "Reflection", duration: 224)
}

private actor TestPlayer: PlayerClient {
    let track: Track
    let image: CGImage?
    let denied: Bool
    var commands: [PlaybackCommand] = []
    var playing: Bool
    var position = 84.0

    init(_ player: Player, image: CGImage? = nil, playing: Bool = true, denied: Bool = false) {
        track = example(player)
        self.image = image
        self.playing = playing
        self.denied = denied
    }
    func authorize() throws {
        if denied { throw PlayerError.denied }
    }
    func read() -> Playback? { Playback(track: track, playing: playing, position: position) }
    func cover(for track: Track) -> CGImage? { image }
    func send(_ command: PlaybackCommand, for track: Track) {
        commands.append(command)
        if command == .toggle { playing.toggle() }
        if case .seek(let seconds) = command { position = seconds }
    }
}

@Test func timeAndScrubBounds() {
    #expect(Player.spotify.duration(secondsOrMilliseconds: 184_325) == 184.325)
    #expect(Player.music.duration(secondsOrMilliseconds: 184.325) == 184.325)
    #expect(Player.music.duration(secondsOrMilliseconds: .infinity) == 0)
    var sample = Playback(track: example(.music), playing: true, position: 84, timestamp: 5)
    #expect(sample.elapsed(at: 9) == 88)
    #expect(sample.elapsed(at: 999) == sample.track.duration)
    sample.playing = false
    #expect(sample.elapsed(at: 9) == 84)
    #expect(Playback.timestampLabel(72.99) == "1:12")
    #expect(Playback.timestampLabel(4000) == "1:06:40")
}

@Test func artworkSources() throws {
    #expect(Artwork.accepts(try #require(URL(string: "https://i.scdn.co/image/xyz"))))
    #expect(!Artwork.accepts(try #require(URL(string: "http://i.scdn.co/image/xyz"))))
    #expect(!Artwork.accepts(try #require(URL(string: "https://other.example/a.png"))))
    for address in ["https://i.scdn.co.example.org/a", "https://artist@i.scdn.co/a",
                    "https://i.scdn.co:8080/a", "https://cdn.spotifycdn.com@other.example/a"] {
        #expect(!Artwork.accepts(try #require(URL(string: address))))
    }
    #expect(Artwork.thumbnail(Data([1,2,3])) == nil)
}

@Test func artworkBoundsBeforeThumbnailing() throws {
    let fixture = NSBitmapImageRep(cgImage: try fixtureImage())
    let valid = try #require(fixture.representation(using: .png, properties: [:]))
    #expect(Artwork.thumbnail(valid)?.width == 192)
    let strip = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 8193, pixelsHigh: 1,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    let oversize = try #require(strip.representation(using: .png, properties: [:]))
    #expect(Artwork.thumbnail(oversize) == nil)
}

@Test @MainActor func playerSelectionAndCommands() async throws {
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let media = MediaCenter(defaults: defaults)
    let music = TestPlayer(.music)
    let spotify = TestPlayer(.spotify)
    media.attach(.music, client: music, requestAccess: true)
    try await eventually { media.playback?.track.player == .music }
    media.attach(.spotify, client: spotify, requestAccess: true)
    try await eventually { media.playback?.track.player == .spotify }
    media.perform(.seek(60), on: example(.music))
    #expect(await music.commands.isEmpty)
    media.preferred = .music
    #expect(media.playback?.track.player == .music)
    let restored = MediaCenter(defaults: defaults)
    #expect(restored.preferred == .music)
    #expect(restored.enabled == [.music, .spotify])
    media.perform(.seek(999), on: example(.music))
    #expect(media.playback?.position == 224)
    try await eventually { await music.commands == [.seek(224)] }
    media.perform(.toggle, on: example(.music))
    try await eventually { media.playback?.playing == false }
    media.disconnect(.music)
    #expect(media.playback?.track.player == .spotify)
    media.perform(.previous, on: example(.spotify))
    try await eventually { await spotify.commands == [.previous] }
    media.perform(.next, on: example(.spotify))
    try await eventually { await spotify.commands == [.previous, .next] }
    media.disconnect(.spotify)
    #expect(media.playback == nil)
    #expect(media.enabled.isEmpty)
}

@Test @MainActor func seekingSurvivesReselectingTheCurrentPlayer() async throws {
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let media = MediaCenter(defaults: defaults)
    defer { media.suspend() }
    media.attach(.music, client: TestPlayer(.music), requestAccess: true)
    try await eventually { media.playback != nil }
    media.perform(.seek(150), on: example(.music))
    // Changing player preference can run selection before the next read.
    media.preferred = .music
    #expect(media.playback?.position == 150)
}

@Test @MainActor func deniedPlayerNeverStarts() async throws {
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let media = MediaCenter(defaults: defaults)
    media.attach(.music, client: TestPlayer(.music, denied: true), requestAccess: true)
    try await eventually { media.connections[.music] == .denied }
    #expect(media.enabled.isEmpty)
    #expect(media.playback == nil)
}

@Test @MainActor func hidingPlayerStopsPlaybackUpdatesAndPreservesConnection() async throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = SettingsStore(defaults: defaults)
    let media = MediaCenter(defaults: defaults)
    let island = IslandController(settings: store, media: media, openSettings: {})
    media.attach(.music, client: TestPlayer(.music), requestAccess: true)
    try await eventually { media.playback != nil }
    store.values.setEnabled(false, for: .player)
    #expect(island.state.section == .shelf && media.playback == nil)
    #expect(media.enabled == [.music] && media.connections[.music] == .off)
    #expect(MediaCenter(defaults: defaults).enabled == [.music])
}

@MainActor private func eventually(_ condition: @MainActor () async -> Bool) async throws {
    for _ in 0..<100 {
        if await condition() { return }
        try await Task.sleep(for: .milliseconds(20))
    }
    Issue.record("Timed out waiting for the player state")
}

@Test func playerCutoutGeometry() {
    let screen = CGRect(x: -1500, y: 42, width: 1500, height: 960)
    let layout = IslandLayout(screen: screen, topInset: 37, cutoutWidth: 194)
    let frame = layout.frame(Preferences(), progress: 0, hasTrack: true)
    #expect(frame.width >= 194 + 316)
    #expect(frame.height >= 42)
    #expect(frame.midX == screen.midX)
    #expect(frame.maxY == screen.maxY)
}

// The compact view shares a stack with the wider, preloaded toolbar.
// Check both visible ends, since the NSPanel can be the right size even
// when SwiftUI has laid out the player beyond its bounds.
@MainActor private func checkCompactPlayer(_ content: NSView) throws {
    content.layoutSubtreeIfNeeded()
    let bitmap = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
    content.cacheDisplay(in: content.bounds, to: bitmap)
    let scale = CGFloat(bitmap.pixelsWide) / content.bounds.width
    var cover = 0, next = 0
    for y in (bitmap.pixelsHigh / 3)..<(bitmap.pixelsHigh * 2 / 3) {
        for x in Int(14 * scale)..<Int(34 * scale) {
            if let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
               c.redComponent > 0.5 && c.redComponent - c.blueComponent > 0.1 { cover += 1 }
            if let c = bitmap.colorAt(x: bitmap.pixelsWide - 1 - x, y: y)?.usingColorSpace(.sRGB),
               min(c.redComponent, c.greenComponent, c.blueComponent) > 0.85 { next += 1 }
        }
    }
    #expect(cover > 10)
    #expect(next > 10)
}

@Test @MainActor func miniPlayerWindows() async throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = SettingsStore(defaults: defaults)
    store.values.hoverDelay = 50
    store.values.showWaveform = true
    let media = MediaCenter(defaults: defaults)
    let island = IslandController(settings: store, media: media, openSettings: {})
    let screen = try #require(NSScreen.screens.first)
    island.position(on: screen)
    let art = try fixtureImage()
    media.attach(.spotify, client: TestPlayer(.spotify, image: art), requestAccess: true)
    try await eventually { media.artwork != nil }
    let panel = island.panel
    let content = try #require(panel.contentView)
    #expect(panel.frame.width >= 316)
    #expect(media.waveform.source == nil)
    media.waveform.update([0.05, 0.26, 0.55, 0.11, 0.02, 0.008, 0.046, 0.12, 0.43, 0.07, 0.01, 0.004])
    try checkCompactPlayer(content)
    try recordIfRequested(content, as: "PlayerCompact")

    island.pointerMoved(CGPoint(x: panel.frame.width - 30, y: 20))
    island.hoverChanged(true)
    try await Task.sleep(for: .milliseconds(120))
    #expect(!island.state.expanded)
    island.pointerMoved(CGPoint(x: 50, y: 5))
    try await Task.sleep(for: .milliseconds(120))
    #expect(!island.state.expanded)
    island.pointerMoved(CGPoint(x: 50, y: 22))
    try await waitForUI { island.state.expanded && !island.isAnimating }
    #expect(island.state.expanded)
    #expect(panel.frame.height == island.state.headerHeight + IslandLayout.detailHeight)
    try recordIfRequested(content, as: "PlayerExpanded")

    let settings = SettingsView(store: store, state: island.state, media: media,
                                togglePin: {}, page: .players).makeWindow()
    let form = try #require(settings.contentView)
    try recordIfRequested(form, as: "PlayerSettings")

    island.scrubbingChanged(true)
    island.hoverChanged(false)
    try await Task.sleep(for: .milliseconds(220))
    #expect(island.state.expanded)
    island.scrubbingChanged(false)
    media.disconnect(.spotify)
    #expect(media.artwork == nil)
}

@Test @MainActor func idleIsBlackAndPausingRestoresItsSize() async throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = SettingsStore(defaults: defaults)
    store.values.trigger = .click
    store.values.surface = .glass
    store.values.showWaveform = true
    #expect(SettingsStore(defaults: defaults).values.showWaveform)
    let media = MediaCenter(defaults: defaults)
    let island = IslandController(settings: store, media: media, openSettings: {})
    island.shelf.add([FileManager.default.temporaryDirectory])
    island.position(on: try #require(NSScreen.screens.first))
    let content = try #require(island.panel.contentView)
    let compact = island.panel.frame

    func checkBlack(_ name: String) throws {
        content.layoutSubtreeIfNeeded()
        let bitmap = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
        content.cacheDisplay(in: content.bounds, to: bitmap)
        var colored = 0
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                if let pixel = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                   pixel.alphaComponent > 0.5,
                   max(pixel.redComponent, pixel.greenComponent, pixel.blueComponent) > 0.03 {
                    colored += 1
                }
            }
        }
        #expect(colored == 0)
        #expect(bitmap.colorAt(x: bitmap.pixelsWide/2, y: bitmap.pixelsHigh/2)?.alphaComponent == 1)
        try recordIfRequested(content, as: name)
    }
    try checkBlack("IdleBlack")
    let player = TestPlayer(.music)
    media.attach(.music, client: player, requestAccess: true)
    try await eventually { media.playback?.playing == true }
    let playing = island.panel.frame
    #expect(playing.width >= 316 && playing.width > compact.width)
    store.values.showWaveform = false
    #expect(!SettingsStore(defaults: defaults).values.showWaveform)
    try await Task.sleep(for: .milliseconds(100))
    try recordIfRequested(content, as: "WaveformOff")
    media.perform(.toggle, on: example(.music))
    try await eventually { media.playback?.playing == false }
    #expect(island.panel.frame == compact)
    try await Task.sleep(for: .milliseconds(80))
    try checkBlack("PausedBlack")
    store.values.showWaveform = true
    try checkBlack("PausedWaveformEnabled")
    island.activateCompact()
    try await eventually { island.panel.frame.height == island.state.headerHeight + IslandLayout.detailHeight }
    #expect(island.state.expanded)
    try recordIfRequested(content, as: "ResumePlayer")
    media.perform(.toggle, on: example(.music))
    try await eventually { media.playback?.playing == true }
    media.suspend()
}

// A synthetic cover used only for previews. No library data or audio is required.
private func fixtureImage() throws -> CGImage {
    let colors = CGColorSpaceCreateDeviceRGB()
    let canvas = try #require(CGContext(data: nil, width: 220, height: 220, bitsPerComponent: 8,
        bytesPerRow: 0, space: colors, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let gradient = try #require(CGGradient(colorSpace: colors,
        colorComponents: [0.93,0.47,0.23,1, 0.68,0.52,0.92,1, 0.07,0.12,0.38,1],
        locations: [0,0.5,1], count: 3))
    canvas.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 50), end: CGPoint(x: 110, y: 210),
                              options: [.drawsBeforeStartLocation,.drawsAfterEndLocation])
    canvas.setFillColor(red: 1, green: 0.92, blue: 0.71, alpha: 1)
    canvas.fillEllipse(in: CGRect(x: 49, y: 40, width: 122, height: 122))
    for i in 0...13 {
        canvas.setFillColor(red: 0.07, green: 0.08, blue: 0.19, alpha: 0.96)
        canvas.fill(CGRect(x: 0, y: CGFloat(i) * 7, width: 220, height: 7 - CGFloat(i) * 0.44))
    }
    return try #require(canvas.makeImage())
}

@Test @MainActor func dynamicIslandPlaybackAndSwitching() async throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = SettingsStore(defaults: defaults)
    store.values.trigger = .click
    store.values.form = .island
    store.values.accent = .sky
    store.values.height = 31
    store.values.showWaveform = true
    let media = MediaCenter(defaults: defaults)
    defer { media.suspend() }
    let island = IslandController(settings: store, media: media, openSettings: {})
    let screen = try #require(NSScreen.screens.first)
    island.position(on: screen)
    let panel = island.panel
    let content = try #require(panel.contentView)
    let idle = panel.frame
    #expect(idle.maxY == screen.frame.maxY - screen.safeAreaInsets.top - 6)
    #expect(!island.state.hasCutout && panel.hasShadow)
    #expect(idle.size == CGSize(width: 156, height: 31))

    func checkPill(_ name: String) throws {
        content.layoutSubtreeIfNeeded()
        let bitmap = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
        content.cacheDisplay(in: content.bounds, to: bitmap)
        for x in [1, bitmap.pixelsWide - 2] {
            for y in [1, bitmap.pixelsHigh - 2] {
                #expect(bitmap.colorAt(x: x, y: y)?.alphaComponent == 0)
            }
        }
        let middle = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?
            .usingColorSpace(.sRGB))
        #expect(middle.alphaComponent == 1 && middle.redComponent + middle.greenComponent + middle.blueComponent < 0.01)
        try recordIfRequested(content, as: name)
    }
    try checkPill("IslandIdle")
    let client = TestPlayer(.spotify, image: try fixtureImage())
    media.attach(.spotify, client: client, requestAccess: true)
    try await waitForUI { media.artwork != nil && !island.isAnimating }
    #expect(panel.frame.size == CGSize(width: 322, height: 46))
    media.waveform.update([0.05, 0.26, 0.55, 0.11, 0.02, 0.008, 0.046, 0.12, 0.43, 0.07, 0.01, 0.004])
    #expect(panel.frame.maxY == idle.maxY && panel.frame.midX == idle.midX)
    try checkCompactPlayer(content)
    try recordIfRequested(content, as: "IslandPlaying")

    store.values.trigger = .hover
    store.values.hoverDelay = 0
    island.pointerMoved(CGPoint(x: 265, y: 22))
    island.hoverChanged(true)
    try await Task.sleep(for: .milliseconds(60))
    #expect(!island.state.expanded)
    island.pointerMoved(CGPoint(x: 165, y: 8))
    try await Task.sleep(for: .milliseconds(60))
    #expect(!island.state.expanded)
    island.pointerMoved(CGPoint(x: 75, y: 28))
    try await eventually { island.state.expanded }
    island.hoverChanged(false)
    try await eventually { !island.state.expanded }
    store.values.trigger = .click
    media.perform(.toggle, on: example(.spotify))
    try await waitForUI { media.playback?.playing == false && !island.isAnimating }
    #expect(panel.frame == idle)
    try checkPill("IslandPaused")
    media.perform(.toggle, on: example(.spotify))
    try await eventually { media.playback?.playing == true }
    island.activateCompact()
    try await waitForUI { !island.isAnimating }
    #expect(panel.frame.size == CGSize(width: 460, height: 218))
    #expect(island.state.expanded && panel.frame.maxY == idle.maxY)
    try recordIfRequested(content, as: "IslandExpanded")

    island.togglePin()
    island.showSection(.shelf)
    store.values.form = .notch
    #expect(island.state.pinned && island.state.showingShelf)
    #expect(!panel.hasShadow && panel.frame.maxY == screen.frame.maxY)
    store.values.form = .island
    store.values.topGap = 12
    #expect(island.state.pinned && island.state.showingShelf)
    #expect(panel.frame.maxY == idle.maxY - 6 && panel.frame.height == 250)
    store.values.surface = .glass
    try recordIfRequested(content, as: "IslandGlass")
    let window = SettingsView(store: store, state: island.state, media: media,
                              togglePin: {}, page: .appearance).makeWindow()
    let form = try #require(window.contentView)
    try recordIfRequested(form, as: "IslandAppearance")
}
