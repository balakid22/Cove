import SwiftUI

struct IslandSurface: View {
    let preferences: Preferences
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if preferences.surface == .glass && !reduceTransparency {
            let shape = UnevenRoundedRectangle(bottomLeadingRadius: preferences.radius,
                                                bottomTrailingRadius: preferences.radius)
            BehindWindowBlur(radius: preferences.radius)
                .overlay(.black.opacity(preferences.glassShade))
                .overlay(shape.strokeBorder(.white.opacity(0.16), lineWidth: 1))
                .allowsHitTesting(false)
        } else {
            Color.black
        }
    }
}

struct BehindWindowBlur: NSViewRepresentable {
    let radius: CGFloat

    func makeNSView(context: Context) -> Blur {
        let view = Blur()
        view.blendingMode = .behindWindow
        view.material = .hudWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ view: Blur, context: Context) {
        if view.radius != radius {
            view.radius = radius
            view.needsLayout = true
        }
    }

    // The backdrop is composited by AppKit. Its blur needs the same bottom
    // corners as the foreground even on systems that ignore SwiftUI's clip.
    final class Blur: NSVisualEffectView {
        var radius: CGFloat = 0
        private var previous: (CGSize, CGFloat)?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            let size = bounds.size
            let r = min(radius, size.height, size.width / 2)
            guard previous?.0 != size || previous?.1 != r else { return }
            previous = (size, r)
            guard r > 0 else { maskImage = nil; return }
            let rect = CGRect(x: 0, y: 0, width: size.width, height: size.height + r)
            maskImage = NSImage(size: size, flipped: false) { _ in
                NSColor.black.setFill()
                NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
                return true
            }
        }
    }
}
