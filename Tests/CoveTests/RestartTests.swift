import AppKit
import Testing
@testable import Cove

@Test @MainActor func retiringControlsPreservesOtherPreferences() throws {
    let id = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: id))
    defer { defaults.removePersistentDomain(forName: id) }
    var values = Preferences()
    values.showWaveform = true
    values.height = 31
    values.hoverDelay = 0
    values.accent = .sky
    values.setEnabled(false, for: .notes)
    var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(values)) as? [String: Any])
    json["hud"] = ["volume": true, "brightness": true, "suppress": true]
    json["futureOption"] = 7
    defaults.set(try JSONSerialization.data(withJSONObject: json), forKey: "island.preferences.v1")
    let service = TestLoginService()
    service.status = .enabled
    let store = SettingsStore(defaults: defaults, loginItem: LoginItem(service: service))
    #expect(store.values == values)
    #expect(store.loginItem.enabled && service.requests.isEmpty)
    let saved = try #require(defaults.data(forKey: "island.preferences.v1"))
    let migrated = try #require(JSONSerialization.jsonObject(with: saved) as? [String: Any])
    #expect(migrated["hud"] == nil)
    #expect(migrated["futureOption"] as? Int == 7)
    #expect(SettingsPage.allCases.map(\.rawValue) == ["Behavior","Appearance","Modules","Mini Player","Productivity","Updates"])
}

@Test @MainActor func restartSnapshotDetectsChangesWithoutSavingContent() throws {
    let id = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: id))
    let notebook = FileManager.default.temporaryDirectory.appending(path: id)
    defer {
        defaults.removePersistentDomain(forName: id)
        try? FileManager.default.removeItem(at: notebook)
    }
    let secret = "Private note " + id
    try Data(secret.utf8).write(to: notebook)
    defaults.set([Player.spotify.rawValue, Player.music.rawValue], forKey: "media.enabled")
    func snapshot(_ session: String) throws -> RestartCheck.Snapshot {
        try RestartCheck.snapshot(boot: session, defaults: defaults, notebook: notebook)
    }
    let original = try snapshot("first")
    #expect(!original.isLaterBoot("first"))
    #expect(!original.isLaterBoot(""))
    #expect(original.isLaterBoot("second"))
    #expect(!String(decoding: try JSONEncoder().encode(original), as: UTF8.self).contains(secret))
    defaults.set([Player.music.rawValue, Player.spotify.rawValue], forKey: "media.enabled")
    #expect(try snapshot("first") == original)
    defaults.set(true, forKey: PlannerModule.calendar.key)
    #expect(try snapshot("second").connections != original.connections)
    var prefs = Preferences()
    prefs.showWaveform = true
    defaults.set(try JSONEncoder().encode(prefs), forKey: "island.preferences.v1")
    #expect(try snapshot("second").settings != original.settings)
    try Data("Updated".utf8).write(to: notebook)
    #expect(try snapshot("second").notebook != original.notebook)
}

@Test @MainActor func loginFlagIsIndependentOfLaunchRegistration() {
    let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass),
        eventID: AEEventID(kAEOpenApplication), targetDescriptor: nil, returnID: -1, transactionID: 0)
    #expect(!RestartCheck.loginEvent(nil))
    #expect(!RestartCheck.loginEvent(event))
    event.setParam(NSAppleEventDescriptor(enumCode: OSType(keyAELaunchedAsLogInItem)),
                   forKeyword: AEKeyword(keyAEPropData))
    #expect(RestartCheck.loginEvent(event))
}
