import CoreAudio
import CoveMeter
import Foundation

struct AudioSource: Equatable, Sendable {
    let player: Player
    let pid: pid_t

    var bundles: [String] {
        switch player {
        case .music: [player.rawValue]
        case .spotify: [player.rawValue, "com.spotify.client.helper", "com.spotify.client.helper.renderer"]
        }
    }
}

// Own the entire HAL graph on a non-UI actor. The only crossing from
// the real-time audio thread is the meter's transaction per band.
actor AudioSampler {
    private var graph: PlayerAudioTap?
    private var revision = 0

    func replace(_ source: AudioSource?, revision next: Int) -> Bool {
        guard next > revision else { return false }
        revision = next
        graph = nil
        guard let source, !Task.isCancelled else { return false }
        let candidate = PlayerAudioTap()
        if #available(macOS 14.2, *), candidate.start(source) {
            graph = candidate
            return true
        }
        return false
    }

    func read(revision current: Int) -> [Float]? {
        guard current == revision, let meter = graph?.meter else { return nil }
        return (0..<UInt32(CoveBandCount)).map { CoveMeterTakePeak(meter, $0) }
    }
}

private final class PlayerAudioTap {
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var callback: AudioDeviceIOProcID?
    private(set) var meter: OpaquePointer?

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    @available(macOS 14.2, *)
    private static func processes(for source: AudioSource) -> [AudioObjectID] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var property = address(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &property, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.stride)
        guard AudioObjectGetPropertyData(system, &property, 0, nil, &size, &ids) == noErr else { return [] }
        let allowed = source.bundles
        return ids.filter { id in
            var pid: pid_t = 0
            var key = address(kAudioProcessPropertyPID)
            var bytes = UInt32(MemoryLayout.size(ofValue: pid))
            guard AudioObjectGetPropertyData(id, &key, 0, nil, &bytes, &pid) == noErr else { return false }
            if pid == source.pid { return true }
            var bundle: Unmanaged<CFString>?
            key = address(kAudioProcessPropertyBundleID)
            bytes = UInt32(MemoryLayout.size(ofValue: bundle))
            guard AudioObjectGetPropertyData(id, &key, 0, nil, &bytes, &bundle) == noErr,
                  let name = bundle?.takeRetainedValue() else { return false }
            return allowed.contains(name as String)
        }
    }

    @available(macOS 14.2, *)
    func start(_ source: AudioSource) -> Bool {
        let ids = Self.processes(for: source)
        let description = CATapDescription(stereoMixdownOfProcesses: ids)
        description.name = "Cove · \(source.player.name)"
        description.isPrivate = true
        description.isExclusive = false
        description.muteBehavior = .unmuted
        // Newer systems can also follow a helper if it is launched after
        // playback begins. Never use a global/exclusion tap as a fallback.
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            description.bundleIDs = source.bundles
            description.isProcessRestoreEnabled = true
        } else if ids.isEmpty { return false }
        #else
        guard !ids.isEmpty else { return false }
        #endif
        guard AudioHardwareCreateProcessTap(description, &tap) == noErr else { return false }

        var format = AudioStreamBasicDescription()
        var key = Self.address(kAudioTapPropertyFormat)
        var size = UInt32(MemoryLayout.size(ofValue: format))
        guard AudioObjectGetPropertyData(tap, &key, 0, nil, &size, &format) == noErr,
              format.mFormatID == kAudioFormatLinearPCM,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              format.mBitsPerChannel == 32, let meter = CoveMeterCreate(format.mSampleRate) else { return false }
        self.meter = meter
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Cove Waveform",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString,
                                               kAudioSubTapDriftCompensationKey: true]]
        ]
        guard AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &device) == noErr,
              AudioDeviceCreateIOProcID(device, CoveMeterIO, UnsafeMutableRawPointer(meter), &callback) == noErr,
              let callback, !Task.isCancelled else { return false }
        return AudioDeviceStart(device, callback) == noErr
    }

    deinit {
        if let callback {
            AudioDeviceStop(device, callback)
            AudioDeviceDestroyIOProcID(device, callback)
        }
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
        if #available(macOS 14.2, *), tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        if let meter { CoveMeterFree(meter) }
    }
}
