import AppKit
import Darwin

// The replacement directory and installed app must live on the same volume.
// Keep the original in place until the complete replacement has been verified.
struct UpdateInstaller: Sendable {
    let installed: URL
    let build: Int
    let key: Data

    static func current() throws -> Self {
        #if !arch(arm64)
        throw UpdateError.incompatible
        #else
        let bundle = Bundle.main
        let url = bundle.bundleURL
        let manager = FileManager.default
        let parents = manager.urls(for: .applicationDirectory, in: [.userDomainMask, .localDomainMask])
        guard bundle.bundleIdentifier == "local.cove.island", url.lastPathComponent == "Cove.app",
              parents.contains(where: { $0.standardizedFileURL.path == url.deletingLastPathComponent().standardizedFileURL.path }),
              manager.isWritableFile(atPath: url.deletingLastPathComponent().path),
              let number = bundle.infoDictionary?["CFBundleVersion"] as? String, let build = Int(number),
              let string = bundle.infoDictionary?["CoveUpdatePublicKey"] as? String,
              let key = Data(base64Encoded: string), key.count == 32 else { throw UpdateError.location }
        return Self(installed: url, build: build, key: key)
        #endif
    }

    private func run(_ executable: String, _ arguments: [String]) throws {
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: executable)
        tool.arguments = arguments
        tool.standardInput = FileHandle.nullDevice
        tool.standardOutput = FileHandle.nullDevice
        tool.standardError = FileHandle.nullDevice
        try tool.run()
        tool.waitUntilExit()
        guard tool.terminationStatus == 0 else { throw UpdateError.install }
    }

    func validate(_ app: URL, version: CoveVersion) throws {
        let plist = app.appending(path: "Contents/Info.plist")
        let executable = app.appending(path: "Contents/MacOS/Cove")
        guard try app.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false,
              try executable.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true,
              let info = try PropertyListSerialization.propertyList(from: Data(contentsOf: plist),
                                      options: [], format: nil) as? [String: Any],
              info["CFBundleIdentifier"] as? String == "local.cove.island",
              info["CFBundleExecutable"] as? String == "Cove",
              info["CFBundleShortVersionString"] as? String == version.description,
              info["CoveUpdatePublicKey"] as? String == key.base64EncodedString(),
              let number = info["CFBundleVersion"] as? String, let newBuild = Int(number), newBuild > build,
              let minimum = info["LSMinimumSystemVersion"] as? String,
              let required = Self.systemVersion(minimum),
              ProcessInfo.processInfo.isOperatingSystemAtLeast(required),
              let architectures = Bundle(url: app)?.executableArchitectures,
              architectures.contains(NSNumber(value: CPU_TYPE_ARM64)) else { throw UpdateError.incompatible }
        do { try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path]) }
        catch { throw UpdateError.invalid }
    }

    static func systemVersion(_ string: String) -> OperatingSystemVersion? {
        let parts = string.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { Int($0) }
        guard (2...3).contains(parts.count), numbers.count == parts.count,
              numbers.allSatisfy({ (0...999).contains($0) }) else { return nil }
        return OperatingSystemVersion(majorVersion: numbers[0], minorVersion: numbers[1],
                                      patchVersion: numbers.count == 3 ? numbers[2] : 0)
    }

    func prepare(_ release: CoveRelease) async throws -> URL {
        let image = try await GitHubUpdates.download(release, publicKey: key)
        try Task.checkCancellation()
        return try stageVerifiedImage(image, version: release.version)
    }

    func stageVerifiedImage(_ image: Data, version: CoveVersion) throws -> URL {
        let files = FileManager.default
        let directory = try files.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                     appropriateFor: installed, create: true)
        let dmg = directory.appending(path: "Cove.dmg")
        let volume = directory.appending(path: "volume")
        let staged = directory.appending(path: "Cove.app")
        var mounted = false
        var ready = false
        defer {
            if mounted {
                if (try? run("/usr/bin/hdiutil", ["detach", "-quiet", volume.path])) != nil { mounted = false }
            }
            if !ready && !mounted { try? files.removeItem(at: directory) }
        }
        try image.write(to: dmg, options: .withoutOverwriting)
        try files.createDirectory(at: volume, withIntermediateDirectories: false)
        try run("/usr/bin/hdiutil", ["attach", "-quiet", "-readonly", "-nobrowse", "-noautoopen",
                                     "-mountpoint", volume.path, dmg.path])
        mounted = true
        try files.copyItem(at: volume.appending(path: "Cove.app"), to: staged)
        try run("/usr/bin/hdiutil", ["detach", "-quiet", volume.path])
        mounted = false
        try files.removeItem(at: dmg)
        try validate(staged, version: version)
        try Task.checkCancellation()
        ready = true
        return staged
    }

    static func discard(_ staged: URL) {
        try? FileManager.default.removeItem(at: staged)
        // rmdir only removes empty directories.
        _ = rmdir(staged.deletingLastPathComponent().path)
    }

    // Never delete the original if rolling back the exchange itself fails.
    @MainActor func replace(_ staged: URL, launch: (URL) async throws -> Void) async throws {
        guard renamex_np(staged.path, installed.path, UInt32(RENAME_SWAP)) == 0 else {
            Self.discard(staged)
            throw UpdateError.install
        }
        do {
            try await launch(installed)
        } catch {
            guard renamex_np(staged.path, installed.path, UInt32(RENAME_SWAP)) == 0 else {
                NSWorkspace.shared.activateFileViewerSelecting([staged])
                throw UpdateError.recovery
            }
            Self.discard(staged)
            throw UpdateError.relaunch
        }
        Self.discard(staged)
    }

    @MainActor static func relaunch(_ url: URL) async throws {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        config.activates = false
        let pid = ProcessInfo.processInfo.processIdentifier
        config.arguments = ["--after-update", String(pid)]
        let app = try await NSWorkspace.shared.openApplication(at: url, configuration: config)
        guard app.processIdentifier != pid, app.bundleIdentifier == Bundle.main.bundleIdentifier,
              app.bundleURL?.standardizedFileURL.path == url.standardizedFileURL.path else { throw UpdateError.relaunch }
        let deadline = ContinuousClock.now + .seconds(15)
        while !app.isFinishedLaunching && !app.isTerminated && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(80))
        }
        guard app.isFinishedLaunching && !app.isTerminated else { throw UpdateError.relaunch }
    }
}
