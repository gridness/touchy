import CoreGraphics
import Foundation
import os

/// Freezes pointer movement via an Accessibility CGEventTap while an edge slider is engaged,
/// and warps the cursor back to the touch-down anchor to erase deadzone drift.
public final class CursorFreezer: @unchecked Sendable {
    private var stateLock = os_unfair_lock_s()
    private var _isFrozen = false
    private var _anchorPoint: CGPoint?
    private var _lastActivityTime: CFAbsoluteTime = 0
    private var _eventTap: CFMachPort?
    private var _runLoop: CFRunLoop?
    private var _tapThread: Thread?
    private var _watchdogTimer: DispatchSourceTimer?

    private let watchdogQueue = DispatchQueue(label: "dev.gridness.touchy.cursor-watchdog")

    public init() {}

    deinit {
        stop()
    }

    public var isTapActive: Bool {
        os_unfair_lock_lock(&stateLock)
        let active = _eventTap != nil
        os_unfair_lock_unlock(&stateLock)
        return active
    }

    public var isFrozen: Bool {
        os_unfair_lock_lock(&stateLock)
        let frozen = _isFrozen
        os_unfair_lock_unlock(&stateLock)
        return frozen
    }

    /// Starts the background CGEventTap thread. Returns true if the tap was created.
    @discardableResult
    public func start() -> Bool {
        os_unfair_lock_lock(&stateLock)
        if _eventTap != nil {
            os_unfair_lock_unlock(&stateLock)
            return true
        }
        os_unfair_lock_unlock(&stateLock)

        let ready = DispatchSemaphore(value: 0)
        final class StartResult: @unchecked Sendable {
            var succeeded = false
        }
        let result = StartResult()

        let thread = Thread { [weak self] in
            guard let self else {
                ready.signal()
                return
            }

            let mask: CGEventMask =
                (1 << CGEventType.mouseMoved.rawValue)
                | (1 << CGEventType.leftMouseDragged.rawValue)
                | (1 << CGEventType.rightMouseDragged.rawValue)
                | (1 << CGEventType.otherMouseDragged.rawValue)
                | (1 << CGEventType.leftMouseDown.rawValue)
                | (1 << CGEventType.leftMouseUp.rawValue)

            let userInfo = Unmanaged.passUnretained(self).toOpaque()
            guard let tap = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: mask,
                callback: { _, type, event, refcon in
                    guard let refcon else {
                        return Unmanaged.passUnretained(event)
                    }
                    let freezer = Unmanaged<CursorFreezer>.fromOpaque(refcon).takeUnretainedValue()
                    return freezer.handleTapEvent(type: type, event: event)
                },
                userInfo: userInfo
            ) else {
                result.succeeded = false
                ready.signal()
                return
            }

            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
            let runLoop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(runLoop, source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)

            os_unfair_lock_lock(&self.stateLock)
            self._eventTap = tap
            self._runLoop = runLoop
            os_unfair_lock_unlock(&self.stateLock)

            result.succeeded = true
            ready.signal()

            CFRunLoopRun()

            CGEvent.tapEnable(tap: tap, enable: false)
            CFRunLoopRemoveSource(runLoop, source, .commonModes)
            CFMachPortInvalidate(tap)

            os_unfair_lock_lock(&self.stateLock)
            self._eventTap = nil
            self._runLoop = nil
            self._isFrozen = false
            os_unfair_lock_unlock(&self.stateLock)
        }
        thread.name = "dev.gridness.touchy.event-tap"
        thread.qualityOfService = .userInteractive

        os_unfair_lock_lock(&stateLock)
        _tapThread = thread
        os_unfair_lock_unlock(&stateLock)

        thread.start()
        ready.wait()

        if result.succeeded {
            startWatchdog()
        } else {
            os_unfair_lock_lock(&stateLock)
            _tapThread = nil
            os_unfair_lock_unlock(&stateLock)
        }
        return result.succeeded
    }

    public func stop() {
        stopWatchdog()
        os_unfair_lock_lock(&stateLock)
        _isFrozen = false
        _anchorPoint = nil
        let runLoop = _runLoop
        _tapThread = nil
        os_unfair_lock_unlock(&stateLock)

        if let runLoop {
            CFRunLoopStop(runLoop)
        }
    }

    /// Captures the current Quartz pointer location on edge candidate touch-down.
    public func captureAnchor() {
        let point = CGEvent(source: nil)?.location
        os_unfair_lock_lock(&stateLock)
        _anchorPoint = point
        os_unfair_lock_unlock(&stateLock)
    }

    public func clearAnchor() {
        os_unfair_lock_lock(&stateLock)
        _anchorPoint = nil
        os_unfair_lock_unlock(&stateLock)
    }

    /// Engages pointer suppression and warps the cursor back to the touch-down anchor.
    public func freezeAndWarpToAnchor() {
        os_unfair_lock_lock(&stateLock)
        _isFrozen = true
        _lastActivityTime = CFAbsoluteTimeGetCurrent()
        let anchor = _anchorPoint
        os_unfair_lock_unlock(&stateLock)

        if let anchor {
            CGWarpMouseCursorPosition(anchor)
        }
    }

    /// Refreshes watchdog timestamp on active touch frames so the cursor stays frozen smoothly.
    public func touchHeartbeat() {
        os_unfair_lock_lock(&stateLock)
        if _isFrozen {
            _lastActivityTime = CFAbsoluteTimeGetCurrent()
        }
        os_unfair_lock_unlock(&stateLock)
    }

    public func unfreeze() {
        os_unfair_lock_lock(&stateLock)
        _isFrozen = false
        _anchorPoint = nil
        os_unfair_lock_unlock(&stateLock)
    }

    private func handleTapEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            os_unfair_lock_lock(&stateLock)
            let tap = _eventTap
            os_unfair_lock_unlock(&stateLock)
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        os_unfair_lock_lock(&stateLock)
        let frozen = _isFrozen
        os_unfair_lock_unlock(&stateLock)

        if frozen {
            return nil
        }
        return Unmanaged.passUnretained(event)
    }

    private func startWatchdog() {
        stopWatchdog()
        let timer = DispatchSource.makeTimerSource(queue: watchdogQueue)
        timer.schedule(deadline: .now() + .milliseconds(150), repeating: .milliseconds(100))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let now = CFAbsoluteTimeGetCurrent()
            os_unfair_lock_lock(&self.stateLock)
            if self._isFrozen && (now - self._lastActivityTime) > 0.35 {
                self._isFrozen = false
                self._anchorPoint = nil
            }
            os_unfair_lock_unlock(&self.stateLock)
        }
        os_unfair_lock_lock(&stateLock)
        _watchdogTimer = timer
        os_unfair_lock_unlock(&stateLock)
        timer.resume()
    }

    private func stopWatchdog() {
        os_unfair_lock_lock(&stateLock)
        let timer = _watchdogTimer
        _watchdogTimer = nil
        os_unfair_lock_unlock(&stateLock)
        timer?.cancel()
    }
}
