import SwiftUI

enum IslandSection: String, CaseIterable, Codable {
    case player = "Player", shelf = "Shelf", calendar = "Calendar", notes = "Notes"
    case reminders = "Reminders", clipboard = "Clipboard"

    var acceptsText: Bool { self == .notes || self == .reminders || self == .clipboard }

    var icon: String {
        switch self {
        case .player: "music.note"
        case .shelf: "tray.fill"
        case .calendar: "calendar"
        case .notes: "note.text"
        case .reminders: "checklist"
        case .clipboard: "doc.on.clipboard"
        }
    }
}

@Observable @MainActor final class IslandState {
    let productivity: Productivity
    init(productivity: Productivity) {
        self.productivity = productivity
    }

    var pinned = false
    var barHeight: CGFloat = 26
    var expandedWidth: CGFloat = 460
    var playerOpacity = 1.0
    var updateNotice: CoveRelease?
    var noticeOpacity = 0.0
    var expanded = false
    var hasCutout = false
    var section: IslandSection = .player
    var target: ShelfTarget?
    var directAirDrop = false
    var visibleSection: IslandSection { target == nil ? section : .shelf }
    var showingShelf: Bool { visibleSection == .shelf }
    var headerHeight: CGFloat {
        hasCutout ? barHeight + IslandLayout.tabHeight : max(barHeight, IslandLayout.tabHeight)
    }
}

struct IslandView: View {
    let settings: SettingsStore
    let state: IslandState
    let media: MediaCenter
    let shelf: FileShelf
    let showSection: (IslandSection) -> Void
    let finishTyping: () -> Void
    let scrubChanged: (Bool) -> Void
    let activateCompact: () -> Void
    let togglePin: () -> Void
    let openSettings: () -> Void
    let reviewUpdate: () -> Void
    let dismissUpdate: () -> Void

    var body: some View {
        let prefs = settings.values
        let contour = IslandContour(prefs)
        let accent = prefs.accentColor
        // Build the controls outside the size-dependent closure. Resizing
        // only changes the reveal, not each tab's layout proposal.
        let content = expandedContent(prefs, accent: accent)
        let toolbar = header
        GeometryReader { proxy in
            let details = IslandLayout.contentHeight(for: state.visibleSection, hasTrack: media.playback != nil)
            let range = state.headerHeight - state.barHeight + details
            let reveal = min(1, max(0, (proxy.size.height - state.barHeight) / range))
            ZStack(alignment: .top) {
                if let release = state.updateNotice {
                    IslandUpdateNotice(release: release, accent: accent,
                                       review: reviewUpdate, dismiss: dismissUpdate)
                        .frame(height: IslandLayout.noticeHeight)
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
                        .opacity(state.noticeOpacity)
                        .allowsHitTesting(state.noticeOpacity > 0.85)
                } else if reveal < 0.3 {
                    if let playback = media.playback, playback.playing {
                        PlayerView(playback: playback, media: media, accent: accent, compact: true,
                                   activateCompact: activateCompact, scrubChanged: scrubChanged,
                                   showWaveform: prefs.showWaveform,
                                   clickToOpen: prefs.trigger == .click, floating: contour.floating)
                            .frame(height: state.barHeight)
                            .opacity(state.playerOpacity * (1 - reveal / 0.3))
                            .allowsHitTesting(state.playerOpacity > 0.8 && !state.expanded)
                    } else {
                        // No visible controls while idle, even with glass or a populated shelf.
                        Button(action: activateCompact) {
                            Color.clear.contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(prefs.trigger == .click ? "Open Cove" : "Keep Cove open")
                        .frame(height: state.barHeight)
                    }
                }
                // Lay out controls at their final width. Only the clipping
                // boundary and opacity change while the panel grows.
                if state.updateNotice == nil {
                    VStack(spacing: 0) {
                        toolbar
                            .frame(height: state.hasCutout ? state.barHeight : state.headerHeight)
                        if state.hasCutout { tabs.frame(height: IslandLayout.tabHeight) }
                        // Keep just the idle player ready. Never start a
                        // hidden progress clock, editor, or calendar refresh.
                        if reveal > 0 || (state.visibleSection == .player && media.playback?.playing != true) {
                            content
                                .frame(width: state.expandedWidth, height: details)
                                .opacity(max(0, (reveal - 0.55) / 0.45))
                        }
                    }
                    .frame(width: state.expandedWidth)
                    .scaleEffect(min(1, proxy.size.width / state.expandedWidth), anchor: .top)
                    // A visual scale doesn't change layout. Keep the preloaded
                    // toolbar from widening the compact player's proposal.
                    .frame(width: proxy.size.width)
                    .opacity(min(1, max(0, (reveal - 0.3) / 0.5)))
                    .allowsHitTesting(state.expanded && reveal > 0.8)
                    .accessibilityHidden(!state.expanded)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            .background {
                if state.updateNotice != nil {
                    IslandSurface(preferences: prefs)
                } else if state.expanded || reveal > 0 || media.playback?.playing == true {
                    let player = media.playback?.playing == true ? state.playerOpacity : 0
                    IslandSurface(preferences: prefs)
                        .overlay(.black.opacity(1 - max(player, min(1, reveal * 2))))
                } else {
                    Color.black
                }
            }
        }
        .clipShape(contour.shape)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder private func expandedContent(_ prefs: Preferences, accent: Color) -> some View {
        switch state.visibleSection {
        case .shelf:
            ShelfView(shelf: shelf, accent: accent, target: state.target,
                      directAirDrop: state.directAirDrop)
        case .player:
            if let playback = media.playback {
                PlayerView(playback: playback, media: media, accent: accent, compact: false,
                           activateCompact: activateCompact, scrubChanged: scrubChanged,
                           showWaveform: prefs.showWaveform)
            } else {
                PlayerLauncher(media: media, accent: accent)
            }
        case .calendar:
            CalendarView(planner: state.productivity.planner, accent: accent)
        case .notes:
            NotesView(book: state.productivity.notebook, accent: accent, done: finishTyping)
        case .reminders:
            RemindersView(planner: state.productivity.planner, book: state.productivity.notebook,
                          accent: accent, done: finishTyping)
        case .clipboard:
            ClipboardView(history: state.productivity.clipboard, accent: accent, done: finishTyping)
        }
    }

    private var header: some View {
        let action = state.pinned ? "Unpin Cove" : "Keep Cove open"
        return HStack(spacing: 0) {
            Button(action: togglePin) {
                Image(systemName: state.pinned ? "pin.fill" : "pin")
                    .foregroundStyle(settings.values.accentColor)
                    .frame(width: 32, height: state.barHeight)
                    .contentShape(Rectangle())
            }
            .help(action)
            .accessibilityLabel(action)
            Spacer(minLength: 0)
            if !state.hasCutout {
                tabs
                Spacer(minLength: 0)
            }
            Button(action: openSettings) {
                Image(systemName: "gearshape.fill")
                    .foregroundStyle(.white.opacity(0.72))
                    .frame(width: 32, height: state.barHeight)
                    .contentShape(Rectangle())
            }
            .help("Cove Settings")
            .accessibilityLabel("Cove Settings")
        }
        .font(.system(size: 13, weight: .medium))
        .buttonStyle(.plain)
        .padding(.horizontal, 5)
    }

    private var tabs: some View {
        HStack(spacing: 2) {
            ForEach(settings.values.visibleSections, id: \.self) { section in
                sectionButton(section)
            }
        }
        .buttonStyle(.plain)
        .disabled(shelf.busy || state.target != nil)
    }

    private func sectionButton(_ section: IslandSection) -> some View {
        let selected = state.visibleSection == section
        let accent = settings.values.accentColor
        let label = section == .shelf && !shelf.files.isEmpty ? "Shelf \(shelf.files.count)" : section.rawValue
        return Button { showSection(section) } label: {
            VStack(spacing: 3) {
                Image(systemName: section.icon).font(.system(size: 14, weight: .medium)).frame(height: 17)
                Text(label).font(.system(size: 10, weight: .medium)).lineLimit(1)
            }
            .frame(width: 60, height: 41)
            .foregroundStyle(selected ? accent : .white.opacity(0.68))
            .background(selected ? accent.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct IslandUpdateNotice: View {
    let release: CoveRelease
    let accent: Color
    let review: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Button(action: review) {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 26, weight: .medium)).foregroundStyle(accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Cove \(release.version.description)").font(.headline)
                        Text(release.beta ? "Public beta available" : "Update available")
                            .font(.system(size: 12)).foregroundStyle(.white.opacity(0.72))
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    Text("View").font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(accent).padding(.horizontal, 13).padding(.vertical, 6)
                        .background(accent.opacity(0.15), in: Capsule())
                }
                .contentShape(Rectangle())
            }
            .accessibilityHint("Open Updates in Cove Settings")
            Button(action: dismiss) {
                Image(systemName: "xmark").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 30, height: 32).contentShape(Rectangle())
            }
            .accessibilityLabel("Dismiss update notice")
            .help("Dismiss")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(.leading, 16).padding(.trailing, 10)
    }
}

private struct PlayerLauncher: View {
    let media: MediaCenter
    let accent: Color

    var body: some View {
        VStack(spacing: 7) {
            Text(media.enabled.isEmpty ? "Connect a player" : "Nothing playing")
                .font(.system(size: 18, weight: .semibold))
            Text(media.preferred.map { "Following \($0.name) · Change in Settings" }
                 ?? (media.enabled.isEmpty ? "Allow Automation to see and control playback."
                                           : "Choose a player and start a track."))
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.65))
            HStack(spacing: 10) {
                ForEach(Player.allCases) { player in
                    let status = media.connections[player] ?? .off
                    Button {
                        if status == .ready {
                            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.rawValue) {
                                NSWorkspace.shared.open(url)
                            }
                            if media.preferred != nil { media.preferred = player }
                        } else { media.connect(player) }
                    } label: {
                        VStack(spacing: 3) {
                            Text(player.name).font(.headline)
                            Text(status == .ready ? "Open" : status.rawValue)
                                .font(.caption).foregroundStyle(accent)
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                        .contentShape(Rectangle())
                    }
                    .disabled(status == .connecting)
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 5)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 12)
        .foregroundStyle(.white)
    }
}
