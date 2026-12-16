import Darwin
import Foundation

public struct IPCRequest: Codable, Sendable {
    public enum Command: String, Codable, Sendable {
        case status
        case reload
        case quit
    }

    public let command: Command

    public init(command: Command) {
        self.command = command
    }
}

public struct AppStatusSnapshot: Codable, Sendable {
    public let running: Bool
    public let pid: Int32?
    public let version: String
    public let enabled: Bool
    public let accessibilityGranted: Bool
    public let multitouchActive: Bool
    public let trackpadConnected: Bool
    public let surfaceWidthMM: Double?
    public let surfaceHeightMM: Double?
    public let configPath: String
    public let config: TouchyConfig

    public init(
        running: Bool,
        pid: Int32?,
        version: String,
        enabled: Bool,
        accessibilityGranted: Bool,
        multitouchActive: Bool,
        trackpadConnected: Bool,
        surfaceWidthMM: Double?,
        surfaceHeightMM: Double?,
        configPath: String,
        config: TouchyConfig
    ) {
        self.running = running
        self.pid = pid
        self.version = version
        self.enabled = enabled
        self.accessibilityGranted = accessibilityGranted
        self.multitouchActive = multitouchActive
        self.trackpadConnected = trackpadConnected
        self.surfaceWidthMM = surfaceWidthMM
        self.surfaceHeightMM = surfaceHeightMM
        self.configPath = configPath
        self.config = config
    }
}

public struct IPCResponse: Codable, Sendable {
    public let ok: Bool
    public let message: String?
    public let status: AppStatusSnapshot?

    public init(ok: Bool, message: String? = nil, status: AppStatusSnapshot? = nil) {
        self.ok = ok
        self.message = message
        self.status = status
    }
}

private func makeUnixAddress(path: String) -> (sockaddr_un, socklen_t)? {
    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let bytes = Array(path.utf8)
    let maxLen = MemoryLayout.size(ofValue: addr.sun_path) - 1
    guard bytes.count <= maxLen else { return nil }

    withUnsafeMutableBytes(of: &addr.sun_path) { rawBuf in
        rawBuf.initializeMemory(as: UInt8.self, repeating: 0)
        for (idx, b) in bytes.enumerated() {
            rawBuf[idx] = b
        }
    }
    let len = socklen_t(MemoryLayout<sockaddr_un>.offset(of: \sockaddr_un.sun_path)! + bytes.count + 1)
    return (addr, len)
}

public final class IPCServer: @unchecked Sendable {
    public typealias Handler = @Sendable (IPCRequest) -> IPCResponse

    private let socketURL: URL
    private let handler: Handler
    private let queue = DispatchQueue(label: "dev.gridness.touchy.ipc-server", qos: .utility)
    private let lock = NSLock()
    private var listenFD: Int32 = -1
    private var acceptSource: DispatchSourceRead?

    public init(socketURL: URL = TouchyConstants.ipcSocketURL, handler: @escaping Handler) {
        self.socketURL = socketURL
        self.handler = handler
    }

    deinit {
        stop()
    }

    public func start() throws {
        stop()

        let dir = socketURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        unlink(socketURL.path)

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }

        // Set O_NONBLOCK for DispatchSource accept
        let flags = fcntl(fd, F_GETFL, 0)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)

        guard let (addrInit, addrLen) = makeUnixAddress(path: socketURL.path) else {
            close(fd)
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(ENAMETOOLONG))
        }
        var addr = addrInit

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.bind(fd, sockPtr, addrLen)
            }
        }
        guard bindResult == 0 else {
            let err = errno
            close(fd)
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(err))
        }

        chmod(socketURL.path, 0o600)

        guard listen(fd, 8) == 0 else {
            let err = errno
            close(fd)
            unlink(socketURL.path)
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(err))
        }

        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in
            self?.acceptPendingConnections(listenFD: fd)
        }
        source.setCancelHandler {
            close(fd)
        }

        lock.lock()
        listenFD = fd
        acceptSource = source
        lock.unlock()

        source.resume()
    }

    public func stop() {
        lock.lock()
        let source = acceptSource
        acceptSource = nil
        listenFD = -1
        lock.unlock()

        source?.cancel()
        unlink(socketURL.path)
    }

    private func acceptPendingConnections(listenFD: Int32) {
        while true {
            var clientAddr = sockaddr_un()
            var clientLen = socklen_t(MemoryLayout<sockaddr_un>.size)
            let clientFD = withUnsafeMutablePointer(to: &clientAddr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                    accept(listenFD, sockPtr, &clientLen)
                }
            }
            if clientFD < 0 {
                break
            }
            handleClient(fd: clientFD)
        }
    }

    private func handleClient(fd: Int32) {
        defer { close(fd) }

        // On macOS, accepted sockets inherit O_NONBLOCK from the listening socket.
        // Clear it so SO_RCVTIMEO / SO_SNDTIMEO govern blocking I/O properly.
        let cflags = fcntl(fd, F_GETFL, 0)
        if cflags >= 0 {
            _ = fcntl(fd, F_SETFL, cflags & ~O_NONBLOCK)
        }

        var timeout = timeval(tv_sec: 1, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        var buffer = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        while buffer.count < 65_536 {
            let n = read(fd, &chunk, chunk.count)
            if n < 0 && errno == EINTR { continue }
            if n <= 0 { break }
            buffer.append(chunk, count: n)
            if chunk[0..<n].contains(0x0A) { break }
        }

        let response: IPCResponse
        if let request = try? JSONDecoder().decode(IPCRequest.self, from: buffer) {
            response = handler(request)
        } else {
            response = IPCResponse(ok: false, message: "Invalid IPC request")
        }

        if var out = try? JSONEncoder().encode(response) {
            out.append(0x0A)
            out.withUnsafeBytes { raw in
                guard let base = raw.baseAddress else { return }
                var written = 0
                while written < out.count {
                    let n = write(fd, base.advanced(by: written), out.count - written)
                    if n <= 0 { break }
                    written += n
                }
            }
        }
    }
}

public enum IPCClient {
    public static func send(
        _ request: IPCRequest,
        socketURL: URL = TouchyConstants.ipcSocketURL,
        timeoutSeconds: Double = 0.75
    ) -> IPCResponse? {
        guard FileManager.default.fileExists(atPath: socketURL.path) else {
            return nil
        }

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }

        let sec = Int(timeoutSeconds)
        let usec = Int32((timeoutSeconds - Double(sec)) * 1_000_000)
        var timeout = timeval(tv_sec: sec, tv_usec: usec)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        guard let (addrInit, addrLen) = makeUnixAddress(path: socketURL.path) else {
            return nil
        }
        var addr = addrInit

        let connected = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.connect(fd, sockPtr, addrLen)
            }
        }
        guard connected == 0 else { return nil }

        guard var payload = try? JSONEncoder().encode(request) else { return nil }
        payload.append(0x0A)
        let sendOK: Bool = payload.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return false }
            var written = 0
            while written < payload.count {
                let n = write(fd, base.advanced(by: written), payload.count - written)
                if n <= 0 { return false }
                written += n
            }
            return true
        }
        guard sendOK else { return nil }

        var responseData = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        while responseData.count < 262_144 {
            let n = read(fd, &chunk, chunk.count)
            if n <= 0 { break }
            responseData.append(chunk, count: n)
            if chunk[0..<n].contains(0x0A) { break }
        }
        return try? JSONDecoder().decode(IPCResponse.self, from: responseData)
    }
}
