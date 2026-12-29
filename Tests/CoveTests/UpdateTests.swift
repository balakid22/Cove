import AppKit
import CryptoKit
import Testing
@testable import Cove

private let releases = Data(#"""
[
  {"tag_name":"v0.9.0","draft":false,"prerelease":false,"assets":[]},
  {"tag_name":"v0.11.0","draft":false,"prerelease":true,"assets":[
    {"name":"Cove-0.11.0-arm64.dmg","state":"uploaded","size":4},
    {"name":"Cove-0.11.0-arm64.dmg.sig","state":"uploaded","size":64}
  ]},
  {"tag_name":"v40.0.0","draft":true,"prerelease":false,"assets":[]},
  {"tag_name":"v99.0.0/../../bad","draft":false,"prerelease":false,"assets":[]},
  {"tag_name":"v0.10.0","draft":false,"prerelease":false,"assets":[]}
]
"""#.utf8)

@Test func releaseSelectionIncludesBetasWithoutDowngrades() throws {
    let installed = try #require(CoveVersion("0.9.0"))
    let latest = try #require(try CoveRelease.newest(in: releases, after: installed, includeBetas: true))
    #expect(latest.beta && latest.imageSize == 4)
    #expect(latest.image.absoluteString == "https://github.com/balakid22/Cove/releases/download/v0.11.0/Cove-0.11.0-arm64.dmg")
    #expect(latest.signature.absoluteString == latest.image.absoluteString + ".sig")
    let stable = try #require(try CoveRelease.newest(in: releases, after: installed, includeBetas: false))
    #expect(stable.version.description == "0.10.0" && stable.imageSize == nil)
    #expect(try CoveRelease.newest(in: releases, after: latest.version, includeBetas: true) == nil)
    #expect(try CoveRelease.newest(in: releases, after: stable.version, includeBetas: false) == nil)
    #expect(throws: UpdateError.unavailable) {
        try CoveRelease.newest(in: Data("{}".utf8), after: installed, includeBetas: true)
    }
    for tag in ["0.2.00", "1.0.0-beta", "-1.0.0", "1", "0...1", "2.1/3.4"] {
        #expect(CoveVersion(tag) == nil)
    }
}

@Test func rejectUnsignedModifiedAndMisdirectedUpdates() throws {
    let key = Curve25519.Signing.PrivateKey()
    let publicKey = key.publicKey.rawRepresentation
    let bytes = Data([1, 2, 3, 4])
    let signature = try key.signature(for: bytes)
    let current = try #require(CoveVersion("0.9.0"))
    let next = try #require(try CoveRelease.newest(in: releases, after: current, includeBetas: true))
    try next.verify(bytes, signature: signature, publicKey: publicKey)
    #expect(throws: UpdateError.invalid) {
        try next.verify(Data([4,3,2,1]), signature: signature, publicKey: publicKey)
    }
    #expect(throws: UpdateError.invalid) {
        try next.verify(bytes, signature: Data(), publicKey: publicKey)
    }
    #expect(throws: UpdateError.invalid) {
        try next.verify(bytes, signature: signature, publicKey: Curve25519.Signing.PrivateKey().publicKey.rawRepresentation)
    }
    let mismatch = CoveRelease(version: next.version, beta: true, imageSize: 4, digest: "sha256:wrong")
    #expect(throws: UpdateError.invalid) { try mismatch.verify(bytes, signature: signature, publicKey: publicKey) }
    #expect(GitHubUpdates.allowed(next.image))
    #expect(GitHubUpdates.allowed(GitHubUpdates.feed))
    for target in ["http://github.com/", "https://github.com.example.com/", "file:///tmp/a",
                   "https://bad@github.com/", "https://github.com:1234/"] {
        #expect(!GitHubUpdates.allowed(URL(string: target)))
    }
}

@Test @MainActor func updateSwapRollsBackOnLaunchFailure() async throws {
    let manager = FileManager.default
    let root = manager.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? manager.removeItem(at: root) }
    let old = root.appending(path: "Cove.app")
    let replacement = root.appending(path: "swap/Cove.app")
    try manager.createDirectory(at: old, withIntermediateDirectories: true)
    let installer = UpdateInstaller(installed: old, build: 1, key: Data())
    for success in [false, true] {
        try manager.createDirectory(at: replacement, withIntermediateDirectories: true)
        try Data().write(to: replacement.appending(path: "new"))
        do {
            try await installer.replace(replacement) { url in
                #expect(manager.fileExists(atPath: url.appending(path: "new").path))
                if !success { throw UpdateError.install }
            }
            #expect(success)
        } catch UpdateError.relaunch { #expect(!success) }
        #expect(manager.fileExists(atPath: old.path))
        #expect(manager.fileExists(atPath: old.appending(path: "new").path) == success)
        #expect(!manager.fileExists(atPath: replacement.path))
    }
}

@Test @MainActor func updatesSettingsAndCancellation() async throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let sample = UpdateCenter(defaults: defaults, version: "0.12.3")
    let previewStore = SettingsStore(defaults: defaults, updates: sample)
    let previewMedia = MediaCenter(defaults: defaults)
    let previewIsland = IslandController(settings: previewStore, media: previewMedia, openSettings: {})
    let preview = SettingsView(store: previewStore, state: previewIsland.state, media: previewMedia,
                               togglePin: {}, page: .updates).makeWindow()
    try recordIfRequested(try #require(preview.contentView), as: "Updates")
    let updates = UpdateCenter(defaults: defaults, version: "0.10.0")
    #expect(updates.includeBetas && updates.phase == .idle)
    updates.check { _,_ in try await Task.sleep(for: .seconds(10)); return nil }
    #expect(updates.phase == .checking)
    updates.cancel()
    #expect(updates.phase == .idle && updates.lastCheck == nil)
    updates.check { version, beta in try CoveRelease.newest(in: releases, after: version, includeBetas: beta) }
    for _ in 0..<100 where updates.working { try await Task.sleep(for: .milliseconds(10)) }
    guard case .available(let found) = updates.phase else { Issue.record("Expected the signed beta"); return }
    #expect(found.version.description == "0.11.0")
    let store = SettingsStore(defaults: defaults, updates: updates)
    let media = MediaCenter(defaults: defaults)
    let island = IslandController(settings: store, media: media, openSettings: {})
    let window = SettingsView(store: store, state: island.state, media: media,
                              togglePin: {}, page: .updates).makeWindow()
    let view = try #require(window.contentView)
    #expect(view.bounds.size == CGSize(width: 704, height: 616))
    try recordIfRequested(view, as: "UpdateAvailable")
    updates.includeBetas = false
    let restored = UpdateCenter(defaults: defaults, version: "0.10.0")
    #expect(!restored.includeBetas && restored.lastCheck != nil)
    updates.check { version, beta in try CoveRelease.newest(in: releases, after: version, includeBetas: beta) }
    for _ in 0..<100 where updates.working { try await Task.sleep(for: .milliseconds(10)) }
    #expect(updates.phase == .current)
    updates.check { _,_ in throw UpdateError.rateLimit }
    for _ in 0..<100 where updates.working { try await Task.sleep(for: .milliseconds(10)) }
    #expect(updates.phase == .failed(UpdateError.rateLimit.rawValue))
}

// Explicit packaging check. No network, real app replacements or user data.
@Test(.enabled(if: ProcessInfo.processInfo.environment["COVE_TEST_DMG"] != nil))
func signedUpdateDiskImage() async throws {
    let path = try #require(ProcessInfo.processInfo.environment["COVE_TEST_DMG"])
    let file = URL(fileURLWithPath: path)
    let contents = try Data(contentsOf: file)
    let signature = try Data(contentsOf: file.appendingPathExtension("sig"))
    let info = try Data(contentsOf: URL(fileURLWithPath: "Resources/Info.plist"))
    let plist = try #require(PropertyListSerialization.propertyList(from: info, format: nil) as? [String: Any])
    let publicValue = try #require(plist["CoveUpdatePublicKey"] as? String)
    let key = try #require(Data(base64Encoded: publicValue))
    let version = try #require((plist["CFBundleShortVersionString"] as? String).flatMap(CoveVersion.init))
    let currentBuild = try #require((plist["CFBundleVersion"] as? String).flatMap(Int.init))
    let release = CoveRelease(version: version, beta: true, imageSize: contents.count, digest: nil)
    try release.verify(contents, signature: signature, publicKey: key)
    let installer = UpdateInstaller(installed: file, build: currentBuild - 1, key: key)
    let staged = try installer.stageVerifiedImage(contents, version: version)
    defer { UpdateInstaller.discard(staged) }
    #expect(throws: UpdateError.incompatible) {
        try UpdateInstaller(installed: file, build: currentBuild, key: key).validate(staged, version: version)
    }
}

private let fixtureCheck: UpdateCenter.Fetch = { version, betas in
    try CoveRelease.newest(in: releases, after: version, includeBetas: betas)
}

@Test @MainActor func launchCheckDefaultsOnAndRespectsSavedOptOut() async throws {
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let first = UpdateCenter(defaults: defaults, version: "0.10.0")
    #expect(first.checkOnLaunch && first.includeBetas)
    first.checkAtLaunch(using: fixtureCheck)
    try await waitForUI { !first.working }
    guard case .available = first.phase else { Issue.record("Expected an automatic check"); return }

    first.checkOnLaunch = false
    let next = UpdateCenter(defaults: defaults, version: "0.10.0")
    next.checkAtLaunch { _,_ in Issue.record("Automatic checks should be off"); return nil }
    #expect(!next.checkOnLaunch && next.phase == .idle)
    next.check(using: fixtureCheck)
    try await waitForUI { !next.working }
    guard case .available = next.phase else { Issue.record("Manual checks should still work"); return }
    #expect(!next.checkOnLaunch)
}

@Test @MainActor func launchCheckHonorsReleasePreferences() async throws {
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let first = UpdateCenter(defaults: defaults, version: "0.10.0")
    first.includeBetas = false
    let second = UpdateCenter(defaults: defaults, version: "0.10.0")
    #expect(second.checkOnLaunch && !second.includeBetas)
    var notices = [CoveRelease]()
    second.launchNotice = { if let release = $0 { notices.append(release) } }
    second.checkAtLaunch(using: fixtureCheck)
    try await waitForUI { !second.working }
    #expect(second.phase == .current && notices.isEmpty)
    second.checkAtLaunch { _,_ in Issue.record("Duplicate check"); return nil }
    #expect(!second.working)
    second.includeBetas = true
    second.check(using: fixtureCheck)
    try await waitForUI { !second.working }
    #expect(notices.isEmpty)
    let third = UpdateCenter(defaults: defaults, version: "0.10.0")
    third.launchNotice = second.launchNotice
    third.checkAtLaunch(using: fixtureCheck)
    try await waitForUI { !third.working }
    #expect(notices.count == 1 && notices.first?.version.description == "0.11.0")
    third.checkAtLaunch { _,_ in Issue.record("Already checked"); return nil }
    #expect(!third.working)
}

@Test @MainActor func launchCheckDisabledMidRequestAndOfflineAreQuiet() async throws {
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let updates = UpdateCenter(defaults: defaults, version: "0.10.0")
    updates.launchNotice = { if $0 != nil { Issue.record("Unexpected notice") } }
    updates.checkAtLaunch { version, beta in
        try? await Task.sleep(for: .milliseconds(100))
        return try await fixtureCheck(version, beta)
    }
    #expect(updates.phase == .checking)
    updates.checkOnLaunch = false
    try await Task.sleep(for: .milliseconds(160))
    #expect(updates.phase == .idle && updates.lastCheck == nil)
    let next = UpdateCenter(defaults: defaults, version: "0.10.0")
    #expect(!next.checkOnLaunch)
    next.launchNotice = updates.launchNotice
    next.checkOnLaunch = true
    next.checkAtLaunch { _,_ in throw URLError(.notConnectedToInternet) }
    try await waitForUI { !next.working }
    #expect(next.lastCheck == nil)
    next.check(using: fixtureCheck)
    try await waitForUI { !next.working }
    #expect(next.lastCheck != nil)
}

@Test(arguments: Preferences.Form.allCases)
@MainActor func islandUpdateNoticeOpensSettingsAndRestoresCompactSize(form: Preferences.Form) async throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let updates = UpdateCenter(defaults: defaults, version: "0.10.0")
    let store = SettingsStore(defaults: defaults, updates: updates)
    store.values.form = form
    store.values.showWaveform = true
    store.values.hoverDelay = 0
    store.values.hideInFullscreen = true
    var opened = 0
    let media = MediaCenter(defaults: defaults)
    let island = IslandController(settings: store, media: media) { opened += 1 }
    island.position(on: try #require(NSScreen.screens.first))
    let waveformBefore = media.waveformVisible
    let compact = island.panel.frame
    island.updateVisibility(.fullScreen)
    updates.checkAtLaunch(using: fixtureCheck)
    try await waitForUI { !updates.working }
    #expect(island.state.updateNotice == nil && opened == 0)
    island.updateVisibility([])
    island.hoverChanged(false)
    try await waitForUI { island.state.updateNotice != nil && !island.isAnimating }
    #expect(island.state.noticeOpacity >= 0.99 && island.panel.frame.width == 352)
    #expect(island.panel.frame.maxY == compact.maxY)
    #expect(island.panel.frame.height >= IslandLayout.noticeHeight)
    #expect(island.state.updateNotice?.version.description == "0.11.0")
    #expect(!media.waveformVisible)
    try recordIfRequested(try #require(island.panel.contentView), as: form == .island ? "IslandUpdate" : "NotchUpdate")
    island.hoverChanged(true)
    try await Task.sleep(for: .milliseconds(40))
    #expect(!island.state.expanded && !island.state.pinned)
    island.reviewUpdate()
    #expect(store.selectedPage == .updates && opened == 1)
    try await waitForUI { island.state.updateNotice == nil }
    #expect(island.panel.frame == compact && !updates.working)
    #expect(media.waveformVisible == waveformBefore)
    guard case .available = updates.phase else { Issue.record("Review must not install"); return }
}

@Test @MainActor func islandUpdateNoticeWaitsForInteractionAndTimesOut() async throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let updates = UpdateCenter(defaults: defaults, version: "0.10.0")
    let store = SettingsStore(defaults: defaults, updates: updates)
    store.values.trigger = .click
    store.values.duration = 0.18
    let island = IslandController(settings: store, media: MediaCenter(defaults: defaults),
                                  noticeDuration: .milliseconds(180)) { Issue.record("Unexpected Settings") }
    island.position(on: try #require(NSScreen.screens.first))
    island.hoverChanged(false)
    let original = island.panel.frame
    island.targetChanged(.shelf, direct: true)
    updates.checkAtLaunch(using: fixtureCheck)
    try await waitForUI { !updates.working }
    #expect(island.state.expanded && island.state.updateNotice == nil)
    island.targetChanged(nil, direct: false)
    island.hoverChanged(false)
    try await waitForUI { island.state.updateNotice != nil }
    island.hoverChanged(true)
    try await Task.sleep(for: .milliseconds(350))
    #expect(island.state.updateNotice != nil && !island.state.expanded)
    island.hoverChanged(false)
    // Resyncing an already absent pointer should not keep the notice alive.
    let deadline = ContinuousClock.now + .seconds(3)
    while island.state.updateNotice != nil && ContinuousClock.now < deadline {
        island.hoverChanged(false)
        try await Task.sleep(for: .milliseconds(40))
    }
    #expect(island.state.updateNotice == nil)
    #expect(island.panel.frame == original)
}
