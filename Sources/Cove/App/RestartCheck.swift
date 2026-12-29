import AppKit
import CryptoKit

// A single opt-in check by the installed app. No additional login helper
// starts Cove. A normal relaunch on the same boot cannot consume the check.
@MainActor final class RestartCheck {
    private static let folder = URL.applicationSupportDirectory.appending(path: "Cove")
    private static let marker = folder.appending(path: "RestartBaseline.json")
    private static let report = folder.appending(path: "RestartCheck.txt")
    static var isPending: Bool { FileManager.default.fileExists(atPath: marker.path) }

    struct Snapshot: Codable, Equatable {
        let boot: String
        let version: String
        let settings: String
        let connections: String
        let notebook: String

        func isLaterBoot(_ current: String) -> Bool {
            !boot.isEmpty && !current.isEmpty && boot != current
        }
    }

    private var lines = [String]()
    private init() {}

    static func loginEvent(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventID == kAEOpenApplication else { return false }
        let key = AEKeyword(keyAELaunchedAsLogInItem)
        return event.paramDescriptor(forKeyword: key)?.booleanValue == true ||
            event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == key
    }

    private static func bootSession() throws -> String {
        var bytes = [CChar](repeating: 0, count: 128)
        var count = bytes.count
        guard sysctlbyname("kern.bootsessionuuid", &bytes, &count, nil, 0) == 0,
              let id = bytes.withUnsafeBufferPointer({ UUID(uuidString: String(cString: $0.baseAddress!)) })
        else { throw CocoaError(.fileReadUnknown) }
        return id.uuidString
    }

    static func digest(_ data: Data) -> String {
        Data(SHA256.hash(data: data)).base64EncodedString()
    }

    static func snapshot(boot: String, defaults: UserDefaults, notebook: URL) throws -> Snapshot {
        let data = try defaults.data(forKey: "island.preferences.v1") ?? JSONEncoder().encode(Preferences())
        let saved = try JSONSerialization.jsonObject(with: data)
        let stable = try JSONSerialization.data(withJSONObject: saved, options: .sortedKeys)
        let connections: [String: Any] = [
            "players": (defaults.stringArray(forKey: "media.enabled") ?? []).sorted(),
            "preferred": defaults.string(forKey: "media.preferred") ?? "automatic",
            "calendar": defaults.bool(forKey: PlannerModule.calendar.key),
            "reminders": defaults.bool(forKey: PlannerModule.reminders.key)
        ]
        let state = try JSONSerialization.data(withJSONObject: connections, options: .sortedKeys)
        let book = FileManager.default.fileExists(atPath: notebook.path)
            ? try digest(Data(contentsOf: notebook, options: .mappedIfSafe)) : "absent"
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
        return Snapshot(boot: boot, version: version, settings: digest(stable),
                        connections: digest(state), notebook: book)
    }

    private static func current() throws -> Snapshot {
        try snapshot(boot: bootSession(), defaults: .standard, notebook: folder.appending(path: "Notebook.json"))
    }

    static func prepare(settings: SettingsStore) throws {
        settings.loginItem.refresh()
        guard settings.loginItem.enabled else { throw CocoaError(.featureUnsupported) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let baseline = try current()
        try JSONEncoder().encode(baseline).write(to: marker, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: marker.path)
        try write("Waiting for a new macOS boot and sign-in.\n")
    }

    static func beginIfRebooted(settings: SettingsStore, loginLaunch: Bool) -> RestartCheck? {
        guard isPending else { return nil }
        do {
            let previous = try JSONDecoder().decode(Snapshot.self, from: Data(contentsOf: marker))
            let session = try bootSession()
            guard previous.isLaterBoot(session) else { return nil }
            let now = try current()
            settings.loginItem.refresh()
            let check = RestartCheck()
            check.lines = [
                "Cove restart check · \(Date.now.ISO8601Format())",
                "Boot session changed · true",
                "Running from Applications · \(Bundle.main.bundleURL.path == "/Applications/Cove.app")",
                "macOS login launch event · \(loginLaunch ? "present" : "not supplied")",
                "Login item · \(settings.loginItem.summary)",
                "Same build · \(now.version == previous.version)",
                "Settings unchanged · \(now.settings == previous.settings)",
                "Player and planner selections unchanged · \(now.connections == previous.connections)",
                "Notebook and checklist unchanged · \(now.notebook == previous.notebook)"
            ]
            try write(check.lines.joined(separator: "\n") + "\n")
            try FileManager.default.removeItem(at: marker)
            return check
        } catch {
            try? write("Restart check could not compare the saved state. \(error.localizedDescription)\n")
            return nil
        }
    }

    private static func write(_ contents: String) throws {
        try Data(contents.utf8).write(to: report, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: report.path)
    }

    func append(_ message: String) {
        guard lines.count < 100 else { return }
        lines.append(message)
        try? Self.write(lines.joined(separator: "\n") + "\n")
    }
}
