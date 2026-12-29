import SwiftUI

enum SettingsPage: String, CaseIterable {
    case general = "Behavior", appearance = "Appearance", modules = "Modules"
    case players = "Mini Player", productivity = "Productivity"
    case updates = "Updates"

    var icon: String {
        switch self {
        case .general: "cursorarrow.motionlines"
        case .appearance: "paintpalette"
        case .modules: "square.grid.2x2"
        case .players: "music.note"
        case .productivity: "checklist"
        case .updates: "arrow.triangle.2.circlepath"
        }
    }
}

struct SettingsView: View {
    @Bindable var store: SettingsStore
    let state: IslandState
    @Bindable var media: MediaCenter
    let togglePin: () -> Void
    init(store: SettingsStore, state: IslandState, media: MediaCenter,
         togglePin: @escaping () -> Void, page: SettingsPage? = nil) {
        self.store = store
        self.state = state
        self.media = media
        self.togglePin = togglePin
        if let page { store.selectedPage = page }
    }

    func makeWindow() -> NSWindow {
        let host = NSHostingController(rootView: self)
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(host.view.fittingSize)
        window.title = "Cove Settings"
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace]
        window.center()
        return window
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 9) {
                    Image(systemName: "water.waves")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(store.values.accentColor)
                        .frame(width: 35, height: 35)
                        .background(.black.gradient, in: RoundedRectangle(cornerRadius: 10))
                    Text("Cove").font(.system(size: 20, weight: .semibold))
                }
                .padding(.leading, 7)
                .padding(.vertical, 16)
                ForEach(SettingsPage.allCases, id: \.self) { item in
                    if item == .players {
                        Text("Connections").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            .padding(.leading, 10).padding(.top, 22).padding(.bottom, 3)
                    }
                    if item == .updates { Divider().padding(.vertical, 12).padding(.horizontal, 9) }
                    tab(item)
                }
                Spacer()
                if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                   Bundle.main.bundleIdentifier == "local.cove.island" {
                    Text("Cove \(version)").font(.caption).foregroundStyle(.secondary)
                        .padding(.leading, 10).padding(.bottom, 5)
                }
            }
            .padding(12)
            .frame(width: 176)
            .background(.quaternary.opacity(0.5))
            Divider()
            VStack(spacing: 0) {
                HStack {
                    Text(store.selectedPage.rawValue).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    switch store.selectedPage {
                    case .general: Button("Reset Behavior") { store.values.resetBehavior() }
                    case .appearance: Button("Reset Appearance") { store.values.resetAppearance() }
                    case .modules: Button("Reset Order") { store.values.order = IslandSection.allCases }
                    case .players, .productivity, .updates: EmptyView()
                    }
                }
                .controlSize(.small)
                .padding(.horizontal, 21)
                .frame(height: 56)
                Divider()
                switch store.selectedPage {
                case .general: BehaviorSettings(store: store, state: state, togglePin: togglePin)
                case .appearance: AppearanceSettings(store: store)
                case .modules: ModuleSettings(store: store)
                case .players: playerSettings
                case .productivity: productivitySettings
                case .updates: UpdatesView(updates: store.updates)
                }
            }
        }
        .frame(width: 704, height: 616)
        .disabled(store.updates.phase == .installing)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func tab(_ tab: SettingsPage) -> some View {
        let selected = store.selectedPage == tab
        return Button {
            store.selectedPage = tab
        } label: {
            HStack(spacing: 8) {
                Image(systemName: tab.icon)
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 20)
                    .foregroundStyle(selected ? Color.accentColor : .secondary)
                Text(tab.rawValue).fontWeight(selected ? .semibold : .regular)
                Spacer()
            }
            .padding(.leading, 9)
            .frame(height: 32)
            .background(selected ? Color.accentColor.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
    private var productivitySettings: some View {
        let planner = state.productivity.planner
        let clipboard = state.productivity.clipboard
        return Form {
            Section {
                ForEach(PlannerModule.allCases, id: \.self) { module in
                    let status = planner.access[module]
                    let enabled = store.values.isEnabled(module == .calendar ? .calendar : .reminders)
                    HStack {
                        Label(module.name, systemImage: module.symbol)
                        Spacer()
                        if !enabled { Text("Module off").foregroundStyle(.secondary) }
                        if status == .connected {
                            Button("Disconnect") { planner.disconnect(module) }
                                .disabled(planner.saving)
                        } else {
                            Button(status == .denied ? "Permissions…" : status == .requesting
                                   ? "Connecting…" : "Connect") {
                                Task { await planner.connect(module) }
                            }.disabled(!enabled || status == .requesting)
                        }
                    }
                    if let problem = planner.error[module] {
                        Text(problem).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Apple apps")
            } footer: {
                Text("Calendar is read-only in Cove. Connect Reminders to add and complete items in Apple Reminders. You can revoke access in System Settings → Privacy & Security.")
            }
            Section {
                HStack {
                    Text(!store.values.isEnabled(.clipboard) ? "Module off" :
                         clipboard.recording ? "Recording" : clipboard.started ? "Paused" : "Off")
                    Spacer()
                    if clipboard.started {
                        Button("Stop and Clear") { clipboard.stop() }
                    }
                    Button(clipboard.recording ? "Pause" : clipboard.started ? "Resume" : "Start for this session") {
                        if clipboard.recording { clipboard.pause() } else { clipboard.start() }
                    }
                    .disabled(!store.values.isEnabled(.clipboard))
                }
                if let message = clipboard.feedback { Text(message).foregroundStyle(.secondary) }
            } header: {
                Label("Clipboard history", systemImage: "doc.on.clipboard")
            } footer: {
                Text("Up to 40 items and 32 MB of copied content stay in memory until you quit. Text in images is recognized on this Mac. Cove skips marked private items. Pause before copying sensitive information.")
            }
            Section {
                Text("Quick notes and the On My Mac checklist save locally. Disconnecting Apple apps leaves both intact.")
            } header: {
                Label("Local storage", systemImage: "internaldrive")
            }
        }
        .formStyle(.grouped)
    }

    private var playerSettings: some View {
        Form {
            if !store.values.isEnabled(.player) {
                Section {
                    Text("Player is off. Enable it in Modules to resume your connections.")
                    Button("Show Modules") { store.selectedPage = .modules }
                }
            }
            Section {
                ForEach(Player.allCases) { player in
                    let status = media.connections[player] ?? .off
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(player.name).font(.headline)
                            Text(!store.values.isEnabled(.player) && media.enabled.contains(player)
                                 ? "Paused" : status == .off ? "Disconnected" : status.rawValue)
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if status != .ready {
                            Button(status == .denied ? "Permissions…" : status.rawValue) {
                                media.connect(player)
                            }
                            .disabled(status == .connecting || !store.values.isEnabled(.player))
                        }
                        if media.enabled.contains(player) {
                            Button("Disconnect") { media.disconnect(player) }
                        }
                    }
                }
            } header: {
                Label("Desktop players", systemImage: "music.note")
            } footer: {
                Text("Connect opens the desktop app and requests Automation access. You can change access in System Settings → Privacy & Security → Automation.")
            }
            Section {
                Picker("Follow", selection: $media.preferred) {
                    Text("Automatic").tag(nil as Player?)
                    ForEach(Player.allCases.filter { media.enabled.contains($0) }) { player in
                        Text(player.name).tag(Optional(player))
                    }
                }
                .pickerStyle(.radioGroup)
            } footer: {
                Text("Automatic follows the last player to start playback. Choose a single player to keep Cove on that source.")
            }
            Section {
                if #available(macOS 14.2, *) {
                    Toggle("Show waveform while playing", isOn: $store.values.showWaveform)
                    if store.values.showWaveform {
                        HStack {
                            Text(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                                 ? "Hidden by Reduce Motion" : media.waveform.status)
                                .font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            if let source = media.waveform.source {
                                Button("Retry") { media.waveform.follow(source, restart: true) }
                            }
                        }
                    }
                } else {
                    Text("Live waveform requires macOS 14.2 or later.")
                }
            } header: {
                Text("Playback")
            } footer: {
                Text("Allow System Audio Recording to see bass, mids and treble from the selected player. Cove uses no microphone and saves no audio. Some protected tracks may be silent.")
            }
        }
        .formStyle(.grouped)
    }

}
