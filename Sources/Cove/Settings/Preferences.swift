import SwiftUI

struct Preferences: Codable, Equatable {
    enum Trigger: String, Codable, CaseIterable {
        case hover = "Hover", click = "Click", trackpad = "Trackpad"
    }

    enum Surface: String, Codable, CaseIterable {
        case black = "Black", glass = "Glass"
    }

    enum Form: String, Codable, CaseIterable {
        case notch = "Notch", island = "Dynamic Island"
    }

    enum Accent: String, Codable, CaseIterable {
        case mint, sky, lilac, peach

        var color: Color {
            switch self {
            case .mint: Color(red: 0.37, green: 0.94, blue: 0.78)
            case .sky: Color(red: 0.40, green: 0.78, blue: 1)
            case .lilac: Color(red: 0.76, green: 0.66, blue: 1)
            case .peach: Color(red: 1, green: 0.68, blue: 0.48)
            }
        }
    }

    var trigger = Trigger.hover
    var hoverDelay = 250.0 // milliseconds
    var closeDelay = 160.0
    var swipeDistance = 28.0
    var reverseSwipe = false
    var hideInFullscreen = false
    var duration = 0.38
    var bounce = 0.20
    var form = Form.notch
    var topGap = 6.0
    var width = 156.0
    var height = 26.0
    var radius = 16.0
    var surface = Surface.black
    var glassShade = 0.50
    var accent = Accent.mint
    var customRGB: UInt32?
    var showWaveform = false
    var order = IslandSection.allCases
    private(set) var hidden = Set<IslandSection>()

    var chosenColor: Color {
        guard let rgb = customRGB else { return accent.color }
        return Color(.sRGB, red: Double((rgb >> 16) & 255) / 255,
                     green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }

    // Store the original sRGB value. Very dark accents would hide the wave
    // and selected tab, so mix in white in linear light just for rendering.
    var accentColor: Color {
        guard let rgb = customRGB else { return accent.color }
        func linear(_ byte: UInt32) -> Double {
            let c = Double(byte & 255) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let r = linear(rgb >> 16), g = linear(rgb >> 8), b = linear(rgb)
        let luminance = r * 0.2126 + g * 0.7152 + b * 0.0722
        guard luminance < 0.2 else { return chosenColor }
        let white = (0.2 - luminance) / (1 - luminance)
        func adjusted(_ c: Double) -> Double { c + (1 - c) * white }
        return Color(.sRGBLinear, red: adjusted(r), green: adjusted(g), blue: adjusted(b))
    }

    @MainActor mutating func pick(_ color: Color) {
        guard let value = NSColor(color).usingColorSpace(.sRGB) else { return }
        func byte(_ channel: CGFloat) -> UInt32 { UInt32((min(1, max(0, channel)) * 255).rounded()) }
        customRGB = (byte(value.redComponent) << 16) | (byte(value.greenComponent) << 8) | byte(value.blueComponent)
    }

    var visibleSections: [IslandSection] { order.filter(isEnabled) }
    func isEnabled(_ section: IslandSection) -> Bool { !hidden.contains(section) }

    mutating func setEnabled(_ enabled: Bool, for section: IslandSection) {
        if enabled { hidden.remove(section) }
        else if visibleSections.count > 1 { hidden.insert(section) }
    }

    mutating func resetBehavior() {
        let initial = Preferences()
        trigger = initial.trigger
        hoverDelay = initial.hoverDelay
        closeDelay = initial.closeDelay
        swipeDistance = initial.swipeDistance
        reverseSwipe = initial.reverseSwipe
        hideInFullscreen = initial.hideInFullscreen
        duration = initial.duration
        bounce = initial.bounce
    }

    mutating func resetAppearance() {
        let initial = Preferences()
        form = initial.form
        topGap = initial.topGap
        width = initial.width
        height = initial.height
        radius = initial.radius
        surface = initial.surface
        glassShade = initial.glassShade
        accent = initial.accent
        customRGB = nil
    }

    init() {}

    // Keep existing v1 settings. Decode independently so unknown tabs or a new
    // enum value cannot discard unrelated appearance and timing choices.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func number(_ key: CodingKeys, _ fallback: Double, _ limits: ClosedRange<Double>) -> Double {
            guard let n = try? values.decode(Double.self, forKey: key), n.isFinite else { return fallback }
            return min(max(n, limits.lowerBound), limits.upperBound)
        }
        trigger = (try? values.decode(Trigger.self, forKey: .trigger)) ?? trigger
        hoverDelay = number(.hoverDelay, hoverDelay, 0...1200)
        closeDelay = number(.closeDelay, closeDelay, 0...1500)
        swipeDistance = number(.swipeDistance, swipeDistance, 8...80)
        reverseSwipe = (try? values.decode(Bool.self, forKey: .reverseSwipe)) ?? reverseSwipe
        hideInFullscreen = (try? values.decode(Bool.self, forKey: .hideInFullscreen)) ?? hideInFullscreen
        duration = number(.duration, duration, 0.18...0.85)
        bounce = number(.bounce, bounce, 0...0.4)
        form = (try? values.decode(Form.self, forKey: .form)) ?? form
        topGap = number(.topGap, topGap, 3...40)
        width = number(.width, width, 100...340)
        height = number(.height, height, 22...48)
        radius = number(.radius, radius, 0...24)
        surface = (try? values.decode(Surface.self, forKey: .surface)) ?? surface
        glassShade = number(.glassShade, glassShade, 0.2...0.85)
        accent = (try? values.decode(Accent.self, forKey: .accent)) ?? accent
        showWaveform = (try? values.decode(Bool.self, forKey: .showWaveform)) ?? false
        if let rgb = try? values.decode(UInt32.self, forKey: .customRGB), rgb <= 0xFFFFFF { customRGB = rgb }
        func modules(_ key: CodingKeys) -> [IslandSection] {
            let strings = (try? values.decode([String].self, forKey: key)) ?? []
            return strings.compactMap(IslandSection.init(rawValue:))
        }
        var seen = Set<IslandSection>()
        order = (modules(.order) + IslandSection.allCases).filter { seen.insert($0).inserted }
        hidden = Set(modules(.hidden))
        if visibleSections.isEmpty, let first = order.first { hidden.remove(first) }
    }
}

@MainActor
@Observable final class SettingsStore {
    private static let key = "island.preferences.v1"
    let loginItem: LoginItem
    let updates: UpdateCenter
    var selectedPage = SettingsPage.general
    private let defaults: UserDefaults
    @ObservationIgnored var onChange: ((Preferences) -> Void)?
    var values: Preferences {
        didSet {
            guard oldValue != values else { return }
            defaults.set(try? JSONEncoder().encode(values), forKey: Self.key)
            onChange?(oldValue)
        }
    }

    init(defaults: UserDefaults = .standard, loginItem: LoginItem = LoginItem(), updates: UpdateCenter? = nil) {
        self.loginItem = loginItem
        self.updates = updates ?? UpdateCenter(defaults: defaults)
        self.defaults = defaults
        let saved = defaults.data(forKey: Self.key)
        values = saved.flatMap {
            try? JSONDecoder().decode(Preferences.self, from: $0)
        } ?? Preferences()
        // Drop only the retired overlay settings, preserving all other keys.
        if let saved, var object = try? JSONSerialization.jsonObject(with: saved) as? [String: Any],
           object.removeValue(forKey: "hud") != nil,
           let cleaned = try? JSONSerialization.data(withJSONObject: object, options: .sortedKeys) {
            defaults.set(cleaned, forKey: Self.key)
        }
    }
}
