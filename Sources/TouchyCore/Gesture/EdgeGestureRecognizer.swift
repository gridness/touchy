import Foundation

public final class EdgeGestureRecognizer: @unchecked Sendable {
    public enum State: Equatable, Sendable {
        case idle
        case candidate(
            pathIndex: Int32,
            edge: TrackpadEdge,
            action: ActionID,
            binding: EdgeBinding,
            startX: Double,
            startY: Double,
            lastX: Double,
            lastY: Double
        )
        case active(
            pathIndex: Int32,
            edge: TrackpadEdge,
            action: ActionID,
            binding: EdgeBinding,
            lastX: Double,
            lastY: Double,
            lastPrimary: Double,
            totalDelta: Double
        )
        case rejected
    }

    private let lock = NSLock()
    private var config: TouchyConfig
    private var geometry: TrackpadGeometry
    private var state: State = .idle

    public init(config: TouchyConfig, geometry: TrackpadGeometry = .defaultMacBook) {
        self.config = config
        self.geometry = geometry
    }

    public var currentState: State {
        lock.lock()
        let s = state
        lock.unlock()
        return s
    }

    public func updateConfig(_ newConfig: TouchyConfig) {
        lock.lock()
        config = newConfig
        lock.unlock()
    }

    public func updateGeometry(_ newGeometry: TrackpadGeometry) {
        lock.lock()
        geometry = newGeometry
        lock.unlock()
    }

    @discardableResult
    public func reset() -> [EdgeGestureEvent] {
        lock.lock()
        defer { lock.unlock() }
        return abortActiveOrCandidateLocked(nextState: .idle)
    }

    /// Rejects an in-progress candidate without affecting an already engaged slide or idle state.
    @discardableResult
    public func cancelCandidate() -> [EdgeGestureEvent] {
        lock.lock()
        defer { lock.unlock() }
        guard case .candidate = state else {
            return []
        }
        state = .rejected
        return [.candidateCancelled]
    }

    public func process(frame: TouchFrame) -> [EdgeGestureEvent] {
        lock.lock()
        defer { lock.unlock() }

        let activeContacts = frame.contacts.filter { $0.state.isActiveContact }

        // All fingers lifted: return to idle
        if activeContacts.isEmpty {
            return abortActiveOrCandidateLocked(nextState: .idle)
        }

        // Multi-finger contact (>1 finger): abort and reject until all fingers lift
        if activeContacts.count > 1 {
            return abortActiveOrCandidateLocked(nextState: .rejected)
        }

        let contact = activeContacts[0]
        let tuning = config.tuning

        // Palm rejection
        if contact.majorAxisMM > tuning.palmMaxAxisMM {
            return abortActiveOrCandidateLocked(nextState: .rejected)
        }

        switch state {
        case .rejected:
            return []

        case .idle:
            guard config.enabled else {
                state = .rejected
                return []
            }
            // Only fresh touch-downs can arm an edge candidate; a mid-slide `.touching` frame
            // after a momentary contact drop stays rejected until lift.
            guard contact.state == .makeTouch else {
                state = .rejected
                return []
            }
            if let (edge, binding, action) = matchActiveEdgeLocked(x: contact.x, y: contact.y) {
                state = .candidate(
                    pathIndex: contact.pathIndex,
                    edge: edge,
                    action: action,
                    binding: binding,
                    startX: contact.x,
                    startY: contact.y,
                    lastX: contact.x,
                    lastY: contact.y
                )
                return [.candidateStarted(edge: edge)]
            } else {
                // Started outside an active edge strip: reject until lift so center->edge drift never triggers
                state = .rejected
                return []
            }

        case let .candidate(pathIndex, edge, action, binding, startX, startY, lastX, lastY):
            // Track persistent pathIndex with position-continuity fallback (never volatile fingerID,
            // which Apple firmware reclassifies mid-slide).
            guard isSameContact(contact, expectedPathIndex: pathIndex, lastX: lastX, lastY: lastY) else {
                return abortActiveOrCandidateLocked(nextState: .rejected)
            }

            let dx = contact.x - startX
            let dy = contact.y - startY
            let aspect = geometry.aspectRatio
            let physDX = dx * aspect
            let physDY = dy

            let primaryPhys = edge.isVertical ? abs(physDY) : abs(physDX)
            let crossPhys = edge.isVertical ? abs(physDX) : abs(physDY)

            // Early cancel if finger leaves the edge strip inward before engaging
            if hasEscapedEdgeStripLocked(edge: edge, x: contact.x, y: contact.y) {
                return abortActiveOrCandidateLocked(nextState: .rejected)
            }

            // Deadzone measured in physical-height-normalized units (~3mm at 0.04 on MacBook)
            let deadzonePhys = tuning.deadzone
            let angleDegrees = (primaryPhys > 0 || crossPhys > 0)
                ? atan2(crossPhys, primaryPhys) * 180.0 / .pi
                : 0.0

            // Cancel early on clear perpendicular movement (e.g. horizontal swipe inward from bezel)
            // without cutting off small bezel roll-in before primary travel reaches deadzone.
            if crossPhys >= deadzonePhys && angleDegrees > tuning.maxAngleDegrees {
                return abortActiveOrCandidateLocked(nextState: .rejected)
            }

            // Require travel along the edge axis itself before engaging.
            guard primaryPhys >= deadzonePhys else {
                state = .candidate(
                    pathIndex: contact.pathIndex,
                    edge: edge,
                    action: action,
                    binding: binding,
                    startX: startX,
                    startY: startY,
                    lastX: contact.x,
                    lastY: contact.y
                )
                return []
            }

            if angleDegrees <= tuning.maxAngleDegrees {
                let currentPrimary = edge.isVertical ? contact.y : contact.x
                state = .active(
                    pathIndex: contact.pathIndex,
                    edge: edge,
                    action: action,
                    binding: binding,
                    lastX: contact.x,
                    lastY: contact.y,
                    lastPrimary: currentPrimary,
                    totalDelta: 0.0
                )
                return [.engaged(edge: edge, action: action)]
            } else {
                return abortActiveOrCandidateLocked(nextState: .rejected)
            }

        case let .active(pathIndex, edge, action, binding, lastX, lastY, lastPrimary, totalDelta):
            guard isSameContact(contact, expectedPathIndex: pathIndex, lastX: lastX, lastY: lastY) else {
                return abortActiveOrCandidateLocked(nextState: .rejected)
            }

            let currentPrimary = edge.isVertical ? contact.y : contact.x
            let rawDelta = currentPrimary - lastPrimary
            let signedDelta = (binding.invert ? -rawDelta : rawDelta) * binding.sensitivity
            let newTotal = totalDelta + signedDelta

            state = .active(
                pathIndex: contact.pathIndex,
                edge: edge,
                action: action,
                binding: binding,
                lastX: contact.x,
                lastY: contact.y,
                lastPrimary: currentPrimary,
                totalDelta: newTotal
            )

            guard abs(signedDelta) > 0.0001 else {
                return []
            }
            return [.changed(edge: edge, action: action, delta: signedDelta, totalDelta: newTotal)]
        }
    }

    private func isSameContact(_ contact: TouchSample, expectedPathIndex: Int32, lastX: Double, lastY: Double) -> Bool {
        guard contact.state != .makeTouch else {
            return false
        }
        let step = hypot(contact.x - lastX, contact.y - lastY)
        if contact.pathIndex == expectedPathIndex {
            return step < 0.20
        }
        // Fallback: if firmware reassigns pathIndex without lifting a single finger,
        // accept continuous nearby positions rather than aborting mid-slide.
        return step < 0.12
    }

    private func abortActiveOrCandidateLocked(nextState: State) -> [EdgeGestureEvent] {
        let previous = state
        state = nextState
        switch previous {
        case let .active(_, edge, action, _, _, _, _, _):
            return [.ended(edge: edge, action: action)]
        case .candidate:
            return [.candidateCancelled]
        case .idle, .rejected:
            return []
        }
    }

    private func edgeThresholdsLocked() -> (widthX: Double, widthY: Double, corner: Double) {
        let widthX = config.tuning.edgeWidth
        let widthY = min(config.tuning.edgeWidth * geometry.aspectRatio, 0.30)
        let corner = config.tuning.cornerMargin
        return (widthX, widthY, corner)
    }

    private func matchActiveEdgeLocked(x: Double, y: Double) -> (TrackpadEdge, EdgeBinding, ActionID)? {
        let (widthX, widthY, corner) = edgeThresholdsLocked()

        // Apply corner exclusion only on corners shared with another active perpendicular edge.
        let topActive = config.binding(for: .top).isActive
        let bottomActive = config.binding(for: .bottom).isActive
        let leftActive = config.binding(for: .left).isActive
        let rightActive = config.binding(for: .right).isActive

        let minY = bottomActive ? corner : 0.0
        let maxY = topActive ? (1.0 - corner) : 1.0
        let minX = leftActive ? corner : 0.0
        let maxX = rightActive ? (1.0 - corner) : 1.0

        let inVerticalSpan = y >= minY && y <= maxY
        let inHorizontalSpan = x >= minX && x <= maxX

        let candidates: [(TrackpadEdge, Bool)] = [
            (.left, leftActive && x <= widthX && inVerticalSpan),
            (.right, rightActive && x >= (1.0 - widthX) && inVerticalSpan),
            (.bottom, bottomActive && y <= widthY && inHorizontalSpan),
            (.top, topActive && y >= (1.0 - widthY) && inHorizontalSpan),
        ]

        for (edge, matches) in candidates where matches {
            let binding = config.binding(for: edge)
            if binding.enabled, let action = binding.action {
                return (edge, binding, action)
            }
        }
        return nil
    }

    private func hasEscapedEdgeStripLocked(edge: TrackpadEdge, x: Double, y: Double) -> Bool {
        let (widthX, widthY, _) = edgeThresholdsLocked()
        let tolerance = 1.20
        switch edge {
        case .left:
            return x > widthX * tolerance
        case .right:
            return x < 1.0 - (widthX * tolerance)
        case .bottom:
            return y > widthY * tolerance
        case .top:
            return y < 1.0 - (widthY * tolerance)
        }
    }
}
