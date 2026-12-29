// Launch an isolated copy of a verified release. No files in the source app
// are changed. A fresh bundle ID keeps Cove's real preferences out of this run.
import AppKit

enum CheckFailure: Error { case invalidApp, launch, shutdown, command(String) }

func run(_ tool: String, _ arguments: [String]) throws -> String {
    let child = Process()
    child.executableURL = URL(fileURLWithPath: tool)
    child.arguments = arguments
    let output = Pipe()
    child.standardOutput = output
    try child.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    child.waitUntilExit()
    guard child.terminationStatus == 0 else { throw CheckFailure.command(tool) }
    return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
}

@MainActor func check() throws {
    let manager = FileManager.default
    let source = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true).standardizedFileURL
    guard source.lastPathComponent == "Cove.app",
          Bundle(url: source)?.bundleIdentifier == "local.cove.island" else { throw CheckFailure.invalidApp }
    _ = try run("/usr/bin/codesign", ["--verify", "--strict", source.path])
    let uid = UUID().uuidString
    let id = "local.cove.qa." + uid
    let folder = source.deletingLastPathComponent().appending(path: ".smoke-" + uid, directoryHint: .isDirectory)
    try manager.createDirectory(at: folder, withIntermediateDirectories: false)
    defer {
        UserDefaults.standard.removePersistentDomain(forName: id)
        try? manager.removeItem(at: folder)
    }
    let app = folder.appending(path: "Cove.app", directoryHint: .isDirectory)
    try manager.copyItem(at: source, to: app)
    let plist = app.appending(path: "Contents/Info.plist")
    _ = try run("/usr/bin/plutil", ["-replace", "CFBundleIdentifier", "-string", id, plist.path])
    _ = try run("/usr/bin/codesign", ["--force", "--sign", "-", "--options", "runtime",
                                     "--entitlements", "Resources/Cove.entitlements", app.path])
    let process = Process()
    process.executableURL = app.appending(path: "Contents/MacOS/Cove")
    let floating = CommandLine.arguments.contains("--use-dynamic-island")
    if floating { process.arguments = ["--use-dynamic-island"] }
    let start = ProcessInfo.processInfo.systemUptime
    try process.run()
    defer { if process.isRunning { process.terminate() } }
    let pid = process.processIdentifier
    func wait(_ seconds: Double, until test: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while !test() && Date() < end {
            RunLoop.current.run(until: Date().addingTimeInterval(0.025))
        }
        return test()
    }
    guard wait(8, until: { NSRunningApplication(processIdentifier: pid)?.isFinishedLaunching == true }),
          let instance = NSRunningApplication(processIdentifier: pid), instance.bundleIdentifier == id,
          instance.bundleURL?.standardizedFileURL.path == app.path else { throw CheckFailure.launch }
    print("Accessory launch finished in \(Int((ProcessInfo.processInfo.systemUptime - start) * 1000)) ms")
    guard instance.activationPolicy == .accessory else { throw CheckFailure.launch }
    func sample() throws -> String {
        try run("/bin/ps", ["-p", String(pid), "-o", "time=,rss="])
    }
    _ = wait(1, until: { !process.isRunning })
    print("CPU time and resident KB at idle start:", try sample())
    _ = wait(6, until: { !process.isRunning })
    print("CPU time and resident KB after 6 seconds:", try sample())
    if floating {
        guard let data = UserDefaults(suiteName: id)?.data(forKey: "island.preferences.v1"),
              let prefs = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              prefs["form"] as? String == "Dynamic Island" else { throw CheckFailure.launch }
        print("Dynamic Island preference saved")
    }
    guard process.isRunning, instance.terminate(),
          wait(5, until: { !process.isRunning }), process.terminationStatus == 0 else { throw CheckFailure.shutdown }
    print("Clean shutdown confirmed")
}

do { try MainActor.assumeIsolated { try check() } }
catch { print("Release check failed", error); exit(1) }
