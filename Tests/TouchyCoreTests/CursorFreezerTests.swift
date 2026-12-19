import CoreGraphics
import Foundation
import Testing
@testable import TouchyCore

@Suite("CursorFreezer")
struct CursorFreezerTests {
    private final class MockClockAndCursor: @unchecked Sendable {
        let lock = NSLock()
        var now: CFAbsoluteTime = 100.0
        var location: CGPoint = CGPoint(x: 500, y: 300)
        var associations: [Bool] = []
        var warps: [CGPoint] = []
        var candidateClicks = 0

        func makeBackend() -> CursorFreezer.Backend {
            CursorFreezer.Backend(
                currentLocation: { [self] in
                    lock.lock(); defer { lock.unlock() }
                    return location
                },
                warp: { [self] point in
                    lock.lock(); defer { lock.unlock() }
                    warps.append(point)
                    location = point
                },
                associate: { [self] connected in
                    lock.lock(); defer { lock.unlock() }
                    associations.append(connected)
                },
                now: { [self] in
                    lock.lock(); defer { lock.unlock() }
                    return now
                }
            )
        }
    }

    @Test("Candidate freeze disassociates, pins anchor, suppresses mouseMoved, and releases on cancel")
    func candidateFreezeAndCancel() {
        let mock = MockClockAndCursor()
        let freezer = CursorFreezer(backend: mock.makeBackend())

        freezer.beginCandidateFreeze()
        #expect(freezer.isFrozen)
        #expect(freezer.currentMode == .candidate)
        #expect(mock.associations == [false])
        #expect(mock.warps == [CGPoint(x: 500, y: 300)])

        // mouseMoved at anchor is suppressed without redundant warp
        #expect(freezer.evaluateEvent(type: .mouseMoved, location: CGPoint(x: 500, y: 300)) == false)
        #expect(mock.warps.count == 1)

        // mouseMoved that slipped past anchor is suppressed and warped back
        #expect(freezer.evaluateEvent(type: .mouseMoved, location: CGPoint(x: 512, y: 305)) == false)
        #expect(mock.warps.count == 2)
        #expect(mock.warps.last == CGPoint(x: 500, y: 300))

        // Cancel candidate re-associates cleanly with no extra warp
        freezer.unfreeze()
        #expect(!freezer.isFrozen)
        #expect(mock.associations == [false, true])
        #expect(mock.warps.count == 2)
        #expect(freezer.evaluateEvent(type: .mouseMoved, location: CGPoint(x: 540, y: 320)) == true)
    }

    @Test("Physical click during candidate releases freeze, invokes callback, and passes through")
    func candidateClickPassesThroughAndReleases() {
        let mock = MockClockAndCursor()
        let freezer = CursorFreezer(backend: mock.makeBackend())
        freezer.setOnCandidateClick {
            mock.lock.lock()
            mock.candidateClicks += 1
            mock.lock.unlock()
        }

        freezer.beginCandidateFreeze()
        #expect(freezer.evaluateEvent(type: .leftMouseDown, location: CGPoint(x: 500, y: 300)) == true)
        #expect(!freezer.isFrozen)
        #expect(mock.associations == [false, true])
        #expect(mock.candidateClicks == 1)
    }

    @Test("Engaged freeze suppresses clicks, keeps anchor from candidate, and pins drift on release")
    func engagedFreezeSuppressesClicksAndPinsDrift() {
        let mock = MockClockAndCursor()
        let freezer = CursorFreezer(backend: mock.makeBackend())

        freezer.beginCandidateFreeze()
        mock.location = CGPoint(x: 520, y: 340) // simulated drift before promote
        freezer.freezeAndWarpToAnchor()

        #expect(freezer.currentMode == .engaged)
        #expect(mock.warps.last == CGPoint(x: 500, y: 300))
        #expect(freezer.evaluateEvent(type: .leftMouseDown, location: CGPoint(x: 500, y: 300)) == false)
        #expect(freezer.evaluateEvent(type: .leftMouseUp, location: CGPoint(x: 500, y: 300)) == false)

        // Simulate cursor drifting right before unfreeze
        mock.location = CGPoint(x: 505, y: 300)
        freezer.unfreeze()
        #expect(mock.warps.last == CGPoint(x: 500, y: 300))
        #expect(mock.associations.last == true)
    }

    @Test("touchHeartbeat renews warp keep-alive only after interval elapses")
    func heartbeatRenewsWarpKeepAlive() {
        let mock = MockClockAndCursor()
        let freezer = CursorFreezer(backend: mock.makeBackend())

        freezer.beginCandidateFreeze()
        freezer.freezeAndWarpToAnchor()
        let initialWarps = mock.warps.count

        // 8ms later: below 80ms keep-alive interval, no warp
        mock.now += 0.008
        freezer.touchHeartbeat()
        #expect(mock.warps.count == initialWarps)

        // Past 80ms interval: renews warp keep-alive
        mock.now = 100.081
        freezer.touchHeartbeat()
        #expect(mock.warps.count == initialWarps + 1)
        #expect(mock.warps.last == CGPoint(x: 500, y: 300))

        // Immediately after: no redundant warp
        mock.now += 0.02
        freezer.touchHeartbeat()
        #expect(mock.warps.count == initialWarps + 1)
    }

    @Test("Watchdog timeout clears freeze and re-associates cursor")
    func watchdogTimeoutReassociates() {
        let mock = MockClockAndCursor()
        let freezer = CursorFreezer(backend: mock.makeBackend())

        freezer.freezeAndWarpToAnchor()
        mock.now += 0.30
        freezer.checkWatchdog()
        #expect(freezer.isFrozen)
        #expect(mock.associations == [false])

        mock.now += 0.10 // total 0.40s > 0.35s
        freezer.checkWatchdog()
        #expect(!freezer.isFrozen)
        #expect(mock.associations == [false, true])
    }
}
