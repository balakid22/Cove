import CoveMeter
import Foundation
import Testing
@testable import Cove

// In-memory test signals go directly into the real-time filters. No audio
// output, microphone or privacy permission is needed to test the meter.
private func tone(_ hz: Double, amplitude: Double, channel: UInt32 = 0) throws -> Spectrum {
    let rate = 48000.0
    let meter = try #require(CoveMeterCreate(rate))
    defer { CoveMeterFree(meter) }
    var frames = [Float](repeating: 0, count: 9600)
    for i in 0..<4800 { frames[i * 2 + Int(channel)] = Float(amplitude * sin(Double(i) * 2 * .pi * hz / rate)) }
    frames.withUnsafeBufferPointer { data in
        CoveMeterProcess(meter, data.baseAddress! + Int(channel), 4800, 2, channel)
    }
    var spectrum = Spectrum()
    spectrum.advance((0..<12).map { CoveMeterTakePeak(meter, UInt32($0)) })
    #expect((0..<12).allSatisfy { CoveMeterTakePeak(meter, UInt32($0)) == 0 })
    return spectrum
}

@Test func bandsFollowBassTrebleAndAmplitude() throws {
    let bass = try tone(80, amplitude: 0.8)
    let treble = try tone(7500, amplitude: 0.8, channel: 1)
    let soft = try tone(80, amplitude: 0.05)
    #expect(bass.bands[1] > bass.bands[10] + 0.5)
    #expect(treble.bands[10] > treble.bands[1] + 0.5)
    #expect(bass.bands[1] > soft.bands[1] + 0.3)
    #expect(bass.bars(compact: true).first == bass.bands.max())
    #expect(treble.bars(compact: true).last == treble.bands.max())
    #expect(treble.bars(compact: false).count == 12)
}

@Test func silenceDoesNotAnimateAndTransientsDecay() throws {
    var spectrum = try tone(320, amplitude: 0)
    #expect(spectrum == Spectrum())
    spectrum.advance([.nan, .infinity, -1, 0.00001])
    #expect(spectrum == Spectrum())
    spectrum.advance([1])
    #expect(spectrum.bands.first == 1)
    spectrum.advance([])
    #expect(spectrum.bands[0] > 0 && spectrum.bands[0] < 1)
    for _ in 0..<12 { spectrum.advance([]) }
    #expect(spectrum == Spectrum())
}

@Test func audioSourceIsScopedToOnePlayer() {
    let spotify = AudioSource(player: .spotify, pid: 1)
    let music = AudioSource(player: .music, pid: 2)
    #expect(spotify.bundles.contains("com.spotify.client.helper"))
    #expect(!spotify.bundles.contains(Player.music.rawValue))
    #expect(music.bundles == [Player.music.rawValue])
    #expect(!Preferences().showWaveform)
}
