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

@Test func layoutEndpointsStayStableDuringTransitions() {
    for cutout: CGFloat in [0, 194] {
        let layout = IslandLayout(screen: CGRect(x: 0, y: 0, width: 1512, height: 982),
                                  topInset: cutout == 0 ? 0 : 37, cutoutWidth: cutout)
        var prefs = Preferences()
        for floating in [false, true] {
            prefs.form = floating ? .island : .notch
            for activity in [0.0, 0.33, 0.8, 1.0, 1.12] {
                let metrics = layout.metrics(prefs, progress: 0.45, hasTrack: true, section: .calendar,
                                             playerProgress: activity, noticeProgress: 0.2)
                #expect(metrics.barHeight == layout.frame(prefs, progress: 0, playerProgress: activity).height)
                #expect(metrics.expandedWidth == layout.frame(prefs, progress: 1, playerProgress: activity).width)
                #expect(metrics.hasCutout == (!floating && cutout > 0))
            }
        }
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

@Test func floatingIslandClearsCutoutsAndKeepsItsAnchor() {
    let screen = CGRect(x: -1640, y: 216, width: 1640, height: 960)
    for inset: CGFloat in [0, 37] {
        let layout = IslandLayout(screen: screen, topInset: inset, cutoutWidth: inset > 0 ? 194 : 0)
        var prefs = Preferences()
        prefs.form = .island
        prefs.topGap = 17
        #expect(!layout.wrapsCutout(prefs))
        #expect(layout.frame(prefs, progress: 0).size == CGSize(width: 156, height: 26))
        #expect(layout.frame(prefs, progress: 0, hasTrack: true).size == CGSize(width: 322, height: 46))
        for section in IslandSection.allCases {
            for activity in [0.0, 0.5, 1.0] {
                for expansion in [-0.06, 0, 0.5, 1, 1.12] {
                    let frame = layout.frame(prefs, progress: expansion, hasTrack: true,
                                             section: section, playerProgress: activity)
                    #expect(frame.maxY == screen.maxY - inset - 17)
                    #expect(frame.midX == screen.midX && screen.contains(frame))
                    if expansion == 1 {
                        let detail = IslandLayout.contentHeight(for: section, hasTrack: true)
                        #expect(frame.height == IslandLayout.tabHeight + detail && frame.width == 460)
                    }
                }
            }
        }
        prefs.form = .notch
        #expect(layout.frame(prefs, progress: 0).maxY == screen.maxY)
        #expect(layout.wrapsCutout(prefs) == (inset > 0))
    }
}
