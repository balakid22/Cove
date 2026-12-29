import AppKit
import Testing
@testable import Cove

// Exercise the real Foundation send/receive path without contacting the user's players.
// In-process events are dispatched synchronously on the sending actor's thread.
private final class EventReceiver: NSObject {
    var received: [(UInt32, UInt32)] = []
    var position = 42.0
    var isSpotify = false
    var title = "Example"
    let handlers = [("core","getd"),("core","setd"),("hook","PlPs"),("spfy","PlPs"),
                    ("hook","Prev"),("spfy","Prev"),("hook","Next"),("spfy","Next")]

    @MainActor func listen() {
        for (suite, command) in handlers {
            NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(receive(_:reply:)),
                forEventClass: aeCode(suite), andEventID: aeCode(command))
        }
    }
    @MainActor func stop() {
        for (suite, command) in handlers {
            NSAppleEventManager.shared().removeEventHandler(forEventClass: aeCode(suite),
                                                           andEventID: aeCode(command))
        }
    }

    @objc func receive(_ event: Descriptor, reply: Descriptor) {
        let direct = aeCode("----")
        if event.eventClass != aeCode("core") {
            received.append((event.eventClass, event.eventID))
            return
        }
        guard let property = event.paramDescriptor(forKeyword: direct),
              property.descriptorType == aeCode("obj "),
              property.forKeyword("want")?.typeCodeValue == aeCode("prop"),
              property.forKeyword("form")?.enumCodeValue == aeCode("prop"),
              let key = property.forKeyword("seld")?.typeCodeValue else { return }
        if event.eventID == aeCode("setd") {
            if key == aeCode("pPos"), let seconds = event.paramDescriptor(forKeyword: aeCode("data")) {
                position = seconds.doubleValue
            }
            return
        }
        let result: Descriptor
        switch key {
        case aeCode("pPlS"): result = Descriptor(enumCode: aeCode("kPSP"))
        case aeCode("pPos"): result = Descriptor(double: position)
        case aeCode("pRaw"):
            let art = property.forKeyword("from")
            guard art?.forKeyword("want")?.typeCodeValue == aeCode("cArt"),
                  art?.forKeyword("seld")?.int32Value == 1 else { return }
            let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 5, pixelsHigh: 5,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
            guard let bytes = bitmap?.representation(using: .png, properties: [:]),
                  let data = Descriptor(descriptorType: aeCode("PNGf"), data: bytes) else { return }
            result = data
        default:
            guard property.forKeyword("from")?.forKeyword("seld")?.typeCodeValue == aeCode("pTrk")
            else { return }
            switch key {
            case aeCode("pnam"): result = Descriptor(string: title)
            case aeCode("pArt"): result = Descriptor(string: "Performer")
            case aeCode("pAlb"): result = Descriptor(string: "Record")
            case aeCode(isSpotify ? "ID  " : "pPIS"): result = Descriptor(string: "123")
            case aeCode("pDur"):
                result = isSpotify ? Descriptor(int32: 175_000) : Descriptor(double: 175)
            case aeCode("aUrl"): result = Descriptor(string: "https://i.scdn.co/image/test")
            default: return
            }
        }
        reply.setParam(result, forKeyword: direct)
    }
}

private extension NSAppleEventDescriptor {
    func forKeyword(_ key: String) -> NSAppleEventDescriptor? {
        self.forKeyword(aeCode(key))
    }
}

@Test @MainActor func nativeEventRoundTrip() async throws {
    _ = NSApplication.shared
    let receiver = EventReceiver()
    receiver.listen()
    defer { receiver.stop() }
    for player in Player.allCases {
        receiver.isSpotify = player == .spotify
        receiver.title = "Example"
        receiver.position = 42
        let adapter = DesktopPlayer(player, pid: ProcessInfo.processInfo.processIdentifier)
        let sample = try await adapter.read()
        let track = try #require(sample?.track)
        #expect(track.id == "123")
        #expect(track.title == "Example")
        #expect(track.artist == "Performer")
        #expect(track.album == "Record")
        #expect(track.duration == 175)
        #expect(sample?.playing == true)
        #expect(sample?.position == 42)
        if player == .spotify {
            #expect(track.artworkURL?.host == "i.scdn.co")
        } else {
            let image = await adapter.cover(for: track)
            #expect(image?.width == 5)
        }
        try await adapter.send(.seek(89.25), for: track)
        #expect(receiver.position == 89.25)
        for (command, code) in [(PlaybackCommand.toggle, "PlPs"),(.previous,"Prev"),(.next,"Next")] {
            try await adapter.send(command, for: track)
            #expect(receiver.received.last?.0 == aeCode(player.suite))
            #expect(receiver.received.last?.1 == aeCode(code))
        }
        receiver.title = "Different"
        do {
            try await adapter.send(.seek(120), for: track)
            Issue.record("Accepted a stale seek")
        } catch {
            #expect(error as? PlayerError == .changedTrack)
        }
        #expect(receiver.position == 89.25)
    }
}
