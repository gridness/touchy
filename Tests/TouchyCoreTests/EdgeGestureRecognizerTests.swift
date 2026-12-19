import Testing
@testable import TouchyCore

@Suite("EdgeGestureRecognizer")
struct EdgeGestureRecognizerTests {
    private let geometry = TrackpadGeometry(widthMM: 122.0, heightMM: 74.0)

    private func contact(
        id: Int32 = 1,
        x: Double,
        y: Double,
        majorAxisMM: Double = 10.0,
        state: TouchContactState = .touching
    ) -> TouchSample {
        TouchSample(
            fingerID: id,
            x: x,
            y: y,
            majorAxisMM: majorAxisMM,
            minorAxisMM: 8.0,
            zTotal: 1.0,
            state: state
        )
    }

    @Test("Right edge upward slide engages after deadzone and emits positive deltas")
    func rightEdgeSlideUp() {
        let recognizer = EdgeGestureRecognizer(config: .defaultConfig, geometry: geometry)

        let e1 = recognizer.process(frame: TouchFrame(timestamp: 1.0, contacts: [contact(x: 0.96, y: 0.40, state: .makeTouch)]))
        #expect(e1 == [.candidateStarted(edge: .right)])

        // Small movement below deadzone stays candidate
        let e2 = recognizer.process(frame: TouchFrame(timestamp: 1.01, contacts: [contact(x: 0.96, y: 0.42)]))
        #expect(e2.isEmpty)

        // Cross deadzone (~0.04) along vertical axis -> engage
        let e3 = recognizer.process(frame: TouchFrame(timestamp: 1.02, contacts: [contact(x: 0.96, y: 0.46)]))
        #expect(e3 == [.engaged(edge: .right, action: .volume)])

        // Continue sliding up by +0.10 with default sensitivity 1.2 -> +0.12
        let e4 = recognizer.process(frame: TouchFrame(timestamp: 1.03, contacts: [contact(x: 0.96, y: 0.56)]))
        #expect(e4.count == 1)
        if case let .changed(edge, action, delta, total) = e4[0] {
            #expect(edge == .right)
            #expect(action == .volume)
            #expect(abs(delta - 0.12) < 0.0001)
            #expect(abs(total - 0.12) < 0.0001)
        } else {
            Issue.record("Expected .changed event, got \(e4)")
        }

        // Lift finger -> ended
        let e5 = recognizer.process(frame: TouchFrame(timestamp: 1.04, contacts: [contact(x: 0.96, y: 0.56, state: .breakTouch)]))
        #expect(e5 == [.ended(edge: .right, action: .volume)])
    }

    @Test("Left edge inverted slide flips delta sign")
    func leftEdgeInverted() {
        var config = TouchyConfig.defaultConfig
        config.setBinding(EdgeBinding(enabled: true, action: .brightness, sensitivity: 1.0, invert: true), for: .left)
        let recognizer = EdgeGestureRecognizer(config: config, geometry: geometry)

        _ = recognizer.process(frame: TouchFrame(timestamp: 1.0, contacts: [contact(x: 0.03, y: 0.50, state: .makeTouch)]))
        let engaged = recognizer.process(frame: TouchFrame(timestamp: 1.01, contacts: [contact(x: 0.03, y: 0.56)]))
        #expect(engaged == [.engaged(edge: .left, action: .brightness)])

        let moved = recognizer.process(frame: TouchFrame(timestamp: 1.02, contacts: [contact(x: 0.03, y: 0.66)]))
        if case let .changed(edge, action, delta, _) = moved.first {
            #expect(edge == .left)
            #expect(action == .brightness)
            #expect(abs(delta - (-0.10)) < 0.0001)
        } else {
            Issue.record("Expected .changed event, got \(moved)")
        }
    }

    @Test("Top edge works horizontally when bound and enabled")
    func topEdgeHorizontal() {
        var config = TouchyConfig.defaultConfig
        config.setBinding(EdgeBinding(enabled: true, action: .volume, sensitivity: 1.0, invert: false), for: .top)
        let recognizer = EdgeGestureRecognizer(config: config, geometry: geometry)

        let start = recognizer.process(frame: TouchFrame(timestamp: 1.0, contacts: [contact(x: 0.40, y: 0.95, state: .makeTouch)]))
        #expect(start == [.candidateStarted(edge: .top)])

        let engaged = recognizer.process(frame: TouchFrame(timestamp: 1.01, contacts: [contact(x: 0.46, y: 0.95)]))
        #expect(engaged == [.engaged(edge: .top, action: .volume)])

        let moved = recognizer.process(frame: TouchFrame(timestamp: 1.02, contacts: [contact(x: 0.56, y: 0.95)]))
        if case let .changed(edge, action, delta, _) = moved.first {
            #expect(edge == .top)
            #expect(action == .volume)
            #expect(abs(delta - 0.10) < 0.0001)
        } else {
            Issue.record("Expected .changed event, got \(moved)")
        }
    }

    @Test("Drifting from center into right edge never triggers")
    func centerDriftRejected() {
        let recognizer = EdgeGestureRecognizer(config: .defaultConfig, geometry: geometry)

        let e1 = recognizer.process(frame: TouchFrame(timestamp: 1.0, contacts: [contact(x: 0.50, y: 0.50, state: .makeTouch)]))
        #expect(e1.isEmpty)

        let e2 = recognizer.process(frame: TouchFrame(timestamp: 1.01, contacts: [contact(x: 0.96, y: 0.50)]))
        let e3 = recognizer.process(frame: TouchFrame(timestamp: 1.02, contacts: [contact(x: 0.96, y: 0.70)]))
        #expect(e2.isEmpty)
        #expect(e3.isEmpty)
    }

    @Test("Moving inward from right edge cancels candidate cleanly")
    func inwardMoveCancelsCandidate() {
        let recognizer = EdgeGestureRecognizer(config: .defaultConfig, geometry: geometry)

        let e1 = recognizer.process(frame: TouchFrame(timestamp: 1.0, contacts: [contact(x: 0.96, y: 0.50, state: .makeTouch)]))
        #expect(e1 == [.candidateStarted(edge: .right)])

        // Move sharply inward (horizontal) -> exceeds angle cone and strip
        let e2 = recognizer.process(frame: TouchFrame(timestamp: 1.01, contacts: [contact(x: 0.85, y: 0.51)]))
        #expect(e2 == [.candidateCancelled])

        // Subsequent vertical move stays rejected until lift
        let e3 = recognizer.process(frame: TouchFrame(timestamp: 1.02, contacts: [contact(x: 0.96, y: 0.75)]))
        #expect(e3.isEmpty)
    }

    @Test("Quick tap on edge cancels without engaging")
    func quickTapOnEdge() {
        let recognizer = EdgeGestureRecognizer(config: .defaultConfig, geometry: geometry)

        let e1 = recognizer.process(frame: TouchFrame(timestamp: 1.0, contacts: [contact(x: 0.96, y: 0.50, state: .makeTouch)]))
        #expect(e1 == [.candidateStarted(edge: .right)])

        let e2 = recognizer.process(frame: TouchFrame(timestamp: 1.02, contacts: []))
        #expect(e2 == [.candidateCancelled])
    }

    @Test("Corner margin rejects corner touches when both adjacent edges are active")
    func cornerZoneRejected() {
        var config = TouchyConfig.defaultConfig
        config.setBinding(EdgeBinding(enabled: true, action: .brightness, sensitivity: 1.0, invert: false), for: .top)
        let recognizer = EdgeGestureRecognizer(config: config, geometry: geometry)

        let e1 = recognizer.process(frame: TouchFrame(timestamp: 1.0, contacts: [contact(x: 0.97, y: 0.97, state: .makeTouch)]))
        #expect(e1.isEmpty)
    }

    @Test("Second finger aborts active slide and stays rejected until all fingers lift")
    func multiFingerAborts() {
        let recognizer = EdgeGestureRecognizer(config: .defaultConfig, geometry: geometry)

        _ = recognizer.process(frame: TouchFrame(timestamp: 1.0, contacts: [contact(id: 1, x: 0.96, y: 0.40, state: .makeTouch)]))
        let eng = recognizer.process(frame: TouchFrame(timestamp: 1.01, contacts: [contact(id: 1, x: 0.96, y: 0.47)]))
        #expect(eng == [.engaged(edge: .right, action: .volume)])

        // Second finger lands -> abort
        let aborted = recognizer.process(frame: TouchFrame(timestamp: 1.02, contacts: [
            contact(id: 1, x: 0.96, y: 0.48),
            contact(id: 2, x: 0.50, y: 0.50, state: .makeTouch),
        ]))
        #expect(aborted == [.ended(edge: .right, action: .volume)])

        // Lifting finger 2 while finger 1 remains stays rejected
        let stillRejected = recognizer.process(frame: TouchFrame(timestamp: 1.03, contacts: [
            contact(id: 1, x: 0.96, y: 0.60),
        ]))
        #expect(stillRejected.isEmpty)

        // Lifting all fingers resets to idle
        _ = recognizer.process(frame: TouchFrame(timestamp: 1.04, contacts: []))
        let fresh = recognizer.process(frame: TouchFrame(timestamp: 1.05, contacts: [contact(id: 3, x: 0.96, y: 0.40, state: .makeTouch)]))
        #expect(fresh == [.candidateStarted(edge: .right)])
    }

    @Test("Palm contact exceeding palmMaxAxisMM is rejected")
    func palmRejected() {
        let recognizer = EdgeGestureRecognizer(config: .defaultConfig, geometry: geometry)

        let e1 = recognizer.process(frame: TouchFrame(timestamp: 1.0, contacts: [
            contact(x: 0.96, y: 0.45, majorAxisMM: 28.0, state: .makeTouch),
        ]))
        #expect(e1.isEmpty)
    }

    @Test("Disabled global config never starts candidates")
    func disabledGlobalConfig() {
        var config = TouchyConfig.defaultConfig
        config.enabled = false
        let recognizer = EdgeGestureRecognizer(config: config, geometry: geometry)

        let e1 = recognizer.process(frame: TouchFrame(timestamp: 1.0, contacts: [contact(x: 0.96, y: 0.45, state: .makeTouch)]))
        #expect(e1.isEmpty)
    }

    @Test("Dynamic fingerID reclassification mid-slide does not abort gesture")
    func fingerIDReclassificationMidSlide() {
        let recognizer = EdgeGestureRecognizer(config: .defaultConfig, geometry: geometry)

        let e1 = recognizer.process(frame: TouchFrame(timestamp: 1.0, contacts: [contact(id: 3, x: 0.951, y: 0.531, state: .makeTouch)]))
        #expect(e1 == [.candidateStarted(edge: .right)])

        // Reclassify fingerID during candidate (observed on macOS 27.3: id 7 -> 12 -> 7)
        let e2 = recognizer.process(frame: TouchFrame(timestamp: 1.008, contacts: [contact(id: 12, x: 0.951, y: 0.545)]))
        #expect(e2.isEmpty)

        let e3 = recognizer.process(frame: TouchFrame(timestamp: 1.016, contacts: [contact(id: 3, x: 0.951, y: 0.580)]))
        #expect(e3 == [.engaged(edge: .right, action: .volume)])

        // Reclassify fingerID mid-slide (observed on macOS 27.3: id 3 -> 1 -> 2)
        let e4 = recognizer.process(frame: TouchFrame(timestamp: 1.024, contacts: [contact(id: 1, x: 0.949, y: 0.610)]))
        #expect(e4.count == 1)
        if case let .changed(edge, action, delta, _) = e4[0] {
            #expect(edge == .right)
            #expect(action == .volume)
            #expect(delta > 0)
        } else {
            Issue.record("Expected continuous .changed after fingerID reclassification, got \(e4)")
        }
    }

    @Test("Corner touch engages right edge when top edge is unbound, even with bezel roll-in")
    func topRightCornerEngagesWhenTopUnbound() {
        let recognizer = EdgeGestureRecognizer(config: .defaultConfig, geometry: geometry)

        let e1 = recognizer.process(frame: TouchFrame(timestamp: 1.0, contacts: [contact(id: 12, x: 1.000, y: 0.996, state: .makeTouch)]))
        #expect(e1 == [.candidateStarted(edge: .right)])

        // Real bezel roll-in from trace: (1.000, 0.996) -> (0.985, 0.961) (~1.8mm inward, dy=0.035 < 0.04)
        // Stays candidate instead of cancelling or engaging prematurely.
        let e2 = recognizer.process(frame: TouchFrame(timestamp: 1.02, contacts: [contact(id: 12, x: 0.985, y: 0.961)]))
        #expect(e2.isEmpty)

        // Continuing downward past primary deadzone (dy=0.041 >= 0.04, ~31.1 deg) engages.
        let e3 = recognizer.process(frame: TouchFrame(timestamp: 1.028, contacts: [contact(id: 12, x: 0.985, y: 0.955)]))
        #expect(e3 == [.engaged(edge: .right, action: .volume)])
    }

    @Test("Inward right-side touches around 10-13mm (x=0.894..0.913) do not engage with defaults")
    func inwardRightSideTouchesRejected() {
        let recognizer = EdgeGestureRecognizer(config: .defaultConfig, geometry: geometry)

        // Captured misfire #9: x=0.913 (10.6mm), 39.5 deg diagonal inward cursor swipe
        #expect(recognizer.process(frame: TouchFrame(timestamp: 1.0, contacts: [contact(id: 3, x: 0.913, y: 0.195, state: .makeTouch)])).isEmpty)
        #expect(recognizer.process(frame: TouchFrame(timestamp: 1.08, contacts: [contact(id: 3, x: 0.891, y: 0.239)])).isEmpty)
        _ = recognizer.process(frame: TouchFrame(timestamp: 1.10, contacts: []))

        // Captured misfire #10 / #14 / #15: x=0.894..0.899 (12.3..12.9mm) vertical slides
        for x in [0.899, 0.896, 0.894] {
            #expect(recognizer.process(frame: TouchFrame(timestamp: 2.0, contacts: [contact(x: x, y: 0.45, state: .makeTouch)])).isEmpty)
            #expect(recognizer.process(frame: TouchFrame(timestamp: 2.05, contacts: [contact(x: x, y: 0.52)])).isEmpty)
            _ = recognizer.process(frame: TouchFrame(timestamp: 2.10, contacts: []))
        }
    }

    @Test("Diagonal swipe does not engage before primary-axis deadzone even with custom wide strip")
    func diagonalSwipeRequiresPrimaryDeadzone() {
        var config = TouchyConfig.defaultConfig
        config.tuning.edgeWidth = 0.12
        let recognizer = EdgeGestureRecognizer(config: config, geometry: geometry)

        #expect(recognizer.process(frame: TouchFrame(timestamp: 1.0, contacts: [contact(x: 0.90, y: 0.50, state: .makeTouch)])) == [.candidateStarted(edge: .right)])
        // dx=-0.015 (phys 0.0247), dy=0.032 (phys 0.032): hypot=0.0404 >= 0.04, primary=0.032 < 0.04
        #expect(recognizer.process(frame: TouchFrame(timestamp: 1.02, contacts: [contact(x: 0.885, y: 0.532)])).isEmpty)
    }

    @Test("Candidate requires makeTouch from idle so mid-slide touching frame cannot re-arm")
    func touchingWithoutMakeTouchRejectedFromIdle() {
        let recognizer = EdgeGestureRecognizer(config: .defaultConfig, geometry: geometry)

        #expect(recognizer.process(frame: TouchFrame(timestamp: 1.0, contacts: [contact(x: 0.98, y: 0.50, state: .touching)])).isEmpty)
        #expect(recognizer.process(frame: TouchFrame(timestamp: 1.01, contacts: [contact(x: 0.98, y: 0.60, state: .touching)])).isEmpty)
    }

    @Test("Same pathIndex teleporting across trackpad aborts active gesture")
    func samePathIndexJumpAbortsActive() {
        let recognizer = EdgeGestureRecognizer(config: .defaultConfig, geometry: geometry)

        _ = recognizer.process(frame: TouchFrame(timestamp: 1.0, contacts: [contact(x: 0.98, y: 0.40, state: .makeTouch)]))
        #expect(recognizer.process(frame: TouchFrame(timestamp: 1.01, contacts: [contact(x: 0.98, y: 0.46)])) == [.engaged(edge: .right, action: .volume)])

        let jumped = recognizer.process(frame: TouchFrame(timestamp: 1.02, contacts: [contact(x: 0.50, y: 0.46)]))
        #expect(jumped == [.ended(edge: .right, action: .volume)])
    }

    @Test("cancelCandidate rejects candidate without affecting active gesture")
    func cancelCandidateOnlyCancelsCandidate() {
        let recognizer = EdgeGestureRecognizer(config: .defaultConfig, geometry: geometry)

        #expect(recognizer.process(frame: TouchFrame(timestamp: 1.0, contacts: [contact(x: 0.98, y: 0.40, state: .makeTouch)])) == [.candidateStarted(edge: .right)])
        #expect(recognizer.cancelCandidate() == [.candidateCancelled])
        #expect(recognizer.process(frame: TouchFrame(timestamp: 1.01, contacts: [contact(x: 0.98, y: 0.50)])).isEmpty)

        _ = recognizer.process(frame: TouchFrame(timestamp: 1.02, contacts: []))
        _ = recognizer.process(frame: TouchFrame(timestamp: 1.03, contacts: [contact(x: 0.98, y: 0.40, state: .makeTouch)]))
        #expect(recognizer.process(frame: TouchFrame(timestamp: 1.04, contacts: [contact(x: 0.98, y: 0.46)])) == [.engaged(edge: .right, action: .volume)])
        #expect(recognizer.cancelCandidate().isEmpty)
    }
}
