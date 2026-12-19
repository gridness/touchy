import CoreGraphics
import Foundation
import os

/// Freezes pointer movement via an Accessibility CGEventTap, mouse/cursor disassociation,
/// and periodic warp keep-alives while an edge gesture is pending or active.
public final class CursorFreezer: @unchecked Sendable {
    internal enum FreezeMode: Equatable {
        case none
        case candidate
        case engaged
    }

    internal struct Backend: Sendable {
        let currentLocation: @Sendable () -> CGPoint?
        let warp: @Sendable (CGPoint) -> Void
        let associate: @Sendable (Bool) -> Void
        let now: @Sendable () -> CFAbsoluteTime

        static let live = Backend(
            currentLocation: { CGEvent(source: nil)?.location },
            warp: { _ = CGWarpMouseCursorPosition($0) },
            associate: { _ = CGAssociateMouseAndMouseCursorPosition($0 ? 1 : 0) },
            now: { CFAbsoluteTimeGetCurrent() }
        )
    }

    internal static let warpKeepAliveInterval: TimeInterval = 0.08
    internal static let watchdogTimeout: TimeInterval = 0.35

    private var stateLock = os_unfair_lock_s()
    private var _mode: FreezeMode = .none
    private var _disassociated = false
    private var _anchorPoint: CGPoint?
    private var _lastActivityTime: CFAbsoluteTime = 0
    private var _lastWarpTime: CFAbsoluteTime = 0
    private var _eventTap: CFMachPort?
    private var _runLoop: CFRunLoop?
    private var _tapThread: Thread?
    private var _watchdogTimer: DispatchSourceTimer?
    private var _onCandidateClick: (@Sendable () -> Void)?

    private let backend: Backend
    private let watchdogQueue = DispatchQueue(label: "dev.gridness.touchy.cursor-watchdog")

    public convenience init() {
        self.init(backend: .live)
    }

    internal init(backend: Backend) {
        self.backend = backend
    }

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
        let frozen = (_mode != .none)
        os_unfair_lock_unlock(&stateLock)
        return frozen
    }

    internal var currentMode: FreezeMode {
        os_unfair_lock_lock(&stateLock)
        let mode = _mode
        os_unfair_lock_unlock(&stateLock)
        return mode
    }

    public func setOnCandidateClick(_ handler: (@Sendable () -> Void)?) {
        os_unfair_lock_lock(&stateLock)
        _onCandidateClick = handler
        os_unfair_lock_unlock(&stateLock)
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
                | (1 << CGEventType.rightMouseDown.rawValue)
                | (1 << CGEventType.rightMouseUp.rawValue)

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

            self.unfreeze()
            os_unfair_lock_lock(&self.stateLock)
            self._eventTap = nil
            self._runLoop = nil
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
        unfreeze()
        os_unfair_lock_lock(&stateLock)
        let runLoop = _runLoop
        _tapThread = nil
        os_unfair_lock_unlock(&stateLock)

        if let runLoop {
            CFRunLoopStop(runLoop)
        }
    }

    /// Captures the current Quartz pointer location on edge candidate touch-down.
    public func captureAnchor() {
        let point = backend.currentLocation()
        os_unfair_lock_lock(&stateLock)
        _anchorPoint = point
        os_unfair_lock_unlock(&stateLock)
    }

    public func clearAnchor() {
        unfreeze()
    }

    /// Captures the cursor anchor and holds pointer motion while a candidate crosses the deadzone,
    /// avoiding visible bump-and-snap-back. Physical clicks still pass through and release the hold.
    public func beginCandidateFreeze() {
        let point = backend.currentLocation()
        let now = backend.now()

        os_unfair_lock_lock(&stateLock)
        _mode = .candidate
        _anchorPoint = point
        _lastActivityTime = now
        _lastWarpTime = now
        _disassociated = true
        os_unfair_lock_unlock(&stateLock)

        backend.associate(false)
        if let point {
            backend.warp(point)
        }
    }

    /// Engages full pointer and click suppression pinned to the touch-down anchor.
    public func freezeAndWarpToAnchor() {
        let now = backend.now()
        os_unfair_lock_lock(&stateLock)
        var anchor = _anchorPoint
        os_unfair_lock_unlock(&stateLock)

        if anchor == nil {
            anchor = backend.currentLocation()
        }

        os_unfair_lock_lock(&stateLock)
        if _anchorPoint == nil {
            _anchorPoint = anchor
        }
        let target = _anchorPoint
        _mode = .engaged
        _lastActivityTime = now
        _lastWarpTime = now
        _disassociated = true
        os_unfair_lock_unlock(&stateLock)

        backend.associate(false)
        if let target {
            backend.warp(target)
        }
    }

    /// Refreshes watchdog timestamp on active touch frames and renews the hardware cursor pin
    /// well before macOS's ~250ms post-warp local-event suppression interval expires.
    public func touchHeartbeat() {
        let now = backend.now()
        var warpTarget: CGPoint?

        os_unfair_lock_lock(&stateLock)
        if _mode != .none {
            _lastActivityTime = now
            if let anchor = _anchorPoint, (now - _lastWarpTime) >= Self.warpKeepAliveInterval {
                _lastWarpTime = now
                warpTarget = anchor
            }
        }
        os_unfair_lock_unlock(&stateLock)

        if let warpTarget {
            backend.warp(warpTarget)
        }
    }

    public func unfreeze() {
        os_unfair_lock_lock(&stateLock)
        let wasFrozen = (_mode != .none)
        let wasDisassociated = _disassociated
        let shouldPinOnRelease = (_mode == .engaged)
        let anchor = _anchorPoint
        _mode = .none
        _anchorPoint = nil
        _disassociated = false
        os_unfair_lock_unlock(&stateLock)

        guard wasFrozen || wasDisassociated else {
            return
        }

        if shouldPinOnRelease, let anchor,
           let current = backend.currentLocation(),
           abs(current.x - anchor.x) > 0.5 || abs(current.y - anchor.y) > 0.5
        {
            backend.warp(anchor)
        }
        // Re-associate hardware cursor and immediately clear CGWarpMouseCursorPosition's
        // post-warp local-event suppression window so normal pointer movement resumes with zero lag.
        backend.associate(true)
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

        if evaluateEvent(type: type, location: event.location) {
            return Unmanaged.passUnretained(event)
        }
        return nil
    }

    /// Returns `true` to pass the event through, or `false` to suppress it.
    internal func evaluateEvent(type: CGEventType, location: CGPoint) -> Bool {
        let now = backend.now()
        var warpTarget: CGPoint?
        var shouldUnfreezeForClick = false
        var clickCallback: (@Sendable () -> Void)?

        os_unfair_lock_lock(&stateLock)
        switch _mode {
        case .none:
            os_unfair_lock_unlock(&stateLock)
            return true

        case .candidate:
            if type == .leftMouseDown || type == .rightMouseDown {
                shouldUnfreezeForClick = true
                clickCallback = _onCandidateClick
                os_unfair_lock_unlock(&stateLock)
            } else if type == .leftMouseUp || type == .rightMouseUp
                || type == .leftMouseDragged || type == .rightMouseDragged
                || type == .otherMouseDragged
            {
                os_unfair_lock_unlock(&stateLock)
                return true
            } else {
                if let anchor = _anchorPoint,
                   abs(location.x - anchor.x) > 0.5 || abs(location.y - anchor.y) > 0.5
                {
                    _lastWarpTime = now
                    warpTarget = anchor
                }
                os_unfair_lock_unlock(&stateLock)
                if let warpTarget {
                    backend.warp(warpTarget)
                }
                return false
            }

        case .engaged:
            if let anchor = _anchorPoint,
               abs(location.x - anchor.x) > 0.5 || abs(location.y - anchor.y) > 0.5
            {
                _lastWarpTime = now
                warpTarget = anchor
            }
            os_unfair_lock_unlock(&stateLock)
            if let warpTarget {
                backend.warp(warpTarget)
            }
            return false
        }

        if shouldUnfreezeForClick {
            unfreeze()
            clickCallback?()
        }
        return true
    }

    internal func checkWatchdog() {
        let now = backend.now()
        var timedOut = false

        os_unfair_lock_lock(&stateLock)
        if _mode != .none && (now - _lastActivityTime) > Self.watchdogTimeout {
            _mode = .none
            _anchorPoint = nil
            _disassociated = false
            timedOut = true
        }
        os_unfair_lock_unlock(&stateLock)

        if timedOut {
            backend.associate(true)
        }
    }

    private func startWatchdog() {
        stopWatchdog()
        let timer = DispatchSource.makeTimerSource(queue: watchdogQueue)
        timer.schedule(deadline: .now() + .milliseconds(150), repeating: .milliseconds(100))
        timer.setEventHandler { [weak self] in
            self?.checkWatchdog()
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
