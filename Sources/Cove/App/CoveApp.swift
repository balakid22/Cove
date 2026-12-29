import SwiftUI

@main @MainActor
final class CoveApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = SettingsStore()
    private let media = MediaCenter()
    private lazy var island = IslandController(settings: settings, media: media) { [weak self] in
        self?.openSettings()
    }
    private var settingsWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private let pin = NSMenuItem(title: "Keep Open", action: #selector(togglePin), keyEquivalent: "p")
    private let dynamicIsland = NSMenuItem(title: "Dynamic Island", action: #selector(toggleIsland), keyEquivalent: "")

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        // Two independently opened copies must not race to write the notebook.
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: {
               !$0.isTerminated && $0.processIdentifier != ProcessInfo.processInfo.processIdentifier
           }) {
            let alert = NSAlert()
            alert.messageText = "Cove is already running"
            alert.informativeText = "Use the wave in the menu bar to quit the running copy, then open this one."
            app.activate(ignoringOtherApps: true)
            alert.runModal()
            return
        }
        let delegate = CoveApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let loginLaunch = RestartCheck.loginEvent(NSAppleEventManager.shared().currentAppleEvent)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "water.waves", accessibilityDescription: "Cove")
        item.button?.toolTip = "Cove"
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(withTitle: "About Cove", action: #selector(about), keyEquivalent: "").target = self
        menu.addItem(.separator())
        pin.target = self
        menu.addItem(pin)
        dynamicIsland.target = self
        menu.addItem(dynamicIsland)
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Cove", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
        if CommandLine.arguments.contains("--use-dynamic-island") {
            settings.values.form = .island
        }
        // Only the explicit setup launch changes registration. Normal starts
        // always respect changes made in System Settings.
        if CommandLine.arguments.contains("--enable-launch-at-login") {
            settings.loginItem.setEnabled(true)
        }
        if CommandLine.arguments.contains("--enable-launch-at-login") ||
            CommandLine.arguments.contains("--check-login-item") {
            let login = settings.loginItem
            login.refresh()
            let result = "Cove login item · \(login.summary)" + (login.error.map { " · " + $0 } ?? "")
            FileHandle.standardOutput.write(Data((result + "\n").utf8))
        }
        island.show()
        if settings.values.isEnabled(.player) { media.start() }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(wake),
            name: NSWorkspace.didWakeNotification, object: nil)
        // Opt-in verification runs as this signed app so permission prompts
        // and checks belong to Cove, never to Terminal or a test runner.
        if CommandLine.arguments.contains("--check-integrations") ||
            CommandLine.arguments.contains("--prepare-restart-check") || RestartCheck.isPending {
            Task { @MainActor in
                let check = ConnectionCheck(island: island, settings: settings, media: media)
                await check.run(loginLaunch: loginLaunch)
            }
        }
    }

    @objc private func wake() {
        island.show()
        if settings.values.isEnabled(.player) { media.resumeAfterWake() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return true
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        island.show()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let book = island.state.productivity.notebook
        book.save()
        var warnings = [String]()
        if book.unsaved { warnings.append("Your latest notebook changes couldn’t be saved.") }
        if island.shelf.hasTemporaryFiles {
            warnings.append("Temporary attachments will be deleted. Drag any you need to Finder first.")
        }
        if island.shelf.sharing { warnings.append("An AirDrop transfer is still in progress.") }
        guard !warnings.isEmpty else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Quit Cove?"
        alert.informativeText = warnings.joined(separator: "\n\n")
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Quit Anyway").hasDestructiveAction = true
        sender.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        media.suspend()
        island.state.productivity.shutdown()
        island.shelf.shutdown()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        pin.state = island.state.pinned ? .on : .off
        dynamicIsland.state = settings.values.form == .island ? .on : .off
    }

    @objc private func toggleIsland() {
        settings.values.form = settings.values.form == .island ? .notch : .island
    }

    @objc private func togglePin() { island.togglePin() }

    @objc private func about() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    @objc private func openSettings() {
        settings.loginItem.refresh()
        if settingsWindow == nil {
            let view = SettingsView(store: settings, state: island.state, media: media,
                                    togglePin: { [weak self] in self?.togglePin() })
            settingsWindow = view.makeWindow()
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
