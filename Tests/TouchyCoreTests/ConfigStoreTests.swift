import Foundation
import Testing
@testable import TouchyCore

@Suite("ConfigStore")
struct ConfigStoreTests {
    @Test("Default config binds right to volume and left to brightness")
    func defaultBindings() {
        let cfg = TouchyConfig.defaultConfig
        #expect(cfg.enabled == true)
        #expect(cfg.binding(for: .right).enabled == true)
        #expect(cfg.binding(for: .right).action == .volume)
        #expect(cfg.binding(for: .left).enabled == true)
        #expect(cfg.binding(for: .left).action == .brightness)
        #expect(cfg.binding(for: .top).enabled == false)
        #expect(cfg.binding(for: .top).action == nil)
        #expect(cfg.binding(for: .bottom).enabled == false)
        #expect(cfg.binding(for: .bottom).action == nil)
    }

    @Test("Save and load roundtrip persists custom bindings and tuning")
    func saveAndLoadRoundtrip() throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("touchy-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let url = tmpDir.appendingPathComponent("config.json")
        let store = ConfigStore(url: url)

        let created = try store.loadOrCreate()
        #expect(created == TouchyConfig.defaultConfig)
        #expect(FileManager.default.fileExists(atPath: url.path))

        let updated = try store.update(notify: false) { cfg in
            cfg.setBinding(EdgeBinding(enabled: true, action: .volume, sensitivity: 2.0, invert: true), for: .top)
            cfg.tuning.edgeWidth = 0.12
            cfg.feedback.haptics = false
        }
        let reloaded = try store.load()
        #expect(reloaded == updated)
        #expect(reloaded.binding(for: .top).action == .volume)
        #expect(reloaded.binding(for: .top).invert == true)
        #expect(abs(reloaded.tuning.edgeWidth - 0.12) < 0.0001)
        #expect(reloaded.feedback.haptics == false)
    }

    @Test("Partial JSON decodes with sensible defaults")
    func partialJSONDecodes() throws {
        let json = """
        { "enabled": false }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(TouchyConfig.self, from: json)
        #expect(decoded.enabled == false)
        #expect(decoded.binding(for: .right).action == .volume)
        #expect(decoded.binding(for: .left).action == .brightness)
        #expect(abs(decoded.tuning.edgeWidth - 0.07) < 0.0001)
        #expect(abs(decoded.tuning.maxAngleDegrees - 32.0) < 0.0001)
    }

    @Test("Out-of-range tuning values in JSON are clamped on decode")
    func outOfRangeTuningClampedOnDecode() throws {
        let json = """
        {
          "tuning": {
            "edgeWidth": 0.95,
            "maxAngleDegrees": 90
          }
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(TouchyConfig.self, from: json)
        #expect(abs(decoded.tuning.edgeWidth - 0.20) < 0.0001)
        #expect(abs(decoded.tuning.maxAngleDegrees - 60.0) < 0.0001)
        #expect(abs(decoded.tuning.deadzone - 0.04) < 0.0001)
    }
}
