import AppKit
import Observation

@Observable @MainActor final class UpdateCenter {
    enum Phase: Equatable {
        case idle, checking, current, available(CoveRelease), downloading, installing, failed(String)
    }

    private let defaults: UserDefaults
    let installed: CoveVersion?
    private(set) var phase = Phase.idle
    private(set) var lastCheck: Date?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var didCheckAtLaunch = false
    @ObservationIgnored private var checkingAtLaunch = false
    @ObservationIgnored var launchNotice: ((CoveRelease?) -> Void)?
    @ObservationIgnored var beforeRestart: (() throws -> Void)?
    @ObservationIgnored var restartFailed: (() -> Void)?
    @ObservationIgnored private(set) var handingOff = false
    var checkOnLaunch: Bool {
        didSet {
            defaults.set(checkOnLaunch, forKey: "updates.checkOnLaunch")
            if !checkOnLaunch {
                if checkingAtLaunch { cancel() }
                launchNotice?(nil)
            }
        }
    }
    var includeBetas: Bool {
        didSet {
            defaults.set(includeBetas, forKey: "updates.includeBetas")
            if !working {
                phase = .idle
                launchNotice?(nil)
            }
        }
    }

    init(defaults: UserDefaults, version: String? = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) {
        self.defaults = defaults
        installed = version.flatMap(CoveVersion.init)
        checkOnLaunch = defaults.object(forKey: "updates.checkOnLaunch") as? Bool ?? true
        includeBetas = defaults.object(forKey: "updates.includeBetas") as? Bool ?? true
        lastCheck = defaults.object(forKey: "updates.lastCheck") as? Date
    }

    var working: Bool { phase == .checking || phase == .downloading || phase == .installing }

    typealias Fetch = @Sendable (CoveVersion, Bool) async throws -> CoveRelease?

    func checkAtLaunch(using fetch: @escaping Fetch = GitHubUpdates.check) {
        guard checkOnLaunch, !didCheckAtLaunch, !working, installed != nil else { return }
        didCheckAtLaunch = true
        startCheck(automatic: true, fetch: fetch)
    }

    func check(using fetch: @escaping Fetch = GitHubUpdates.check) {
        startCheck(automatic: false, fetch: fetch)
    }

    private func startCheck(automatic: Bool, fetch: @escaping Fetch) {
        guard !working else { return }
        guard let installed else { phase = .failed("Open the packaged Cove app to check for updates."); return }
        if !automatic { launchNotice?(nil) }
        checkingAtLaunch = automatic
        let betas = includeBetas
        phase = .checking
        task = Task {
            do {
                try Task.checkCancellation()
                let next = try await fetch(installed, betas)
                try Task.checkCancellation()
                checkingAtLaunch = false
                lastCheck = .now
                defaults.set(lastCheck, forKey: "updates.lastCheck")
                phase = next.map(Phase.available) ?? .current
                if automatic, checkOnLaunch, let next { launchNotice?(next) }
            } catch { handle(error) }
        }
    }

    func cancel() {
        guard phase == .checking || phase == .downloading else { return }
        task?.cancel()
        task = nil
        checkingAtLaunch = false
        phase = .idle
    }

    private func handle(_ error: Error) {
        guard !Task.isCancelled else { return }
        checkingAtLaunch = false
        if let error = error as? UpdateError { phase = .failed(error.rawValue) }
        else if error is URLError { phase = .failed(UpdateError.download.rawValue) }
        else { phase = .failed(UpdateError.install.rawValue) }
    }

    func install() {
        guard case let .available(release) = phase, let installed, release.version > installed,
              release.imageSize != nil, let beforeRestart else { return }
        launchNotice?(nil)
        phase = .downloading
        task = Task {
            do {
                let installer = try UpdateInstaller.current()
                let staged = try await installer.prepare(release)
                do {
                    try Task.checkCancellation()
                    try beforeRestart()
                } catch {
                    UpdateInstaller.discard(staged)
                    throw error
                }
                phase = .installing
                try await installer.replace(staged, launch: UpdateInstaller.relaunch)
                handingOff = true
                NSApp.terminate(nil)
            } catch {
                if phase == .installing { restartFailed?() }
                handle(error)
            }
        }
    }
}
