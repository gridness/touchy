import Foundation

public struct ActionUpdateResult: Sendable, Equatable {
    public let actionID: ActionID
    public let label: String
    public let value: Double
    public let isMuted: Bool
    public let symbolName: String
    public let hitLowerBound: Bool
    public let hitUpperBound: Bool

    public init(
        actionID: ActionID,
        label: String,
        value: Double,
        isMuted: Bool = false,
        symbolName: String,
        hitLowerBound: Bool = false,
        hitUpperBound: Bool = false
    ) {
        self.actionID = actionID
        self.label = label
        self.value = min(max(value, 0.0), 1.0)
        self.isMuted = isMuted
        self.symbolName = symbolName
        self.hitLowerBound = hitLowerBound
        self.hitUpperBound = hitUpperBound
    }
}

/// Extensible protocol for any continuous 0...1 slider action bound to a trackpad edge.
public protocol ContinuousAction: AnyObject, Sendable {
    var id: ActionID { get }
    var displayName: String { get }

    /// Reads the current normalized value in 0.0...1.0, or nil if unavailable.
    func readValue() -> Double?

    /// Sets the normalized value in 0.0...1.0 and returns the resulting display state.
    func setValue(_ target: Double, previousValue: Double?) -> ActionUpdateResult?
}

public final class ActionRegistry: @unchecked Sendable {
    private let lock = NSLock()
    private var actions: [ActionID: any ContinuousAction] = [:]

    public init(includeBuiltIns: Bool = true) {
        if includeBuiltIns {
            register(VolumeAction())
            register(BrightnessAction())
        }
    }

    public func register(_ action: any ContinuousAction) {
        lock.lock()
        actions[action.id] = action
        lock.unlock()
    }

    public func action(for id: ActionID) -> (any ContinuousAction)? {
        lock.lock()
        let act = actions[id]
        lock.unlock()
        return act
    }

    public var registeredIDs: [ActionID] {
        lock.lock()
        let keys = Array(actions.keys)
        lock.unlock()
        return keys.sorted { $0.rawValue < $1.rawValue }
    }
}
