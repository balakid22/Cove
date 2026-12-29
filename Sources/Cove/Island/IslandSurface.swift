import SwiftUI

// A fixed maximum radius becomes a capsule on the compact panel. Taller
// frames retain rounded corners as the panel opens into a card.
struct IslandContour: Equatable {
    let floating: Bool
    let radius: CGFloat

    init(_ prefs: Preferences) {
        floating = prefs.form == .island
        radius = floating ? 24 : prefs.radius
    }

    var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: floating ? radius : 0,
                               bottomLeadingRadius: radius, bottomTrailingRadius: radius,
                               topTrailingRadius: floating ? radius : 0,
                               style: floating ? .circular : .continuous)
    }
}

struct IslandSurface: View {
    let preferences: Preferences
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if preferences.surface == .glass && !reduceTransparency {
            let contour = IslandContour(preferences)
            BehindWindowBlur(contour: contour)
                .overlay(.black.opacity(preferences.glassShade))
                .overlay(contour.shape.strokeBorder(.white.opacity(0.16), lineWidth: 1))
                .allowsHitTesting(false)
        } else {
            Color.black
        }
    }
}

struct BehindWindowBlur: NSViewRepresentable {
    let contour: IslandContour

    func makeNSView(context: Context) -> Blur {
        let view = Blur()
        view.blendingMode = .behindWindow
        view.material = .hudWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ view: Blur, context: Context) {
        if view.contour != contour {
            view.contour = contour
            view.needsLayout = true
        }
    }

    // AppKit composites the blur separately, so it needs its own corner mask.
    final class Blur: NSVisualEffectView {
        var contour: IslandContour?
        private var previous: (CGFloat, Bool)?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            let size = bounds.size
            guard let contour else { return }
            let r = min(contour.radius, size.height / (contour.floating ? 2 : 1), size.width / 2)
            guard previous?.0 != r || previous?.1 != contour.floating else { return }
            previous = (r, contour.floating)
            guard r > 0 else { maskImage = nil; return }
            // Keep the corners at native size and stretch just the center.
            // Most animation frames can reuse the same tiny mask.
            let cap = ceil(r)
            let tile = CGSize(width: cap * 2 + 1, height: cap * 2 + 1)
            let rect = CGRect(x: 0, y: 0, width: tile.width, height: tile.height + (contour.floating ? 0 : cap))
            let image = NSImage(size: tile, flipped: false) { _ in
                NSColor.black.setFill()
                NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
                return true
            }
            image.capInsets = NSEdgeInsets(top: cap, left: cap, bottom: cap, right: cap)
            image.resizingMode = .stretch
            maskImage = image
        }
    }
}
