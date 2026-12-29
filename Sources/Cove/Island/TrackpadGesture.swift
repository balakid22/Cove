import AppKit

// Accumulate one physical, vertical gesture, independent of Natural Scrolling.
// Ignore the inertial tail and don't let the same stroke reverse an expansion.
struct TrackpadGesture {
    private var total = CGPoint.zero
    private var fired = false
    private var last = -Double.infinity

    mutating func read(x: CGFloat, y: CGFloat, inverted: Bool, phase: NSEvent.Phase,
                       momentum: NSEvent.Phase, timestamp: TimeInterval,
                       preferences: Preferences) -> Bool? {
        guard momentum.isEmpty else { return nil }
        if phase.contains(.began) || timestamp - last > 0.25 { self = TrackpadGesture() }
        last = timestamp
        if !phase.intersection([.cancelled, .ended, .mayBegin]).isEmpty {
            self = TrackpadGesture()
            return nil
        }
        guard !fired else { return nil }
        total.x += x
        total.y += inverted ? y : -y
        guard max(abs(total.x), abs(total.y)) >= preferences.swipeDistance else { return nil }
        fired = true
        guard abs(total.y) > abs(total.x) else { return nil }
        return (total.y > 0) != preferences.reverseSwipe
    }
}
