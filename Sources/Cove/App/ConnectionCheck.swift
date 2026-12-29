import AppKit
import EventKit

// One launch only. Never log track names, clipboard contents, or calendar data.
// No option accepts a file or recipient.
@MainActor final class ConnectionCheck {
    private let island: IslandController
    private let settings: SettingsStore
    private let media: MediaCenter
    private var restartReport: RestartCheck?

    init(island: IslandController, settings: SettingsStore, media: MediaCenter) {
        self.island = island
        self.settings = settings
        self.media = media
    }

    private func report(_ text: String) {
        restartReport?.append(text)
        FileHandle.standardOutput.write(Data(("Cove check · " + text + "\n").utf8))
    }

    func run(loginLaunch: Bool) async {
        let args = CommandLine.arguments
        if !args.contains("--prepare-restart-check") {
            restartReport = RestartCheck.beginIfRebooted(settings: settings, loginLaunch: loginLaunch)
            if restartReport == nil && !args.contains("--check-integrations") { return }
        }
        report("Island visible \(island.panel.isVisible), trigger \(settings.values.trigger.rawValue)")
        if restartReport != nil {
            report("Clipboard recording enabled · \(island.state.productivity.clipboard.recording)")
            await checkCalendarAccess()
        }
        await localChecks()
        if args.contains("--check-airdrop") { await checkAirDrop() }
        if args.contains("--configure-connections") {
            await configure()
        }
        if args.contains("--enable-live-waveform") {
            await configureWaveform()
        }
        if args.contains("--prepare-restart-check") {
            do {
                try RestartCheck.prepare(settings: settings)
                report("Restart check armed")
            } catch { report("Could not prepare restart check · \(error.localizedDescription)") }
        }
        await verify()
    }

    private func checkCalendarAccess() async {
        let planner = island.state.productivity.planner
        for module in PlannerModule.allCases {
            let type: EKEntityType = module == .calendar ? .event : .reminder
            let allowed = EKEventStore.authorizationStatus(for: type) == .fullAccess
            report("\(module.name) · full access \(allowed)")
            guard allowed, planner.access[module] == .connected,
                  settings.values.isEnabled(module == .calendar ? .calendar : .reminders) else { continue }
            await planner.refresh(module)
            report("\(module.name) · read succeeded \(planner.error[module] == nil && planner.access[module] == .connected)")
        }
    }

    private func localChecks() async {
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appending(path: "CoveCheck-\(UUID())", directoryHint: .isDirectory)
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: false)
            defer { try? manager.removeItem(at: folder) }
            let path = folder.appending(path: "Notebook.json")
            let book = Notebook(file: path)
            book.load()
            book.text = "Cove test"
            _ = book.add("One item")
            if let item = book.items.first { book.toggle(item) }
            book.save()
            let check = Notebook(file: path)
            check.load()
            report("Temporary notebook and checklist · \(check.text == book.text && check.items.first?.completed == true)")
            let board = NSPasteboard.withUniqueName()
            let history = ClipboardHistory(pasteboard: board)
            defer { history.stop(); board.releaseGlobally() }
            history.start()
            board.clearContents()
            board.setString("Cove test", forType: .string)
            history.checkForChange()
            let textOK = history.clips.first?.matches("Cove", filter: .text) == true
            if let icon = NSApp.applicationIconImage?.tiffRepresentation {
                board.clearContents()
                board.setData(icon, forType: .tiff)
                history.checkForChange()
            }
            for _ in 0..<40 where history.clips.first?.preview == nil {
                try? await Task.sleep(for: .milliseconds(50))
            }
            report("Private clipboard · text \(textOK), image \(history.clips.first?.preview != nil)")
            let shelf = FileShelf()
            defer { shelf.shutdown() }
            let file = folder.appending(path: "Cove test.txt")
            try Data("Cove file preview".utf8).write(to: file)
            let added = shelf.add([file])
            let thumbnail = await ShelfThumbnail.make(for: file)
            let outgoing = shelf.dragItems(startingAt: file)
            board.clearContents()
            board.writeObjects(outgoing as [NSURL])
            let drag = ShelfDropView.urls(on: board) == [file]
            shelf.remove(file)
            report("Shelf · add \(added), preview \(thumbnail != nil), drag payload \(drag), original intact \(manager.fileExists(atPath: file.path))")
        } catch { report("Local check could not finish") }
    }

    private func checkAirDrop() async {
        let service = NativeAirDrop()
        let shelf = FileShelf(airDrop: service)
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appending(path: "CoveShareCheck-\(UUID())", directoryHint: .isDirectory)
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: false)
            defer { shelf.shutdown(); try? manager.removeItem(at: folder) }
            let file = folder.appending(path: "Cove AirDrop Test.txt")
            try Data("Cove AirDrop chooser check.".utf8).write(to: file)
            let before = Set(NSApp.windows.map(ObjectIdentifier.init))
            guard shelf.add([file]), shelf.share([file]), shelf.sharing else {
                report("AirDrop unavailable"); return
            }
            report("AirDrop chooser requested · cancel only")
            try? await Task.sleep(for: .seconds(2))
            // Only cancel Cove's own new AirDrop panel. A remote service may
            // own the dialog instead, in which case its user must cancel it.
            if shelf.sharing, let panel = NSApp.windows.first(where: {
                $0.isVisible && !before.contains(ObjectIdentifier($0)) &&
                ($0.title.localizedCaseInsensitiveContains("AirDrop") ||
                 String(describing: type(of: $0)).localizedCaseInsensitiveContains("AirDrop"))
            }) {
                report("Cove AirDrop window visible")
                panel.cancelOperation(nil)
            }
            if shelf.sharing {
                try? await Task.sleep(for: .seconds(1))
                if shelf.sharing { report("Waiting for Cancel in AirDrop") }
            }
            while shelf.sharing && !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
            }
            report("AirDrop · cancelled \(service.cancelled), error \(shelf.notice != nil), retained \(shelf.files == [file])")
        } catch { report("Could not prepare AirDrop sample") }
    }

    private func configure() async {
        let planner = island.state.productivity.planner
        if settings.values.isEnabled(.player) {
            for player in [Player.spotify, .music] {
                // Let the initial, non-prompting connection finish first.
                while media.connections[player] == .connecting {
                    try? await Task.sleep(for: .milliseconds(300))
                }
                if media.connections[player] != .ready {
                    report("Requesting \(player.name) Automation")
                    media.connect(player)
                }
                while media.connections[player] == .connecting {
                    try? await Task.sleep(for: .milliseconds(300))
                }
                report("\(player.name) · \(media.connections[player]?.rawValue ?? "Off")")
            }
        }
        for module in PlannerModule.allCases where settings.values.isEnabled(module == .calendar ? .calendar : .reminders) {
            // A previous build's saved preference can outlive its permission.
            // Only the explicit setup run can request access after an update.
            report("Checking \(module.name)")
            await planner.connect(module)
            report("\(module.name) · \(String(describing: planner.access[module] ?? .off)), query error \(planner.error[module] != nil)")
        }
    }

    private func configureWaveform() async {
        guard settings.values.isEnabled(.player) else { return }
        report("Enabling live waveform · System Audio Recording")
        settings.values.showWaveform = true
        // If no track is playing yet, trigger consent once on a connected
        // player. Close this private test tap immediately after the check.
        guard media.waveform.source == nil else { return }
        let candidates = media.preferred.map { [$0] } ?? [Player.spotify, .music]
        for player in candidates where media.connections[player] == .ready {
            guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: player.rawValue)
                .first(where: { !$0.isTerminated }) else { continue }
            let probe = AudioSampler()
            let ready = await probe.replace(AudioSource(player: player, pid: app.processIdentifier), revision: 1)
            _ = await probe.replace(nil, revision: 2)
            report("Private audio tap started \(ready) · signal checked separately")
            break
        }
    }

    private func verify() async {
        var last = ""
        var playing = Set<Player>()
        var signal = Set<Player>()
        var covers = Set<Player>()
        // Bound the check. The app continues normally after this task ends.
        for _ in 0..<600 {
            for player in Player.allCases where media.isPlaying(player) && playing.insert(player).inserted {
                report("\(player.name) playback observed")
            }
            if let player = media.waveform.source?.player, media.waveform.receivedSignal,
               signal.insert(player).inserted { report("\(player.name) live audio levels observed") }
            if let player = media.playback?.track.player, media.artwork != nil,
               covers.insert(player).inserted { report("\(player.name) artwork loaded") }
            let summary = Player.allCases.map { "\($0.name) \(media.connections[$0]?.rawValue ?? "Off")" }
                .joined(separator: ", ")
            if summary != last { report(summary); last = summary }
            if playing.count == 2 && signal.count == 2 && covers.count == 2 { break }
            do { try await Task.sleep(for: .seconds(1)) } catch { break }
        }
        report("Live checks ended")
    }
}
