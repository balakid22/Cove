import Foundation
import CoreGraphics

enum Player: String, CaseIterable, Identifiable, Sendable {
    case music = "com.apple.Music"
    case spotify = "com.spotify.client"

    var id: String { rawValue }
    var name: String { self == .music ? "Apple Music" : "Spotify" }
    var suite: String { self == .music ? "hook" : "spfy" }

    func duration(secondsOrMilliseconds raw: Double) -> TimeInterval {
        guard raw.isFinite, raw > 0 else { return 0 }
        return self == .spotify ? raw / 1000 : raw
    }
}

struct Track: Hashable, Sendable {
    let player: Player
    let id: String
    let title: String
    let artist: String
    let album: String
    let duration: Double
    var artworkURL: URL?
    var canSeek: Bool { duration.isFinite && duration > 0 && !id.hasPrefix("spotify:ad:") }
}

struct Playback: Equatable, Sendable {
    let track: Track
    var playing: Bool
    var position: TimeInterval
    var timestamp = ProcessInfo.processInfo.systemUptime

    func elapsed(at time: TimeInterval = ProcessInfo.processInfo.systemUptime) -> TimeInterval {
        let seconds = position + (playing ? max(0, time - timestamp) : 0)
        return min(track.duration, max(0, seconds))
    }

    static func timestampLabel(_ value: TimeInterval) -> String {
        let seconds = Int(min(999_999_999, max(0, value)))
        if seconds >= 3600 {
            return String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
        }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

enum PlaybackCommand: Sendable, Equatable {
    case previous, toggle, next, seek(Double)
}

enum PlayerError: Error, Equatable {
    case denied, needsConsent, closed, unresponsive, changedTrack
}

protocol PlayerClient: Sendable {
    func authorize() async throws
    func read() async throws -> Playback?
    func send(_ command: PlaybackCommand, for track: Track) async throws
    func cover(for track: Track) async -> CGImage?
}
