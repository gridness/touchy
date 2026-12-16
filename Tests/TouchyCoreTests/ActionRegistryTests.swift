import Testing
@testable import TouchyCore

private final class DummyContinuousAction: ContinuousAction, @unchecked Sendable {
    let id = ActionID(rawValue: "dummy")
    let displayName = "Dummy"
    var value: Double = 0.5

    func readValue() -> Double? { value }

    func setValue(_ target: Double, previousValue: Double?) -> ActionUpdateResult? {
        value = min(max(target, 0), 1)
        return ActionUpdateResult(
            actionID: id,
            label: displayName,
            value: value,
            symbolName: "slider.horizontal.3"
        )
    }
}

@Suite("ActionRegistry")
struct ActionRegistryTests {
    @Test("Built-in registry contains volume and brightness")
    func builtInsRegistered() {
        let registry = ActionRegistry(includeBuiltIns: true)
        #expect(registry.action(for: .volume) != nil)
        #expect(registry.action(for: .brightness) != nil)
    }

    @Test("Extensible protocol allows registering custom actions")
    func customActionRegistration() {
        let registry = ActionRegistry(includeBuiltIns: false)
        let dummy = DummyContinuousAction()
        registry.register(dummy)

        let resolved = registry.action(for: ActionID(rawValue: "dummy"))
        #expect(resolved != nil)
        let result = resolved?.setValue(0.75, previousValue: 0.5)
        #expect(result?.value == 0.75)
    }
}
