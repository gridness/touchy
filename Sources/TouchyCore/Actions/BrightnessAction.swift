import CMultitouchSupport
import CoreGraphics
import Foundation

public final class BrightnessAction: ContinuousAction, @unchecked Sendable {
    public let id: ActionID = .brightness
    public let displayName: String = "Brightness"

    public init() {}

    public func readValue() -> Double? {
        guard let displayID = builtInDisplayID() else { return nil }
        var brightness: Float = 0
        guard touchy_ds_get_brightness(displayID, &brightness) else {
            return nil
        }
        return Double(brightness)
    }

    public func setValue(_ target: Double, previousValue: Double?) -> ActionUpdateResult? {
        guard let displayID = builtInDisplayID() else { return nil }
        guard touchy_ds_can_change_brightness(displayID) else { return nil }

        let clamped = min(max(target, 0.0), 1.0)
        let prev = previousValue ?? readValue() ?? clamped

        guard touchy_ds_set_brightness(displayID, Float(clamped)) else {
            return nil
        }

        let hitLow = clamped <= 0.001 && prev > 0.001
        let hitHigh = clamped >= 0.999 && prev < 0.999

        return ActionUpdateResult(
            actionID: id,
            label: displayName,
            value: clamped,
            isMuted: false,
            symbolName: clamped < 0.35 ? "sun.min.fill" : "sun.max.fill",
            hitLowerBound: hitLow,
            hitUpperBound: hitHigh
        )
    }

    private func builtInDisplayID() -> CGDirectDisplayID? {
        var displayCount: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &displayCount) == .success, displayCount > 0 else {
            return nil
        }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        guard CGGetOnlineDisplayList(displayCount, &displays, &displayCount) == .success else {
            return nil
        }
        for id in displays where CGDisplayIsBuiltin(id) != 0 {
            return id
        }
        return nil
    }
}
