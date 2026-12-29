import SwiftUI

// Select the property wrapper on command-line toolchains that omit SwiftUIMacros.
typealias ViewState<Value> = SwiftUI.State<Value>

struct Transport: View {
    let playback: Playback
    let media: MediaCenter
    let compact: Bool
    @ViewState private var hover: PlaybackCommand?

    var body: some View {
        HStack(spacing: compact ? 1 : 15) {
            button(.previous, "backward.fill", "Previous track")
            button(.toggle, playback.playing ? "pause.fill" : "play.fill",
                   playback.playing ? "Pause" : "Play")
            button(.next, "forward.fill", "Next track")
        }
        .buttonStyle(.plain)
    }

    private func button(_ command: PlaybackCommand, _ symbol: String, _ label: String) -> some View {
        let primary = command == .toggle
        let size: CGFloat = compact ? 29 : 40
        return Button {
            media.perform(command, on: playback.track)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: compact ? 13 : 18, weight: .medium))
                .offset(x: primary && !playback.playing ? 1 : 0)
                .foregroundStyle(primary ? .black : .white)
                .frame(width: size, height: size)
                .background {
                    if primary {
                        Circle().fill(.white).opacity(hover == command ? 0.84 : 1)
                    } else if hover == command {
                        Circle().fill(.white.opacity(0.14))
                    }
                }
                .contentShape(Rectangle())
        }
        .onHover { over in
            if over { hover = command } else if hover == command { hover = nil }
        }
        .help(label)
        .accessibilityLabel(label)
    }
}

struct ProgressStrip: View {
    let playback: Playback
    let media: MediaCenter
    let accent: Color
    let compact: Bool
    let scrubChanged: (Bool) -> Void
    @ViewState private var preview: Double?
    @ViewState private var hovering = false

    private var track: Track { playback.track }
    private var width: CGFloat { compact ? 2.5 : 4 }

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.25, paused: !playback.playing || preview != nil ||
                                !track.canSeek)) { _ in
            let elapsed = preview ?? playback.elapsed()
            HStack(spacing: compact ? 0 : 10) {
                if !compact { time(elapsed) }
                GeometryReader { geometry in
                    let length = geometry.size.width
                    let progress = track.canSeek ? min(1, max(0, elapsed / track.duration)) : 0
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.22))
                        Capsule().fill(accent).frame(width: length * progress)
                        if track.canSeek && (hovering || preview != nil) {
                            Circle().fill(.white)
                                .frame(width: compact ? 7 : 10, height: compact ? 7 : 10)
                                .offset(x: length * progress - (compact ? 3.5 : 5))
                        }
                    }
                    .frame(height: width)
                    .frame(height: geometry.size.height)
                    .contentShape(Rectangle())
                    .onHover { hovering = $0 }
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { input in
                            guard track.canSeek, length > 0 else { return }
                            if preview == nil { scrubChanged(true) }
                            preview = min(1, max(0, input.location.x / length)) * track.duration
                        }
                        .onEnded { _ in
                            if let preview { media.perform(.seek(preview), on: track) }
                            clearPreview()
                        })
                }
                .frame(height: compact ? 12 : 22)
                .allowsHitTesting(track.canSeek)
                if !compact { time(track.duration) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Playback position")
            .accessibilityValue(track.canSeek
                ? "\(Playback.timestampLabel(elapsed)) of \(Playback.timestampLabel(track.duration))"
                : "Seeking unavailable")
            .accessibilityAdjustableAction { direction in
                media.perform(.seek(elapsed + (direction == .increment ? 5 : -5)), on: track)
            }
        }
        .onDisappear { clearPreview() }
    }

    private func clearPreview() {
        if preview != nil {
            preview = nil
            scrubChanged(false)
        }
    }

    private func time(_ value: Double) -> some View {
        Text(track.canSeek ? Playback.timestampLabel(value) : "–:––")
            .font(.system(size: 11, weight: .medium, design: .rounded).monospacedDigit())
            .foregroundStyle(.white.opacity(0.72))
    }
}

struct Waveform: View {
    let input: LiveWaveform
    let color: Color
    let compact: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !reduceMotion && input.receivedSignal {
            let levels = input.spectrum.bars(compact: compact)
            HStack(spacing: 2) {
                ForEach(levels.indices, id: \.self) { i in
                    Capsule().fill(color)
                        .frame(width: compact ? 2 : 2.5,
                               height: 2.5 + (compact ? 15 : 24) * levels[i])
                }
            }
            .frame(height: compact ? 20 : 30)
            .accessibilityHidden(true)
        }
    }
}
