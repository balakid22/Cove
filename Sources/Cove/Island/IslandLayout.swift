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
    static let islandPlayerHeight: CGFloat = 46
    static let islandPlayerWidth: CGFloat = 322
    static let detailHeight: CGFloat = 164
    static let idleHeight: CGFloat = 132
    static let shelfHeight: CGFloat = 196
    static let tabHeight: CGFloat = 54
    static let noticeHeight: CGFloat = 56

    static func contentHeight(for section: IslandSection, hasTrack: Bool) -> CGFloat {
        switch section {
        case .player: hasTrack ? detailHeight : idleHeight
        case .shelf: shelfHeight
        case .calendar, .notes, .reminders, .clipboard: 267
        }
    }

    func wrapsCutout(_ prefs: Preferences) -> Bool {
        prefs.form == .notch && cutoutWidth > 0
    }

    // A floating island sits entirely below a physical cutout. Only a docked
    // notch needs space on either side of it and a second row for tabs.
    func frame(_ prefs: Preferences, progress: Double, hasTrack: Bool = false,
               section: IslandSection = .player, playerProgress: Double? = nil,
               noticeProgress: Double = 0) -> CGRect {
        let floating = prefs.form == .island
        let gap = floating ? topInset + prefs.topGap : 0
        let baseWidth = floating ? prefs.width : max(prefs.width, cutoutWidth + 80)
        let baseHeight = floating ? prefs.height : max(prefs.height, topInset)
        let playerWidth = floating ? Self.islandPlayerWidth : cutoutWidth + 316
        let playerHeight = floating ? Self.islandPlayerHeight : Self.playerHeight
        let activity = max(0, playerProgress ?? (hasTrack ? 1 : 0))
        let w = baseWidth + max(0, playerWidth - baseWidth) * activity
        let h = baseHeight + max(0, playerHeight - baseHeight) * activity
        let t = max(0, progress)
        let notice = max(0, noticeProgress)
        let width = min(screen.width, (w + (max(460, w + 18) - w) * t + max(0, 352 - w) * notice).rounded())
        let header = wrapsCutout(prefs) ? h + Self.tabHeight : max(h, Self.tabHeight)
        let detail = Self.contentHeight(for: section, hasTrack: hasTrack)
        let noticeHeight = Self.noticeHeight + (wrapsCutout(prefs) ? topInset : 0)
        let height = min(max(0, screen.height - gap),
                         (h + (header - h + detail) * t + max(0, noticeHeight - h) * notice).rounded())
        return CGRect(x: screen.midX - width / 2, y: screen.maxY - gap - height,
                      width: width, height: height)
    }
}
