import SwiftUI

struct PlayerView: View {
    let playback: Playback
    let media: MediaCenter
    let accent: Color
    let compact: Bool
    let activateCompact: () -> Void
    let scrubChanged: (Bool) -> Void
    let showWaveform: Bool
    var clickToOpen = false
    var floating = false
    private var track: Track { playback.track }

    var body: some View {
        Group {
            if compact && floating {
                islandPlayer
            } else if compact {
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        Button(action: activateCompact) {
                            HStack(spacing: 7) {
                                cover(25)
                                titles
                                Spacer(minLength: 0)
                            }
                            .padding(.top, 3)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(clickToOpen ? "Open Cove" : "Keep Cove open")
                        .frame(maxHeight: .infinity)
                        progress
                    }
                    .padding(.leading, 14)
                    .padding(.trailing, 6)
                    .frame(width: 158)
                    Spacer(minLength: 0)
                    HStack(spacing: 13) {
                        if showWaveform && playback.playing {
                            Waveform(input: media.waveform, color: accent, compact: true)
                        }
                        Transport(playback: playback, media: media, compact: true)
                    }
                    .padding(.trailing, 13)
                }
            } else {
                VStack(spacing: 9) {
                    HStack(spacing: 14) {
                        cover(68)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(media.commandError ?? track.player.name)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(accent)
                            titles
                        }
                        Spacer(minLength: 4)
                        if showWaveform && playback.playing {
                            Waveform(input: media.waveform, color: accent, compact: false)
                        }
                    }
                    progress
                    Transport(playback: playback, media: media, compact: false)
                }
                .padding(.horizontal, 21)
                .padding(.bottom, 12)
            }
        }
        .foregroundStyle(.white)
    }

    // The seek strip starts after the cover to clear the pill's curved end.
    private var islandPlayer: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomLeading) {
                Button(action: activateCompact) {
                    HStack(spacing: 9) {
                        cover(32)
                        titles
                            .padding(.bottom, 9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(clickToOpen ? "Open Cove" : "Keep Cove open")
                progress
                    .padding(.leading, 41)
                    .padding(.bottom, 3)
            }
            if showWaveform && playback.playing {
                Waveform(input: media.waveform, color: accent, compact: true)
            }
            Transport(playback: playback, media: media, compact: true)
        }
        .padding(.leading, 9)
        .padding(.trailing, 12)
        .frame(minWidth: IslandLayout.islandPlayerWidth)
    }

    private var progress: some View {
        ProgressStrip(playback: playback, media: media, accent: accent,
                      compact: compact, scrubChanged: scrubChanged)
            .id(track)
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: compact ? 0 : 3) {
            Text(track.title)
                .font(.system(size: compact ? 11.5 : 17, weight: .semibold))
            Text(track.artist.isEmpty ? track.player.name : track.artist)
                .font(.system(size: compact ? 10 : 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.68))
        }
        .lineLimit(1)
        .help([track.title, track.artist, track.album].filter { !$0.isEmpty }.joined(separator: " · "))
    }

    private func cover(_ size: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: compact ? (floating ? 8 : 5) : 12, style: .continuous)
        return ZStack {
            if let artwork = media.artwork {
                Image(decorative: artwork, scale: 1).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [accent.opacity(0.44), accent.opacity(0.09)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "music.note").font(.system(size: size * 0.44)).foregroundStyle(accent)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.13)))
        .accessibilityHidden(true)
    }
}
