import AudioToolbox
import CoreAudio
import Foundation

public final class VolumeAction: ContinuousAction, @unchecked Sendable {
    public let id: ActionID = .volume
    public let displayName: String = "Volume"

    public init() {}

    public func readValue() -> Double? {
        guard let deviceID = defaultOutputDeviceID() else { return nil }
        if isDeviceMuted(deviceID) {
            return 0.0
        }
        return readRawVolume(deviceID)
    }

    public func setValue(_ target: Double, previousValue: Double?) -> ActionUpdateResult? {
        guard let deviceID = defaultOutputDeviceID() else { return nil }
        let clamped = min(max(target, 0.0), 1.0)
        let prev = previousValue ?? readValue() ?? clamped

        let shouldMute = clamped <= 0.001
        if shouldMute {
            _ = writeRawVolume(0.0, deviceID: deviceID)
            setDeviceMute(true, deviceID: deviceID)
        } else {
            if isDeviceMuted(deviceID) {
                setDeviceMute(false, deviceID: deviceID)
            }
            guard writeRawVolume(clamped, deviceID: deviceID) else {
                return nil
            }
        }

        let finalValue = shouldMute ? 0.0 : clamped
        let hitLow = finalValue <= 0.001 && prev > 0.001
        let hitHigh = finalValue >= 0.999 && prev < 0.999

        return ActionUpdateResult(
            actionID: id,
            label: displayName,
            value: finalValue,
            isMuted: shouldMute,
            symbolName: symbolName(for: finalValue, isMuted: shouldMute),
            hitLowerBound: hitLow,
            hitUpperBound: hitHigh
        )
    }

    public func symbolName(for value: Double, isMuted: Bool) -> String {
        if isMuted || value <= 0.001 {
            return "speaker.slash.fill"
        } else if value < 0.34 {
            return "speaker.wave.1.fill"
        } else if value < 0.67 {
            return "speaker.wave.2.fill"
        } else {
            return "speaker.wave.3.fill"
        }
    }

    private func defaultOutputDeviceID() -> AudioDeviceID? {
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )
        guard status == noErr, deviceID != kAudioObjectUnknown else {
            return nil
        }
        return deviceID
    }

    private func readRawVolume(_ deviceID: AudioDeviceID) -> Double? {
        var virtualAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &virtualAddress) {
            var volume: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(deviceID, &virtualAddress, 0, nil, &size, &volume) == noErr {
                return Double(volume)
            }
        }

        for element: UInt32 in [kAudioObjectPropertyElementMain, 1, 2] {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: element
            )
            if AudioObjectHasProperty(deviceID, &addr) {
                var volume: Float32 = 0
                var size = UInt32(MemoryLayout<Float32>.size)
                if AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &volume) == noErr {
                    return Double(volume)
                }
            }
        }
        return nil
    }

    private func writeRawVolume(_ value: Double, deviceID: AudioDeviceID) -> Bool {
        var scalar = Float32(min(max(value, 0.0), 1.0))
        let size = UInt32(MemoryLayout<Float32>.size)

        var virtualAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &virtualAddress) {
            var isSettable: DarwinBoolean = false
            if AudioObjectIsPropertySettable(deviceID, &virtualAddress, &isSettable) == noErr, isSettable.boolValue {
                if AudioObjectSetPropertyData(deviceID, &virtualAddress, 0, nil, size, &scalar) == noErr {
                    return true
                }
            }
        }

        // Fallback to master or stereo channels 1 & 2
        var wroteAny = false
        for element: UInt32 in [kAudioObjectPropertyElementMain, 1, 2] {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: element
            )
            guard AudioObjectHasProperty(deviceID, &addr) else { continue }
            var isSettable: DarwinBoolean = false
            guard AudioObjectIsPropertySettable(deviceID, &addr, &isSettable) == noErr, isSettable.boolValue else {
                continue
            }
            if AudioObjectSetPropertyData(deviceID, &addr, 0, nil, size, &scalar) == noErr {
                wroteAny = true
                if element == kAudioObjectPropertyElementMain {
                    return true
                }
            }
        }
        return wroteAny
    }

    private func isDeviceMuted(_ deviceID: AudioDeviceID) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &addr) else { return false }
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &muted) == noErr else {
            return false
        }
        return muted != 0
    }

    private func setDeviceMute(_ muted: Bool, deviceID: AudioDeviceID) {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &addr) else { return }
        var isSettable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(deviceID, &addr, &isSettable) == noErr, isSettable.boolValue else {
            return
        }
        var value: UInt32 = muted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        _ = AudioObjectSetPropertyData(deviceID, &addr, 0, nil, size, &value)
    }
}
