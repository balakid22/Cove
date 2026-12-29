import SwiftUI

struct BehaviorSettings: View {
    @Bindable var store: SettingsStore
    let state: IslandState
    let togglePin: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var instruction: String {
        switch store.values.trigger {
        case .hover: "Hover over Cove or the song title to open. Click either to pin."
        case .click: "Click Cove or the cover to open. Use the pin to keep it open."
        case .trackpad: store.values.reverseSwipe
            ? "Swipe two fingers up over the island to open, down over its header to close."
            : "Swipe two fingers down over the island to open, up over its header to close."
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            IslandPreview(prefs: store.values)
            Form {
                LoginItemSection(item: store.loginItem)
                Section {
                    Picker("Open with", selection: $store.values.trigger) {
                        ForEach(Preferences.Trigger.allCases, id: \.self) { Text($0.rawValue) }
                    }.pickerStyle(.segmented)
                    switch store.values.trigger {
                    case .hover:
                        SettingSlider("Hover delay", $store.values.hoverDelay, 0...1200, 50, " ms")
                    case .click:
                        EmptyView()
                    case .trackpad:
                        SettingSlider("Swipe distance", $store.values.swipeDistance, 8...80, 2, " pt")
                        Toggle("Reverse swipe direction", isOn: $store.values.reverseSwipe)
                    }
                    SettingSlider("Close after leaving", $store.values.closeDelay, 0...1500, 20, " ms")
                } footer: {
                    Text(instruction)
                }
                Section {
                    SettingSlider("Duration", $store.values.duration, 0.18...0.85, 0.01, " ms", scale: 1000)
                    SettingSlider("Bounce", $store.values.bounce, 0...0.4, 0.01, "%", scale: 100)
                } header: {
                    Text("Spring animation")
                } footer: {
                    if reduceMotion { Text("Reduce Motion is on. Cove skips the spring.") }
                }
                Section {
                    Toggle("Keep Cove open this session", isOn: Binding(
                        get: { state.pinned }, set: { if $0 != state.pinned { togglePin() } }
                    ))
                    Toggle("Auto-hide in full screen", isOn: $store.values.hideInFullscreen)
                } footer: {
                    Text("Auto-hide also hides a pinned island while the active app is in full screen.")
                }
            }
            .formStyle(.grouped)
        }
    }
}

struct AppearanceSettings: View {
    @Bindable var store: SettingsStore
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        VStack(spacing: 0) {
            IslandPreview(prefs: store.values)
            Form {
                Section {
                    Picker("Shape", selection: $store.values.form) {
                        ForEach(Preferences.Form.allCases, id: \.self) { Text($0.rawValue) }
                    }.pickerStyle(.segmented)
                    Picker("Background", selection: $store.values.surface) {
                        ForEach(Preferences.Surface.allCases, id: \.self) { Text($0.rawValue) }
                    }.pickerStyle(.segmented)
                    if store.values.surface == .glass {
                        SettingSlider("Glass tint", $store.values.glassShade, 0.2...0.85, 0.05, "%", scale: 100)
                            .disabled(reduceTransparency)
                    }
                    accents
                } header: {
                    Text("Style")
                } footer: {
                    if reduceTransparency && store.values.surface == .glass {
                        Text("Reduce Transparency is on. Cove uses solid black.")
                    } else {
                        Text("Pick a custom accent in the color well. Cove lightens dark colors for readability.")
                    }
                }
                Section {
                    SettingSlider("Width", $store.values.width, 100...340, 2, " pt")
                    SettingSlider("Height", $store.values.height, 22...48, 1, " pt")
                    if store.values.form == .island {
                        SettingSlider("Top gap", $store.values.topGap, 3...40, 1, " pt")
                    } else {
                        SettingSlider("Corner radius", $store.values.radius, 0...24, 1, " pt")
                    }
                } header: {
                    Text(store.values.form == .island ? "Compact size and position" : "Compact size and corners")
                } footer: {
                    if store.values.form == .island {
                        Text("The island floats below the top edge or camera cutout. It grows during playback and returns to a black pill when paused.")
                    } else {
                        Text("Cove leaves room for the display cutout and playback controls. Large sizes can cover menu bar items.")
                    }
                }
            }
            .formStyle(.grouped)
        }
    }

    private var accents: some View {
        LabeledContent("Accent") {
            HStack(spacing: 10) {
                ForEach(Preferences.Accent.allCases, id: \.self) { preset in
                    let selected = store.values.customRGB == nil && store.values.accent == preset
                    Button {
                        var values = store.values
                        values.accent = preset
                        values.customRGB = nil
                        store.values = values
                    } label: {
                        Circle().fill(preset.color).frame(width: 23, height: 23)
                            .overlay {
                                if selected {
                                    Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.black)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(preset.rawValue.capitalized)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .help(preset.rawValue.capitalized)
                }
                Divider().frame(height: 20)
                ColorPicker("Custom accent", selection: Binding(
                    get: { store.values.chosenColor }, set: { store.values.pick($0) }
                ), supportsOpacity: false)
                .labelsHidden()
                .help("Choose a custom accent")
                if let rgb = store.values.customRGB {
                    Text(String(format: "#%06X", rgb)).font(.caption.monospaced())
                        .textSelection(.enabled).foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct SettingSlider: View {
    let label: String
    @Binding var value: Double
    let bounds: ClosedRange<Double>
    let step: Double
    let unit: String
    let scale: Double

    init(_ label: String, _ binding: Binding<Double>, _ bounds: ClosedRange<Double>,
         _ step: Double, _ unit: String, scale: Double = 1) {
        self.label = label
        self._value = binding
        self.bounds = bounds
        self.step = step
        self.unit = unit
        self.scale = scale
    }

    var body: some View {
        let display = "\(Int((value * scale).rounded()))\(unit)"
        LabeledContent(label) {
            Slider(value: Binding(
                get: { value },
                set: { value = min(bounds.upperBound, max(bounds.lowerBound, ($0 / step).rounded() * step)) }
            ), in: bounds) { Text(label) }
                .labelsHidden().frame(width: 192)
                .accessibilityValue(display)
            Text(display).monospacedDigit().foregroundStyle(.secondary)
                .frame(width: 65, alignment: .trailing)
        }
    }
}

// A self-contained sample keeps the real panel's pin and tab selection intact.
private struct IslandPreview: View {
    let prefs: Preferences
    @ViewState private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = IslandContour(prefs).shape
        let gap = prefs.form == .island ? prefs.topGap : 0
        let height: CGFloat = prefs.form == .island ? 132 : 94
        let glass = prefs.surface == .glass && !reduceTransparency
        return Button {
            withAnimation(reduceMotion ? nil : .spring(duration: prefs.duration, bounce: prefs.bounce)) {
                open.toggle()
            }
        } label: {
            ZStack(alignment: .top) {
                PreviewBackdrop()
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    if open {
                        Image(systemName: "pin").foregroundStyle(prefs.accentColor)
                        ForEach(prefs.visibleSections, id: \.self) { tab in
                            Image(systemName: tab.icon)
                                .foregroundStyle(tab == prefs.visibleSections.first ? prefs.accentColor : .white.opacity(0.8))
                                .frame(width: 45, height: 34)
                                .background(tab == prefs.visibleSections.first ? prefs.accentColor.opacity(0.17) : .clear,
                                            in: RoundedRectangle(cornerRadius: 9))
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "gearshape.fill").foregroundStyle(.white.opacity(0.75))
                    }
                }
                .font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 14)
                .frame(width: open ? 384 : prefs.width, height: open ? 58 : prefs.height)
                .background {
                    if glass && open {
                        // Sample the illustrated wallpaper, independent of the
                        // window behind Settings and the current system theme.
                        PreviewBackdrop()
                            .frame(width: 487, height: height)
                            .offset(y: -gap)
                            .blur(radius: 10, opaque: true)
                            .overlay(.black.opacity(prefs.glassShade))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .clipped()
                            .overlay(shape.strokeBorder(.white.opacity(0.2)))
                    } else {
                        shape.fill(.black)
                    }
                }
                .clipShape(shape)
                .shadow(color: .black.opacity(0.18), radius: 7, y: 4)
                .padding(.top, gap)
                Text(open ? "Collapse preview" : "Expand preview")
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.9))
                    .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 10)
            }
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 13))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(open ? "Collapse preview" : "Expand preview")
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }
}

struct PreviewBackdrop: View {
    var body: some View {
        LinearGradient(colors: [Color(red: 0.10, green: 0.62, blue: 0.60),
                                Color(red: 0.12, green: 0.32, blue: 0.54),
                                Color(red: 0.37, green: 0.32, blue: 0.68)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                Canvas { context, size in
                    for i in 0..<4 {
                        let h = size.height, w = size.width, offset = CGFloat(i) * 14
                        var path = Path()
                        path.move(to: CGPoint(x: 0, y: offset + 10))
                        path.addCurve(to: CGPoint(x: w, y: offset - 6),
                                      control1: CGPoint(x: w * 0.32, y: offset - 64),
                                      control2: CGPoint(x: w * 0.6, y: offset + 130))
                        path.addLine(to: CGPoint(x: w, y: h))
                        path.addLine(to: CGPoint(x: 0, y: h))
                        path.closeSubpath()
                        context.fill(path, with: .color(.indigo.opacity(0.16)))
                    }
                }
            }
    }
}
