import Foundation

public final class ConfigStore: @unchecked Sendable {
    public let url: URL

    private let lock = NSLock()
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var directoryDescriptor: Int32 = -1
    private var directorySource: DispatchSourceFileSystemObject?
    private var notificationObserver: NSObjectProtocol?
    private var lastLoadedData: Data?
    private var debounceWorkItem: DispatchWorkItem?
    private let watchQueue = DispatchQueue(label: "dev.gridness.touchy.config-watch")

    public init(url: URL = TouchyConstants.defaultConfigURL) {
        self.url = url
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder = enc
        self.decoder = JSONDecoder()
    }

    deinit {
        stopWatching()
    }

    /// Loads config from disk. Creates the default config file if it does not exist yet.
    public func loadOrCreate() throws -> TouchyConfig {
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) {
            let defaults = TouchyConfig.defaultConfig
            try save(defaults, notify: false)
            return defaults
        }
        return try load()
    }

    /// Loads config from disk without mutating files. Falls back to default if missing.
    public func load() throws -> TouchyConfig {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else {
            return TouchyConfig.defaultConfig
        }
        let data = try Data(contentsOf: url)
        let decoded = try decoder.decode(TouchyConfig.self, from: data)
        lock.lock()
        lastLoadedData = data
        lock.unlock()
        return decoded
    }

    public func save(_ config: TouchyConfig, notify: Bool = true) throws {
        let fm = FileManager.default
        let dir = url.deletingLastPathComponent()
        if !fm.fileExists(atPath: dir.path) {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        var data = try encoder.encode(config)
        data.append(0x0A) // trailing newline
        try data.write(to: url, options: .atomic)

        lock.lock()
        lastLoadedData = data
        lock.unlock()

        if notify {
            postConfigChangedNotification()
        }
    }

    @discardableResult
    public func update(notify: Bool = true, _ mutate: (inout TouchyConfig) throws -> Void) throws -> TouchyConfig {
        var current = try loadOrCreate()
        try mutate(&current)
        try save(current, notify: notify)
        return current
    }

    public func postConfigChangedNotification() {
        DistributedNotificationCenter.default().postNotificationName(
            TouchyConstants.configChangedNotification,
            object: url.path,
            userInfo: nil,
            deliverImmediately: true
        )
    }

    public func startWatching(onChange: @escaping @Sendable (TouchyConfig) -> Void) {
        stopWatching()

        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let fd = open(dir.path, O_EVTONLY)
        if fd >= 0 {
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd,
                eventMask: [.write, .rename, .delete, .extend],
                queue: watchQueue
            )
            source.setEventHandler { [weak self] in
                self?.scheduleReload(onChange: onChange)
            }
            source.setCancelHandler {
                close(fd)
            }
            lock.lock()
            directoryDescriptor = fd
            directorySource = source
            lock.unlock()
            source.resume()
        }

        let observer = DistributedNotificationCenter.default().addObserver(
            forName: TouchyConstants.configChangedNotification,
            object: url.path,
            queue: nil
        ) { [weak self] _ in
            self?.scheduleReload(onChange: onChange)
        }

        lock.lock()
        notificationObserver = observer
        lock.unlock()
    }

    public func stopWatching() {
        lock.lock()
        let source = directorySource
        directorySource = nil
        directoryDescriptor = -1
        let observer = notificationObserver
        notificationObserver = nil
        debounceWorkItem?.cancel()
        debounceWorkItem = nil
        lock.unlock()

        source?.cancel()
        if let observer {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
    }

    private func scheduleReload(onChange: @escaping @Sendable (TouchyConfig) -> Void) {
        watchQueue.async { [weak self] in
            guard let self else { return }
            self.lock.lock()
            self.debounceWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                self?.reloadIfChanged(onChange: onChange)
            }
            self.debounceWorkItem = item
            self.lock.unlock()
            self.watchQueue.asyncAfter(deadline: .now() + .milliseconds(40), execute: item)
        }
    }

    private func reloadIfChanged(onChange: @escaping @Sendable (TouchyConfig) -> Void) {
        guard let data = try? Data(contentsOf: url) else {
            return
        }
        lock.lock()
        let unchanged = (data == lastLoadedData)
        lock.unlock()
        guard !unchanged else { return }

        guard let config = try? decoder.decode(TouchyConfig.self, from: data) else {
            return
        }
        lock.lock()
        lastLoadedData = data
        lock.unlock()
        onChange(config)
    }
}
