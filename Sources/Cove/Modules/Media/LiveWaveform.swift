import Foundation
import Observation
import CoveMeter

struct Spectrum: Equatable {
    private(set) var bands = [Double](repeating: 0, count: Int(CoveBandCount))

    mutating func advance(_ peaks: [Float]) {
        for i in bands.indices {
            let sample = i < peaks.count && peaks[i].isFinite ? Double(peaks[i]) : 0
            // Fast attack makes transients land on the beat. A short release
            // keeps quiet gaps distinct. The floor rejects noise below -60 dB.
            let level = min(1, 1 + log10(max(0.001, sample)) / 3)
            bands[i] = max(level * level, bands[i] * 0.70 - 0.01, 0)
        }
    }

    func bars(compact: Bool) -> [Double] {
        guard compact else { return bands }
        return stride(from: 0, to: bands.count, by: 2).map { max(bands[$0], bands[$0 + 1]) }
    }
}

@MainActor @Observable
final class LiveWaveform {
    private(set) var spectrum = Spectrum()
    private(set) var source: AudioSource?
    private(set) var status = "Waiting for playback"
    private(set) var receivedSignal = false
    @ObservationIgnored private let sampler = AudioSampler()
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private var task: Task<Void, Never>?

    func follow(_ next: AudioSource?, restart: Bool = false) {
        guard next != source || restart else { return }
        task?.cancel()
        revision += 1
        source = next
        spectrum = Spectrum()
        receivedSignal = false
        status = next == nil ? "Waiting for playback" : "Connecting to audio…"
        task = Task { [weak self, sampler, revision] in
            let ready = await sampler.replace(next, revision: revision)
            guard let next, !Task.isCancelled else { return }
            guard ready else {
                self?.status = "No input · Check System Audio Recording access"
                return
            }
            var silent = 0
            let liveStatus = "Live · \(next.player.name)"
            while !Task.isCancelled, self != nil, let levels = await sampler.read(revision: revision) {
                guard !Task.isCancelled else { return }
                let audible = levels.contains { $0.isFinite && $0 > 0.001 }
                silent = audible ? 0 : silent + 1
                if audible || silent == 1 || silent == 100 {
                    let state = audible ? liveStatus : silent >= 100
                        ? "No signal · Check audio access or try another track"
                        : "Listening for \(next.player.name)"
                    if self?.status != state { self?.status = state }
                }
                // Keep sampling at full speed for the next beat, but skip
                // filter and display work once all bands have decayed.
                if audible || self?.spectrum.bands.contains(where: { $0 > 0 }) == true {
                    self?.update(levels)
                }
                do { try await Task.sleep(for: .milliseconds(33)) } catch { return }
            }
        }
    }

    func update(_ levels: [Float]) {
        var frame = spectrum
        frame.advance(levels)
        if frame != spectrum {
            spectrum = frame
            if !receivedSignal && frame.bands.contains(where: { $0 > 0 }) { receivedSignal = true }
        }
    }
}
