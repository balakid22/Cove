import AppKit

struct IslandLayout {
    let screen: CGRect
    let topInset: CGFloat
    let cutoutWidth: CGFloat

    @MainActor init(display: NSScreen) {
        let gap = display.auxiliaryTopRightArea.flatMap { right in
            display.auxiliaryTopLeftArea.map { right.minX - $0.maxX }
        }
        self.init(screen: display.frame, topInset: display.safeAreaInsets.top,
                  cutoutWidth: gap ?? 0)
    }

    init(screen: CGRect, topInset: CGFloat, cutoutWidth: CGFloat) {
        self.screen = screen
        self.topInset = topInset
        self.cutoutWidth = max(0, cutoutWidth)
    }

    static let playerHeight: CGFloat = 42
    static let detailHeight: CGFloat = 164
    static let idleHeight: CGFloat = 132
    static let shelfHeight: CGFloat = 196
    static let tabHeight: CGFloat = 54

    static func contentHeight(for section: IslandSection, hasTrack: Bool) -> CGFloat {
        switch section {
        case .player: hasTrack ? detailHeight : idleHeight
        case .shelf: shelfHeight
        case .calendar, .notes, .reminders, .clipboard: 267
        }
    }

    func frame(_ prefs: Preferences, progress: Double, hasTrack: Bool = false,
               section: IslandSection = .player, playing: Bool = true) -> CGRect {
        // Leave room on both sides of the cutout for art and transport controls.
        let compactPlayer = hasTrack && playing
        let w = max(prefs.width, cutoutWidth + (compactPlayer ? 316 : 80))
        let h = max(prefs.height, topInset, compactPlayer ? Self.playerHeight : 0)
        let t = max(0, progress)
        let width = min(screen.width, (w + (max(460, w + 18) - w) * t).rounded())
        let header = cutoutWidth > 0 ? h + Self.tabHeight : max(h, Self.tabHeight)
        let detail = Self.contentHeight(for: section, hasTrack: hasTrack)
        let height = min(screen.height, (h + (header - h + detail) * t).rounded())
        return CGRect(x: screen.midX - width / 2, y: screen.maxY - height,
                      width: width, height: height)
    }
}
