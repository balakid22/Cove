import Foundation
import ImageIO

// Synchronous Apple events run on a player-specific actor, away from the UI.
actor DesktopPlayer: PlayerClient {
    let player: Player
    let pid: pid_t
    private let events: AppleEvents
    private var cached: Track?

    init(_ player: Player, pid: pid_t) {
        self.player = player
        self.pid = pid
        events = AppleEvents(pid: pid)
    }

    func authorize() throws { try events.authorize() }

    private func identity(of item: Descriptor) throws -> (id: String, title: String) {
        let title = try events.get("pnam", of: item)?.stringValue ?? ""
        let identifier = try? events.get(player == .music ? "pPIS" : "ID  ", of: item)?.stringValue
        return (identifier ?? "", title)
    }

    func read() throws -> Playback? {
        guard let state = try events.get("pPlS")?.enumCodeValue else { throw PlayerError.unresponsive }
        guard state != aeCode("kPSS") else {
            cached = nil
            return nil
        }
        let item = try AppleEvents.property("pTrk")
        let (id, title) = try identity(of: item)
        guard !title.isEmpty else { return nil }
        let track: Track
        if let cached, cached.id == id, !id.isEmpty, cached.title == title, cached.duration > 0,
           player == .music || cached.artworkURL != nil {
            track = cached
        } else {
            let artist = try? events.get("pArt", of: item)?.stringValue
            let album = try? events.get("pAlb", of: item)?.stringValue
            let raw = try? events.get("pDur", of: item)?.doubleValue
            var url: URL?
            if player == .spotify, let address = try? events.get("aUrl", of: item)?.stringValue {
                url = URL(string: address)
            }
            track = Track(player: player, id: id, title: title, artist: artist ?? "", album: album ?? "",
                          duration: player.duration(secondsOrMilliseconds: raw ?? 0), artworkURL: url)
            cached = track
        }
        let position = try events.get("pPos")?.doubleValue ?? 0
        return Playback(track: track, playing: state == aeCode("kPSP"),
                        position: position.isFinite ? max(0, position) : 0)
    }

    func send(_ command: PlaybackCommand, for track: Track) throws {
        guard track.player == player else { throw PlayerError.changedTrack }
        switch command {
        case .previous: try events.send(player.suite, "Prev")
        case .next: try events.send(player.suite, "Next")
        case .toggle: try events.send(player.suite, "PlPs")
        case .seek(let seconds):
            guard track.canSeek, seconds.isFinite,
                  try identity(of: AppleEvents.property("pTrk")) == (track.id, track.title)
            else { throw PlayerError.changedTrack }
            try events.send("core", "setd", subject: AppleEvents.property("pPos"),
                            value: Descriptor(double: min(track.duration, max(0, seconds))))
        }
    }

    func cover(for track: Track) async -> CGImage? {
        guard track.player == player, !Task.isCancelled else { return nil }
        switch player {
        case .music:
            guard let item = try? AppleEvents.property("pTrk"),
                  let current = try? identity(of: item), current == (track.id, track.title),
                  let art = try? AppleEvents.object("cArt", form: "indx",
                                                     selector: Descriptor(int32: 1), of: item)
            else { return nil }
            for key in ["pRaw", "pPCT"] {
                if let data = try? events.get(key, of: art)?.data,
                   let image = Artwork.thumbnail(data) { return image }
            }
            return nil
        case .spotify:
            guard let url = track.artworkURL else { return nil }
            return await Artwork.download(url)
        }
    }
}

enum Artwork {
    static let limit = 8 * 1024 * 1024

    static func thumbnail(_ data: Data) -> CGImage? {
        // A small compressed response can describe a very large bitmap.
        guard !data.isEmpty, data.count <= limit,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let fields = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = fields[kCGImagePropertyPixelWidth] as? Int,
              let height = fields[kCGImagePropertyPixelHeight] as? Int,
              (1...8192).contains(width), (1...8192).contains(height) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 192,
            kCGImageSourceShouldCacheImmediately: true
        ] as CFDictionary)
    }

    static func accepts(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host?.lowercased(),
              url.user == nil, url.password == nil, url.port == nil || url.port == 443 else { return false }
        return ["scdn.co", "spotifycdn.com", "spotifycdn.net"].contains {
            host == $0 || host.hasSuffix("." + $0)
        }
    }

    private static let session = BoundedDownload.session(timeout: 8, resourceTimeout: 20)

    static func download(_ url: URL) async -> CGImage? {
        let request = URLRequest(url: url, timeoutInterval: 8)
        guard let data = try? await BoundedDownload.fetch(request, using: session, limit: limit,
                                                         imageOnly: true, allowed: accepts),
              !Task.isCancelled else { return nil }
        return thumbnail(data)
    }
}
