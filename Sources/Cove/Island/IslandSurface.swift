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
        private var previous: (CGSize, IslandContour)?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            let size = bounds.size
            guard let contour, previous?.0 != size || previous?.1 != contour else { return }
            previous = (size, contour)
            let r = min(contour.radius, size.height / (contour.floating ? 2 : 1), size.width / 2)
            guard r > 0 else { maskImage = nil; return }
            let rect = CGRect(x: 0, y: 0, width: size.width, height: size.height + (contour.floating ? 0 : r))
            maskImage = NSImage(size: size, flipped: false) { _ in
                NSColor.black.setFill()
                NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
                return true
            }
        }
    }
}
