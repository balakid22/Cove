import AppKit
import Observation

enum Connection: String {
    case off = "Connect"
    case connecting = "Connecting…"
    case ready = "Connected"
    case closed = "Open player"
    case denied = "Allow in Automation"
    case unavailable = "Unavailable"
    case waiting = "Retry"
}

@MainActor @Observable
final class MediaCenter: NSObject {
    let waveform = LiveWaveform()
    @ObservationIgnored private(set) var waveformVisible = false

    func showWaveform(_ visible: Bool) {
        guard waveformVisible != visible else { return }
        waveformVisible = visible
        syncWaveform()
    }

    private func syncWaveform(restart: Bool = false) {
        guard waveformVisible, observing, let playback, playback.playing,
              let client = sources[playback.track.player] as? DesktopPlayer else {
            waveform.follow(nil)
            return
        }
        waveform.follow(AudioSource(player: playback.track.player, pid: client.pid), restart: restart)
    }
    private(set) var playback: Playback?
    private(set) var artwork: CGImage?
    private(set) var connections: [Player: Connection] = [:]
    private(set) var commandError: String?
    private(set) var enabled: Set<Player>
    var preferred: Player? {
        didSet {
            defaults.set(preferred?.rawValue, forKey: "media.preferred")
            select()
        }
    }
    @ObservationIgnored var availabilityChanged: (() -> Void)?
    @ObservationIgnored private var sources: [Player: any PlayerClient] = [:]
    @ObservationIgnored private var samples: [Player: Playback] = [:]
    @ObservationIgnored private var tasks: [Player: Task<Void, Never>] = [:]
    @ObservationIgnored private var artTask: Task<Void, Never>?
    @ObservationIgnored private var errorTask: Task<Void, Never>?
    @ObservationIgnored private var observing = false
    func isPlaying(_ player: Player) -> Bool { samples[player]?.playing == true }
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        enabled = Set((defaults.stringArray(forKey: "media.enabled") ?? []).compactMap(Player.init(rawValue:)))
        preferred = defaults.string(forKey: "media.preferred").flatMap(Player.init(rawValue:))
        super.init()
    }

    func start() {
        guard !observing else { return }
        observing = true
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(self, selector: #selector(lifecycle(_:)), name: name, object: nil)
        }
        for player in enabled { observeIfRunning(player) }
    }

    func suspend() {
        observing = false
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        for player in Player.allCases { stop(player, status: .off) }
        artTask?.cancel()
        errorTask?.cancel()
        commandError = nil
    }

    func resumeAfterWake() {
        guard observing else { return }
        syncWaveform(restart: true)
        for player in enabled where connections[player] != .connecting && connections[player] != .denied {
            observeIfRunning(player)
        }
    }

    @objc private func lifecycle(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              let id = app.bundleIdentifier, let player = Player(rawValue: id),
              enabled.contains(player), connections[player] != .connecting else { return }
        observeIfRunning(player)
    }

    private func running(_ player: Player) -> NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: player.rawValue)
            .first { !$0.isTerminated }
    }

    private func observeIfRunning(_ player: Player) {
        guard let app = running(player) else { stop(player, status: .closed); return }
        attach(player, client: DesktopPlayer(player, pid: app.processIdentifier), requestAccess: false)
    }

    // Only a user-initiated connection may launch an app or request Automation.
    func connect(_ player: Player) {
        guard connections[player] != .connecting else { return }
        if connections[player] == .denied {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                NSWorkspace.shared.open(url)
            }
            connections[player] = .waiting
            return
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.rawValue) else {
            connections[player] = .unavailable
            return
        }
        connections[player] = .connecting
        tasks[player]?.cancel()
        tasks[player] = Task { [weak self] in
            do {
                let app: NSRunningApplication
                if let current = self?.running(player) {
                    app = current
                } else {
                    let config = NSWorkspace.OpenConfiguration()
                    config.activates = false
                    app = try await NSWorkspace.shared.openApplication(at: url, configuration: config)
                }
                guard !Task.isCancelled else { return }
                self?.attach(player, client: DesktopPlayer(player, pid: app.processIdentifier), requestAccess: true)
            } catch {
                if !Task.isCancelled { self?.stop(player, status: .unavailable) }
            }
        }
    }

    func attach(_ player: Player, client: any PlayerClient, requestAccess: Bool) {
        tasks[player]?.cancel()
        connections[player] = .connecting
        sources[player] = client
        tasks[player] = Task { [weak self] in
            do {
                if requestAccess { try await client.authorize() }
                guard !Task.isCancelled, let self else { return }
                if self.enabled.insert(player).inserted { self.persist() }
                self.poll(player, client: client)
            } catch {
                if !Task.isCancelled { self?.failed(player, error) }
            }
        }
    }

    func disconnect(_ player: Player) {
        enabled.remove(player)
        persist()
        if preferred == player { preferred = nil }
        stop(player, status: .off)
    }

    private func persist() {
        defaults.set(enabled.map(\.rawValue), forKey: "media.enabled")
    }

    private func stop(_ player: Player, status: Connection) {
        tasks.removeValue(forKey: player)?.cancel()
        sources[player] = nil
        samples[player] = nil
        connections[player] = status
        select()
    }

    private func failed(_ player: Player, _ error: Error) {
        switch error as? PlayerError {
        case .denied: stop(player, status: .denied)
        case .needsConsent: stop(player, status: .off)
        case .closed: stop(player, status: .closed)
        default: stop(player, status: .waiting)
        }
    }

    // Reschedule after each read. No overlapping polls, and no timer for closed apps.
    private func poll(_ player: Player, client: any PlayerClient, after command: PlaybackCommand? = nil,
                      track: Track? = nil) {
        tasks[player]?.cancel()
        tasks[player] = Task { [weak self] in
            if let command, let track {
                do {
                    try Task.checkCancellation()
                    try await client.send(command, for: track)
                } catch {
                    guard !Task.isCancelled else { return }
                    self?.showError(error as? PlayerError == .changedTrack ? "Track changed" : "Control unavailable")
                }
                try? await Task.sleep(for: .milliseconds(180))
            }
            var failures = 0
            while !Task.isCancelled, self != nil {
                do {
                    let sample = try await client.read()
                    guard !Task.isCancelled else { return }
                    self?.update(player, sample: sample)
                    failures = 0
                    try await Task.sleep(for: sample?.playing == true ? .seconds(2) : .seconds(4))
                } catch {
                    guard !Task.isCancelled else { return }
                    failures += 1
                    if error as? PlayerError == .unresponsive, failures < 3 {
                        try? await Task.sleep(for: .seconds(2))
                    } else {
                        self?.failed(player, error)
                        return
                    }
                }
            }
        }
    }

    private func update(_ player: Player, sample: Playback?) {
        let started = sample?.playing == true && samples[player]?.playing != true
        samples[player] = sample
        if connections[player] != .ready { connections[player] = .ready }
        select(started: started ? player : nil)
    }

    private func select(started: Player? = nil) {
        let old = playback?.track
        let wasPlaying = playback?.playing
        let current = old.flatMap { samples[$0.player] }
        let available = Player.allCases.compactMap { samples[$0] }
        let next: Playback?
        if let preferred {
            next = samples[preferred]
        } else {
            next = started.flatMap { samples[$0] }
                ?? (current?.playing == true ? current : nil)
                ?? available.first(where: \.playing) ?? current ?? available.first
        }
        // A poll from the other player can reselect the exact same sample.
        // Only a new playing timestamp needs to resync the progress clock.
        if old != next?.track || playback?.position != next?.position ||
            wasPlaying != next?.playing || (next?.playing == true && playback?.timestamp != next?.timestamp) {
            playback = next
        }
        syncWaveform()
        if wasPlaying != next?.playing { availabilityChanged?() }
        guard old != next?.track else { return }
        artTask?.cancel()
        artwork = nil
        commandError = nil
        guard let track = next?.track, let client = sources[track.player] else { return }
        artTask = Task { [weak self] in
            // Some players expose a track before its artwork finishes loading.
            for attempt in 0...1 {
                if attempt > 0 { try? await Task.sleep(for: .seconds(3)) }
                guard !Task.isCancelled else { return }
                if let image = await client.cover(for: track) {
                    guard !Task.isCancelled, self?.playback?.track == track else { return }
                    self?.artwork = image
                    break
                }
            }
        }
    }

    func perform(_ command: PlaybackCommand, on track: Track) {
        guard let current = playback, current.track == track, let client = sources[track.player] else { return }
        var outgoing = command
        if case .seek(let seconds) = command {
            guard track.canSeek, seconds.isFinite else { return }
            let value = min(track.duration, max(0, seconds))
            outgoing = .seek(value)
            // Keep selection in sync until the player confirms the new position.
            let pending = Playback(track: track, playing: current.playing, position: value)
            samples[track.player] = pending
            playback = pending
        }
        commandError = nil
        poll(track.player, client: client, after: outgoing, track: track)
    }

    private func showError(_ text: String) {
        commandError = text
        errorTask?.cancel()
        errorTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            self?.commandError = nil
        }
    }
}
