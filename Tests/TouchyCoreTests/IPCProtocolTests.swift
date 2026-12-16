import Foundation
import Testing
@testable import TouchyCore

@Suite("IPCProtocol")
struct IPCProtocolTests {
    @Test("Unix socket IPC roundtrip returns status snapshot")
    func socketRoundtrip() throws {
        // Keep socket path short (<104 bytes limit for sun_path)
        let sockURL = URL(fileURLWithPath: "/tmp/touchy-test-\(UInt32.random(in: 1000...999999)).sock")
        defer { try? FileManager.default.removeItem(at: sockURL) }

        let expected = AppStatusSnapshot(
            running: true,
            pid: 4242,
            version: TouchyConstants.version,
            enabled: true,
            accessibilityGranted: true,
            multitouchActive: true,
            trackpadConnected: true,
            surfaceWidthMM: 122.0,
            surfaceHeightMM: 74.0,
            configPath: "/tmp/config.json",
            config: .defaultConfig
        )

        let server = IPCServer(socketURL: sockURL) { req in
            switch req.command {
            case .status:
                return IPCResponse(ok: true, status: expected)
            case .reload:
                return IPCResponse(ok: true, message: "reloaded")
            case .quit:
                return IPCResponse(ok: true, message: "quitting")
            }
        }
        try server.start()
        defer { server.stop() }

        let statusResp = IPCClient.send(IPCRequest(command: .status), socketURL: sockURL)
        #expect(statusResp?.ok == true)
        #expect(statusResp?.status?.pid == 4242)
        #expect(statusResp?.status?.accessibilityGranted == true)
        #expect(statusResp?.status?.config == .defaultConfig)

        let reloadResp = IPCClient.send(IPCRequest(command: .reload), socketURL: sockURL)
        #expect(reloadResp?.ok == true)
        #expect(reloadResp?.message == "reloaded")
    }
}
