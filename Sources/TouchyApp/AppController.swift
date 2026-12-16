import AppKit
import Foundation
import TouchyCore

enum PopoverRoute: Equatable {
    case root
    case edge(TrackpadEdge)
    case settings
}

/// Thread-safe runtime state shared between the high-frequency HID gesture queue and the MainActor UI.
private final class GestureRuntime: @unchecked Sendable {
    let lock = NSLock()
    var config: TouchyConfig
    var accessibilityGranted: Bool = false
    var activeValue: Double?
    var activeEdge: TrackpadEdge?
    var activeActionID: ActionID?
    var lastHapticTime: CFAbsoluteTime = 0

    init(config: TouchyConfig) {
        self.config = config
    }
}

@MainActor
@Observable
final class AppController {
    var config: TouchyConfig
    var accessibilityGranted: Bool = false
    var multitouchActive: Bool = false
    var trackpadConnected: Bool = false
    var trackpadGeometry: TrackpadGeometry = .defaultMacBook
    var launchAtLogin: Bool = false
    var activeGestureEdge: TrackpadEdge?
    var route: PopoverRoute = .root
    var isNavigatingForward: Bool = true
    var lastError: String?

    private let configStore: ConfigStore
    private let actionRegistry: ActionRegistry
    private let recognizer: EdgeGestureRecognizer
    private let multitouchMonitor: MultitouchMonitor
    private let cursorFreezer: CursorFreezer
    private let hudController: EdgeHUDController
    private let runtime: GestureRuntime
    private var ipcServer: IPCServer?

    private let gestureQueue = DispatchQueue(label: "dev.gridness.touchy.gesture", qos: .userInteractive)
    private var accessibilityTimer: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var started = false

    init(configStore: ConfigStore = ConfigStore()) {
        self.configStore = configStore
        let loaded = (try? configStore.loadOrCreate()) ?? TouchyConfig.defaultConfig
        self.config = loaded
        self.actionRegistry = ActionRegistry(includeBuiltIns: true)
        self.recognizer = EdgeGestureRecognizer(config: loaded)
        self.multitouchMonitor = MultitouchMonitor()
        self.cursorFreezer = CursorFreezer()
        self.hudController = EdgeHUDController()
        self.runtime = GestureRuntime(config: loaded)
        self.launchAtLogin = LaunchAtLoginHelper.isEnabled
        if let geom = MultitouchMonitor.inspectBuiltInTrackpad() {
            self.trackpadGeometry = geom
            self.trackpadConnected = true
            self.recognizer.updateGeometry(geom)
        }
    }

    var configPath: String {
        configStore.url.path
    }

    func start() {
        guard !started else { return }
        started = true

        accessibilityGranted = AccessibilityHelper.isGranted
        runtime.lock.lock()
        runtime.accessibilityGranted = accessibilityGranted
        runtime.lock.unlock()

        startIPCServer()
        startConfigWatcher()
        installWorkspaceObservers()
        syncEngineState()
        startAccessibilityPolling()
    }

    func stop() {
        accessibilityTimer?.invalidate()
        accessibilityTimer = nil
        for obs in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
        workspaceObservers.removeAll()
        configStore.stopWatching()
        ipcServer?.stop()
        ipcServer = nil
        stopGestureEngine()
        hudController.hideImmediately()
        started = false
    }

    func mutateConfig(_ mutate: (inout TouchyConfig) -> Void) {
        var next = config
        mutate(&next)
        applyLocalConfig(next, persist: true)
    }

    func navigate(to next: PopoverRoute) {
        isNavigatingForward = (next != .root)
        route = next
    }

    func toggleEdgeQuick(_ edge: TrackpadEdge) {
        let binding = config.binding(for: edge)
        if binding.action == nil {
            navigate(to: .edge(edge))
            return
        }
        mutateConfig { cfg in
            var b = cfg.binding(for: edge)
            if !cfg.enabled {
                cfg.enabled = true
                b.enabled = true
            } else {
                b.enabled.toggle()
            }
            cfg.setBinding(b, for: edge)
        }
    }

    func reloadConfigFromDisk() {
        if let reloaded = try? configStore.load() {
            applyLocalConfig(reloaded, persist: false)
        }
    }

    func requestAccessibilityPermission() {
        _ = AccessibilityHelper.requestPermissionWithPrompt()
        AccessibilityHelper.openAccessibilitySettings()
        refreshAccessibilityStatus()
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLoginHelper.setEnabled(enabled)
            launchAtLogin = LaunchAtLoginHelper.isEnabled
            lastError = nil
        } catch {
            launchAtLogin = LaunchAtLoginHelper.isEnabled
            lastError = "Launch at Login failed: \(error.localizedDescription)"
        }
    }

    func revealConfigInFinder() {
        _ = try? configStore.loadOrCreate()
        NSWorkspace.shared.activateFileViewerSelecting([configStore.url])
    }

    func quitApp() {
        stop()
        NSApplication.shared.terminate(nil)
    }

    private func applyLocalConfig(_ next: TouchyConfig, persist: Bool) {
        config = next
        recognizer.updateConfig(next)
        runtime.lock.lock()
        runtime.config = next
        runtime.lock.unlock()

        if persist {
            do {
                try configStore.save(next, notify: true)
                lastError = nil
            } catch {
                lastError = "Save config failed: \(error.localizedDescription)"
            }
        }
        syncEngineState()
    }

    private func startConfigWatcher() {
        configStore.startWatching { [weak self] updated in
            Task { @MainActor [weak self] in
                self?.applyLocalConfig(updated, persist: false)
            }
        }
    }

    private func startIPCServer() {
        let server = IPCServer { [weak self] request in
            guard let self else {
                return IPCResponse(ok: false, message: "App shutting down")
            }
            switch request.command {
            case .status:
                let snapshot = self.makeStatusSnapshotThreadSafe()
                return IPCResponse(ok: true, status: snapshot)
            case .reload:
                if let reloaded = try? self.configStore.load() {
                    self.runtime.lock.lock()
                    self.runtime.config = reloaded
                    self.runtime.lock.unlock()
                    self.recognizer.updateConfig(reloaded)
                    Task { @MainActor [weak self] in
                        self?.applyLocalConfig(reloaded, persist: false)
                    }
                } else {
                    Task { @MainActor [weak self] in
                        self?.reloadConfigFromDisk()
                    }
                }
                return IPCResponse(ok: true, message: "Reloaded")
            case .quit:
                Task { @MainActor [weak self] in
                    self?.quitApp()
                }
                return IPCResponse(ok: true, message: "Quitting")
            }
        }
        do {
            try server.start()
            self.ipcServer = server
        } catch {
            lastError = "IPC server failed: \(error.localizedDescription)"
        }
    }

    private nonisolated func makeStatusSnapshotThreadSafe() -> AppStatusSnapshot {
        runtime.lock.lock()
        let cfg = runtime.config
        let ax = runtime.accessibilityGranted
        runtime.lock.unlock()

        let geom = multitouchMonitor.isTrackpadConnected
            ? multitouchMonitor.geometry
            : MultitouchMonitor.inspectBuiltInTrackpad()
        let connected = multitouchMonitor.isTrackpadConnected || geom != nil

        return AppStatusSnapshot(
            running: true,
            pid: ProcessInfo.processInfo.processIdentifier,
            version: TouchyConstants.version,
            enabled: cfg.enabled,
            accessibilityGranted: ax,
            multitouchActive: multitouchMonitor.isRunning && cursorFreezer.isTapActive,
            trackpadConnected: connected,
            surfaceWidthMM: geom?.widthMM,
            surfaceHeightMM: geom?.heightMM,
            configPath: configStore.url.path,
            config: cfg
        )
    }

    private func startAccessibilityPolling() {
        accessibilityTimer?.invalidate()
        accessibilityTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshAccessibilityStatus()
            }
        }
    }

    private func refreshAccessibilityStatus() {
        let granted = AccessibilityHelper.isGranted
        if granted != accessibilityGranted {
            accessibilityGranted = granted
            runtime.lock.lock()
            runtime.accessibilityGranted = granted
            runtime.lock.unlock()
            syncEngineState()
        } else if granted && config.enabled && (!multitouchActive || !cursorFreezer.isTapActive) {
            syncEngineState()
        }
    }

    private func installWorkspaceObservers() {
        let nc = NSWorkspace.shared.notificationCenter
        let sleepObs = nc.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.stopGestureEngine()
            }
        }
        let wakeObs = nc.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(600))
                self?.refreshAccessibilityStatus()
                self?.syncEngineState()
            }
        }
        workspaceObservers = [sleepObs, wakeObs]
    }

    private func syncEngineState() {
        guard config.enabled && accessibilityGranted else {
            stopGestureEngine()
            return
        }

        let tapOK = cursorFreezer.start()
        guard tapOK else {
            stopGestureEngine()
            return
        }

        if !multitouchMonitor.isRunning {
            let startedOK = multitouchMonitor.start { [weak self] frame in
                self?.handleTouchFrame(frame)
            }
            multitouchActive = startedOK
            trackpadConnected = multitouchMonitor.isTrackpadConnected
            if startedOK {
                trackpadGeometry = multitouchMonitor.geometry
                recognizer.updateGeometry(trackpadGeometry)
            }
        } else {
            multitouchActive = true
            trackpadConnected = multitouchMonitor.isTrackpadConnected
        }
    }

    private func stopGestureEngine() {
        multitouchMonitor.stop()
        _ = recognizer.reset()
        cursorFreezer.unfreeze()
        cursorFreezer.stop()
        multitouchActive = false
        activeGestureEdge = nil

        runtime.lock.lock()
        runtime.activeValue = nil
        runtime.activeEdge = nil
        runtime.activeActionID = nil
        runtime.lock.unlock()
    }

    private nonisolated func handleTouchFrame(_ frame: TouchFrame) {
        gestureQueue.async { [weak self] in
            guard let self else { return }
            self.cursorFreezer.touchHeartbeat()
            let events = self.recognizer.process(frame: frame)
            for event in events {
                self.processGestureEvent(event)
            }
        }
    }

    private nonisolated func processGestureEvent(_ event: EdgeGestureEvent) {
        switch event {
        case .candidateStarted:
            cursorFreezer.captureAnchor()

        case .candidateCancelled:
            cursorFreezer.clearAnchor()

        case let .engaged(edge, actionID):
            cursorFreezer.freezeAndWarpToAnchor()
            guard let action = actionRegistry.action(for: actionID) else { return }
            let baseline = action.readValue() ?? 0.5
            let initialResult = ActionUpdateResult(
                actionID: actionID,
                label: action.displayName,
                value: baseline,
                isMuted: actionID == .volume && baseline <= 0.001,
                symbolName: actionSymbol(actionID: actionID, value: baseline)
            )

            runtime.lock.lock()
            runtime.activeValue = baseline
            runtime.activeEdge = edge
            runtime.activeActionID = actionID
            let showHUD = runtime.config.feedback.showHUD
            runtime.lock.unlock()

            // Use DispatchQueue.main.async for strict FIFO ordering of engaged -> changed -> ended UI updates.
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.activeGestureEdge = edge
                    if showHUD {
                        self.hudController.show(edge: edge, result: initialResult)
                    }
                }
            }

        case let .changed(edge, actionID, delta, _):
            guard let action = actionRegistry.action(for: actionID) else { return }

            runtime.lock.lock()
            let previous = runtime.activeValue ?? action.readValue() ?? 0.5
            let target = min(max(previous + delta, 0.0), 1.0)
            runtime.activeValue = target
            let feedback = runtime.config.feedback
            runtime.lock.unlock()

            guard let result = action.setValue(target, previousValue: previous) else { return }

            let hitBound = result.hitLowerBound || result.hitUpperBound
            var shouldHaptic = false
            if hitBound && feedback.haptics {
                let now = CFAbsoluteTimeGetCurrent()
                runtime.lock.lock()
                if now - runtime.lastHapticTime > 0.18 {
                    runtime.lastHapticTime = now
                    shouldHaptic = true
                }
                runtime.lock.unlock()
            }

            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if shouldHaptic {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    }
                    if feedback.showHUD {
                        self.hudController.show(edge: edge, result: result)
                    }
                }
            }

        case .ended:
            cursorFreezer.unfreeze()
            runtime.lock.lock()
            runtime.activeValue = nil
            runtime.activeEdge = nil
            runtime.activeActionID = nil
            let showHUD = runtime.config.feedback.showHUD
            runtime.lock.unlock()

            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.activeGestureEdge = nil
                    if showHUD {
                        self.hudController.scheduleHide(delay: 0.75)
                    }
                }
            }
        }
    }

    private nonisolated func actionSymbol(actionID: ActionID, value: Double) -> String {
        switch actionID {
        case .volume:
            if value <= 0.001 { return "speaker.slash.fill" }
            if value < 0.34 { return "speaker.wave.1.fill" }
            if value < 0.67 { return "speaker.wave.2.fill" }
            return "speaker.wave.3.fill"
        case .brightness:
            return value < 0.35 ? "sun.min.fill" : "sun.max.fill"
        default:
            return actionID.symbolName
        }
    }
}
