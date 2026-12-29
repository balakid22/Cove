import Foundation
import Testing
@testable import Cove

@Test func topCenterIsFixedDuringSpring() {
    let screen = CGRect(x: -1440, y: 85, width: 1440, height: 900)
    let layout = IslandLayout(screen: screen, topInset: 0, cutoutWidth: 0)
    for t in [-0.03, 0, 0.3, 1, 1.05] {
        let frame = layout.frame(Preferences(), progress: t)
        #expect(frame.midX == screen.midX)
        #expect(frame.maxY == screen.maxY)
        #expect(frame.height >= 26)
        #expect(screen.contains(frame))
    }
}

@Test func hardwareClearance() {
    let layout = IslandLayout(screen: CGRect(x: 0, y: 0, width: 1512, height: 982),
                              topInset: 37, cutoutWidth: 192)
    let frame = layout.frame(Preferences(), progress: 0)
    #expect(frame.width == 272)
    #expect(frame.height == 37)
}

@Test func allTabsRemainAnchoredAcrossSizeAndDisplayChanges() {
    for cutout: CGFloat in [0, 192] {
        let screen = CGRect(x: -1280, y: -200, width: 1280, height: 720)
        let layout = IslandLayout(screen: screen, topInset: cutout > 0 ? 37 : 0, cutoutWidth: cutout)
        for section in IslandSection.allCases {
            for track in [false, true] {
                for large in [false, true] {
                    var prefs = Preferences()
                    prefs.width = large ? 340 : 100
                    prefs.height = large ? 48 : 22
                    for progress in [-0.05, 0, 0.2, 0.75, 1, 1.14] {
                        let frame = layout.frame(prefs, progress: progress, hasTrack: track, section: section)
                        #expect(frame.midX == screen.midX && frame.maxY == screen.maxY)
                        #expect(screen.contains(frame))
                        #expect(frame.width >= cutout + (track ? 316 : 80))
                        #expect(frame.height >= prefs.height)
                    }
                }
            }
        }
    }
}

@Test @MainActor func settingsRoundTrip() throws {
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = SettingsStore(defaults: defaults)
    store.values.accent = .peach
    store.values.width = 209
    #expect(SettingsStore(defaults: defaults).values == store.values)
}
