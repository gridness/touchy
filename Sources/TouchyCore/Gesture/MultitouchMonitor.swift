import CMultitouchSupport
import Foundation

public final class MultitouchMonitor: @unchecked Sendable {
    public typealias FrameCallback = @Sendable (TouchFrame) -> Void

    private final class CallbackBox: @unchecked Sendable {
        let callback: FrameCallback
        init(_ callback: @escaping FrameCallback) {
            self.callback = callback
        }
    }

    private let lock = NSLock()
    private var callbackBox: CallbackBox?
    private var running = false
    private var primaryGeometry: TrackpadGeometry = .defaultMacBook
    private var deviceConnected = false

    public init() {}

    deinit {
        stop()
    }

    public static var isAvailable: Bool {
        touchy_mt_is_available()
    }

    public static func inspectBuiltInTrackpad() -> TrackpadGeometry? {
        var info = TouchyMTDeviceInfo()
        guard touchy_mt_get_builtin_device_info(&info) else {
            return nil
        }
        return TrackpadGeometry(deviceInfo: info)
    }

    public var isRunning: Bool {
        lock.lock()
        let r = running
        lock.unlock()
        return r
    }

    public var isTrackpadConnected: Bool {
        lock.lock()
        let c = deviceConnected
        lock.unlock()
        return c
    }

    public var geometry: TrackpadGeometry {
        lock.lock()
        let g = primaryGeometry
        lock.unlock()
        return g
    }

    @discardableResult
    public func start(onFrame: @escaping FrameCallback) -> Bool {
        lock.lock()
        defer { lock.unlock() }

        stopLocked()

        let box = CallbackBox(onFrame)
        let unmanaged = Unmanaged.passRetained(box)
        var info = TouchyMTDeviceInfo()

        let started = touchy_mt_start_builtin(
            { touchesPtr, count, timestamp, _, context in
                guard let context else { return }
                let box = Unmanaged<CallbackBox>.fromOpaque(context).takeUnretainedValue()
                var samples: [TouchSample] = []
                if let touchesPtr, count > 0 {
                    samples.reserveCapacity(Int(count))
                    for i in 0..<Int(count) {
                        samples.append(TouchSample(mtTouch: touchesPtr[i]))
                    }
                }
                box.callback(TouchFrame(timestamp: timestamp, contacts: samples))
            },
            unmanaged.toOpaque(),
            &info
        )

        if started > 0 {
            callbackBox = box
            running = true
            deviceConnected = true
            primaryGeometry = TrackpadGeometry(deviceInfo: info)
            return true
        } else {
            unmanaged.release()
            callbackBox = nil
            running = false
            deviceConnected = false
            return false
        }
    }

    public func stop() {
        lock.lock()
        defer { lock.unlock() }
        stopLocked()
    }

    private func stopLocked() {
        if running || callbackBox != nil {
            touchy_mt_stop()
            if let box = callbackBox {
                Unmanaged.passUnretained(box).release()
            }
            callbackBox = nil
            running = false
        }
    }
}
