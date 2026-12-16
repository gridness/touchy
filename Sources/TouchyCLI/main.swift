import AppKit
import Darwin
import Foundation
import TouchyCore

struct CLIError: Error, CustomStringConvertible {
    let message: String
    init(_ message: String) { self.message = message }
    var description: String { message }
}

final class MonitorStopper: @unchecked Sendable {
    static let shared = MonitorStopper()
    let semaphore = DispatchSemaphore(value: 0)
    func signalStop() {
        semaphore.signal()
    }
}

func printUsage() {
    let text = """
    touchy \(TouchyConstants.version) - macOS trackpad edge slider controller

    Usage:
      touchy status [--json]
      touchy enable [left|right|top|bottom]
      touchy disable [left|right|top|bottom]
      touchy toggle [left|right|top|bottom]
      touchy bind <edge> <volume|brightness> [--sensitivity <0.2..3.0>] [--invert|--no-invert] [--disabled]
      touchy unbind <edge>
      touchy config [path|show|get <key>|set <key> <value>|reset]
      touchy start
      touchy quit
      touchy monitor [--raw]
      touchy completions <bash|zsh|fish>
      touchy --version | --help

    Config keys for `config get/set`:
      enabled
      tuning.edgeWidth | tuning.cornerMargin | tuning.deadzone | tuning.maxAngleDegrees | tuning.palmMaxAxisMM
      feedback.showHUD | feedback.haptics
      edges.<edge>.enabled | edges.<edge>.action | edges.<edge>.sensitivity | edges.<edge>.invert
    """
    print(text)
}

func parseEdge(_ raw: String) throws -> TrackpadEdge {
    guard let edge = TrackpadEdge(rawValue: raw.lowercased()) else {
        throw CLIError("Invalid edge '\(raw)'. Expected one of: left, right, top, bottom.")
    }
    return edge
}

func parseAction(_ raw: String) throws -> ActionID {
    let id = ActionID(rawValue: raw.lowercased())
    guard ActionID.builtIn.contains(id) else {
        let supported = ActionID.builtIn.map(\.rawValue).joined(separator: ", ")
        throw CLIError("Unknown action '\(raw)'. Supported actions: \(supported).")
    }
    return id
}

func parseBool(_ raw: String) throws -> Bool {
    switch raw.lowercased() {
    case "true", "1", "yes", "on": return true
    case "false", "0", "no", "off": return false
    default:
        throw CLIError("Invalid boolean '\(raw)'. Expected true/false.")
    }
}

func notifyAppReload() {
    _ = IPCClient.send(IPCRequest(command: .reload), timeoutSeconds: 0.25)
}

func runStatus(args: [String], store: ConfigStore) throws {
    let asJSON = args.contains("--json")
    let config = try store.loadOrCreate()

    let snapshot: AppStatusSnapshot
    if let resp = IPCClient.send(IPCRequest(command: .status)), resp.ok, let live = resp.status {
        snapshot = live
    } else {
        let runningApps = NSRunningApplication.runningApplications(
            withBundleIdentifier: TouchyConstants.bundleIdentifier
        )
        let geom = MultitouchMonitor.inspectBuiltInTrackpad()
        snapshot = AppStatusSnapshot(
            running: !runningApps.isEmpty,
            pid: runningApps.first?.processIdentifier,
            version: TouchyConstants.version,
            enabled: config.enabled,
            accessibilityGranted: false,
            multitouchActive: false,
            trackpadConnected: geom != nil,
            surfaceWidthMM: geom?.widthMM,
            surfaceHeightMM: geom?.heightMM,
            configPath: store.url.path,
            config: config
        )
    }

    if asJSON {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try enc.encode(snapshot)
        if let str = String(data: data, encoding: .utf8) {
            print(str)
        }
        return
    }

    let appState = snapshot.running
        ? "running (pid \(snapshot.pid.map(String.init) ?? "?"))"
        : "stopped"
    print("Touchy v\(snapshot.version)")
    print("  App:           \(appState)")
    print("  Enabled:       \(snapshot.enabled ? "yes" : "no")")
    if snapshot.running {
        print("  Accessibility: \(snapshot.accessibilityGranted ? "granted" : "missing")")
        print("  Engine:        \(snapshot.multitouchActive ? "active" : "paused")")
    } else {
        print("  Accessibility: (start Touchy.app to check)")
    }
    if snapshot.trackpadConnected, let w = snapshot.surfaceWidthMM, let h = snapshot.surfaceHeightMM {
        print(String(format: "  Trackpad:      built-in (%.1f x %.1f mm)", w, h))
    } else {
        print("  Trackpad:      not detected")
    }
    print("  Config:        \(snapshot.configPath)")
    print("  Edges:")
    for edge in TrackpadEdge.allCases {
        let b = snapshot.config.binding(for: edge)
        let state = b.enabled ? "on " : "off"
        let act = b.action?.rawValue ?? "none"
        let inv = b.invert ? " [inverted]" : ""
        let padEdge = edge.rawValue.padding(toLength: 6, withPad: " ", startingAt: 0)
        let padAct = act.padding(toLength: 10, withPad: " ", startingAt: 0)
        print(String(format: "    %@  %@  %@  sens=%.1fx%@", padEdge, state, padAct, b.sensitivity, inv))
    }
}

func runSetEnabled(args: [String], store: ConfigStore, mode: String) throws {
    if args.isEmpty {
        let updated = try store.update { cfg in
            switch mode {
            case "enable": cfg.enabled = true
            case "disable": cfg.enabled = false
            case "toggle": cfg.enabled.toggle()
            default: break
            }
        }
        notifyAppReload()
        print("Touchy global state: \(updated.enabled ? "enabled" : "disabled")")
        return
    }

    let edge = try parseEdge(args[0])
    let updated = try store.update { cfg in
        var b = cfg.binding(for: edge)
        switch mode {
        case "enable":
            guard b.action != nil else {
                throw CLIError("Edge '\(edge.rawValue)' has no action bound. Run `touchy bind \(edge.rawValue) <volume|brightness>` first.")
            }
            b.enabled = true
        case "disable":
            b.enabled = false
        case "toggle":
            if !b.enabled && b.action == nil {
                throw CLIError("Edge '\(edge.rawValue)' has no action bound. Run `touchy bind \(edge.rawValue) <volume|brightness>` first.")
            }
            b.enabled.toggle()
        default:
            break
        }
        cfg.setBinding(b, for: edge)
    }
    notifyAppReload()
    let b = updated.binding(for: edge)
    print("Edge \(edge.rawValue): \(b.enabled ? "enabled" : "disabled") (\(b.action?.rawValue ?? "none"))")
}

func runBind(args: [String], store: ConfigStore) throws {
    guard args.count >= 2 else {
        throw CLIError("Usage: touchy bind <edge> <volume|brightness> [--sensitivity <num>] [--invert|--no-invert] [--disabled]")
    }
    let edge = try parseEdge(args[0])
    let action = try parseAction(args[1])

    var sensitivity: Double?
    var invert: Bool?
    var enabled = true

    var idx = 2
    while idx < args.count {
        let arg = args[idx]
        switch arg {
        case "--sensitivity", "-s":
            idx += 1
            guard idx < args.count, let val = Double(args[idx]) else {
                throw CLIError("Expected numeric value after \(arg)")
            }
            sensitivity = val
        case "--invert":
            invert = true
        case "--no-invert":
            invert = false
        case "--disabled":
            enabled = false
        default:
            throw CLIError("Unknown option '\(arg)'")
        }
        idx += 1
    }

    let updated = try store.update { cfg in
        var b = cfg.binding(for: edge)
        b.action = action
        b.enabled = enabled
        if let sensitivity {
            b.sensitivity = EdgeBinding.clampSensitivity(sensitivity)
        }
        if let invert {
            b.invert = invert
        }
        cfg.setBinding(b, for: edge)
    }
    notifyAppReload()
    let b = updated.binding(for: edge)
    print(String(
        format: "Bound %@ -> %@ (%@, sensitivity=%.1fx, invert=%@)",
        edge.rawValue,
        action.rawValue,
        b.enabled ? "enabled" : "disabled",
        b.sensitivity,
        b.invert ? "true" : "false"
    ))
}

func runUnbind(args: [String], store: ConfigStore) throws {
    guard let rawEdge = args.first else {
        throw CLIError("Usage: touchy unbind <edge>")
    }
    let edge = try parseEdge(rawEdge)
    _ = try store.update { cfg in
        var b = cfg.binding(for: edge)
        b.action = nil
        b.enabled = false
        cfg.setBinding(b, for: edge)
    }
    notifyAppReload()
    print("Unbound \(edge.rawValue) edge")
}

func getConfigValue(_ config: TouchyConfig, key: String) throws -> String {
    let parts = key.split(separator: ".").map(String.init)
    switch parts {
    case ["enabled"]:
        return String(config.enabled)
    case ["tuning", "edgeWidth"]:
        return String(config.tuning.edgeWidth)
    case ["tuning", "cornerMargin"]:
        return String(config.tuning.cornerMargin)
    case ["tuning", "deadzone"]:
        return String(config.tuning.deadzone)
    case ["tuning", "maxAngleDegrees"]:
        return String(config.tuning.maxAngleDegrees)
    case ["tuning", "palmMaxAxisMM"]:
        return String(config.tuning.palmMaxAxisMM)
    case ["feedback", "showHUD"]:
        return String(config.feedback.showHUD)
    case ["feedback", "haptics"]:
        return String(config.feedback.haptics)
    case let p where p.count == 3 && p[0] == "edges":
        let edge = try parseEdge(p[1])
        let b = config.binding(for: edge)
        switch p[2] {
        case "enabled": return String(b.enabled)
        case "action": return b.action?.rawValue ?? "none"
        case "sensitivity": return String(b.sensitivity)
        case "invert": return String(b.invert)
        default: throw CLIError("Unknown edge property '\(p[2])'")
        }
    default:
        throw CLIError("Unknown config key '\(key)'")
    }
}

func setConfigValue(_ config: inout TouchyConfig, key: String, value: String) throws {
    let parts = key.split(separator: ".").map(String.init)
    switch parts {
    case ["enabled"]:
        config.enabled = try parseBool(value)
    case ["tuning", "edgeWidth"]:
        guard let v = Double(value) else { throw CLIError("Expected number for \(key)") }
        config.tuning.edgeWidth = min(max(v, 0.03), 0.20)
    case ["tuning", "cornerMargin"]:
        guard let v = Double(value) else { throw CLIError("Expected number for \(key)") }
        config.tuning.cornerMargin = min(max(v, 0.0), 0.20)
    case ["tuning", "deadzone"]:
        guard let v = Double(value) else { throw CLIError("Expected number for \(key)") }
        config.tuning.deadzone = min(max(v, 0.01), 0.12)
    case ["tuning", "maxAngleDegrees"]:
        guard let v = Double(value) else { throw CLIError("Expected number for \(key)") }
        config.tuning.maxAngleDegrees = min(max(v, 10.0), 60.0)
    case ["tuning", "palmMaxAxisMM"]:
        guard let v = Double(value) else { throw CLIError("Expected number for \(key)") }
        config.tuning.palmMaxAxisMM = min(max(v, 14.0), 40.0)
    case ["feedback", "showHUD"]:
        config.feedback.showHUD = try parseBool(value)
    case ["feedback", "haptics"]:
        config.feedback.haptics = try parseBool(value)
    case let p where p.count == 3 && p[0] == "edges":
        let edge = try parseEdge(p[1])
        var b = config.binding(for: edge)
        switch p[2] {
        case "enabled":
            b.enabled = try parseBool(value)
        case "action":
            if value.lowercased() == "none" || value.lowercased() == "null" {
                b.action = nil
                b.enabled = false
            } else {
                b.action = try parseAction(value)
            }
        case "sensitivity":
            guard let v = Double(value) else { throw CLIError("Expected number for \(key)") }
            b.sensitivity = EdgeBinding.clampSensitivity(v)
        case "invert":
            b.invert = try parseBool(value)
        default:
            throw CLIError("Unknown edge property '\(p[2])'")
        }
        config.setBinding(b, for: edge)
    default:
        throw CLIError("Unknown config key '\(key)'")
    }
}

func runConfig(args: [String], store: ConfigStore) throws {
    let sub = args.first ?? "show"
    switch sub {
    case "path":
        print(store.url.path)
    case "show":
        let cfg = try store.loadOrCreate()
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try enc.encode(cfg)
        if let str = String(data: data, encoding: .utf8) {
            print(str)
        }
    case "get":
        guard args.count >= 2 else { throw CLIError("Usage: touchy config get <key>") }
        let cfg = try store.loadOrCreate()
        print(try getConfigValue(cfg, key: args[1]))
    case "set":
        guard args.count >= 3 else { throw CLIError("Usage: touchy config set <key> <value>") }
        let key = args[1]
        let value = args[2]
        let updated = try store.update { cfg in
            try setConfigValue(&cfg, key: key, value: value)
        }
        notifyAppReload()
        print("\(key) = \(try getConfigValue(updated, key: key))")
    case "reset":
        try store.save(TouchyConfig.defaultConfig, notify: true)
        notifyAppReload()
        print("Reset config to defaults at \(store.url.path)")
    default:
        throw CLIError("Unknown config subcommand '\(sub)'. Expected: path, show, get, set, reset.")
    }
}

func resolveAppBundleURL() -> URL? {
    // 1. Check if this binary is inside Touchy.app/Contents/MacOS/touchy-cli
    let execURL = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
    let macosDir = execURL.deletingLastPathComponent()
    let contentsDir = macosDir.deletingLastPathComponent()
    let appCandidate = contentsDir.deletingLastPathComponent()
    if appCandidate.pathExtension == "app", FileManager.default.fileExists(atPath: appCandidate.path) {
        return appCandidate
    }

    // 2. Standard app locations
    let candidates = [
        URL(fileURLWithPath: "/Applications/Touchy.app"),
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications/Touchy.app"),
    ]
    for url in candidates where FileManager.default.fileExists(atPath: url.path) {
        return url
    }

    // 3. LaunchServices lookup by bundle ID
    return NSWorkspace.shared.urlForApplication(withBundleIdentifier: TouchyConstants.bundleIdentifier)
}

func runStart() throws {
    if let resp = IPCClient.send(IPCRequest(command: .status)), resp.ok {
        print("Touchy is already running (pid \(resp.status?.pid.map(String.init) ?? "?"))")
        return
    }
    guard let appURL = resolveAppBundleURL() else {
        throw CLIError("Touchy.app not found in /Applications or alongside CLI binary.")
    }
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    proc.arguments = [appURL.path]
    try proc.run()
    proc.waitUntilExit()
    guard proc.terminationStatus == 0 else {
        throw CLIError("Failed to launch \(appURL.path)")
    }
    print("Started \(appURL.path)")
}

func runQuit() throws {
    if let resp = IPCClient.send(IPCRequest(command: .quit)), resp.ok {
        print("Stopped Touchy")
        return
    }
    let apps = NSRunningApplication.runningApplications(withBundleIdentifier: TouchyConstants.bundleIdentifier)
    guard !apps.isEmpty else {
        print("Touchy is not running")
        return
    }
    for app in apps {
        app.terminate()
    }
    print("Stopped Touchy")
}

func runMonitor(args: [String], store: ConfigStore) throws {
    let rawMode = args.contains("--raw")
    let config = try store.loadOrCreate()
    guard MultitouchMonitor.isAvailable else {
        throw CLIError("MultitouchSupport framework is unavailable on this Mac.")
    }

    let monitor = MultitouchMonitor()
    let recognizer = EdgeGestureRecognizer(config: config)

    let started = monitor.start { frame in
        let events = recognizer.process(frame: frame)
        for event in events {
            switch event {
            case let .candidateStarted(edge):
                print(String(format: "[%.3f] candidate edge=%@", frame.timestamp, edge.rawValue))
            case .candidateCancelled:
                print(String(format: "[%.3f] cancelled", frame.timestamp))
            case let .engaged(edge, action):
                print(String(format: "[%.3f] ENGAGED edge=%@ action=%@", frame.timestamp, edge.rawValue, action.rawValue))
            case let .changed(edge, action, delta, total):
                print(String(format: "[%.3f] slide edge=%@ action=%@ delta=%+.4f total=%+.4f", frame.timestamp, edge.rawValue, action.rawValue, delta, total))
            case let .ended(edge, action):
                print(String(format: "[%.3f] ENDED edge=%@ action=%@", frame.timestamp, edge.rawValue, action.rawValue))
            }
            fflush(stdout)
        }

        if rawMode && !frame.contacts.isEmpty {
            let desc = frame.contacts.map { c in
                String(
                    format: "path=%d id=%d st=%u (%.3f,%.3f) maj=%.1fmm",
                    c.pathIndex, c.fingerID, c.state.rawValue, c.x, c.y, c.majorAxisMM
                )
            }.joined(separator: " | ")
            print(String(format: "[%.3f] raw[%d]: %@", frame.timestamp, frame.contacts.count, desc))
            fflush(stdout)
        }
    }

    guard started else {
        throw CLIError("Could not start built-in trackpad monitor. No built-in trackpad detected.")
    }

    let geom = monitor.geometry
    recognizer.updateGeometry(geom)
    print(String(
        format: "Monitoring built-in trackpad (%.1f x %.1f mm). Slide along edges; press Ctrl-C to stop.",
        geom.widthMM,
        geom.heightMM
    ))
    fflush(stdout)

    signal(SIGINT) { _ in
        MonitorStopper.shared.signalStop()
    }
    signal(SIGTERM) { _ in
        MonitorStopper.shared.signalStop()
    }

    MonitorStopper.shared.semaphore.wait()
    monitor.stop()
    print("\nStopped monitor.")
}

func runCompletions(args: [String]) throws {
    let shells = ShellCompletion.allCases.map(\.rawValue).joined(separator: "|")
    guard args.count == 1, let shell = ShellCompletion(rawValue: args[0].lowercased()) else {
        throw CLIError("Usage: touchy completions <\(shells)>")
    }
    print(shell.script)
}

func main() {
    let args = Array(CommandLine.arguments.dropFirst())
    guard let cmd = args.first else {
        printUsage()
        return
    }
    let rest = Array(args.dropFirst())
    let store = ConfigStore()

    do {
        switch cmd {
        case "-h", "--help", "help":
            printUsage()
        case "-v", "--version", "version":
            print(TouchyConstants.version)
        case "status":
            try runStatus(args: rest, store: store)
        case "enable":
            try runSetEnabled(args: rest, store: store, mode: "enable")
        case "disable":
            try runSetEnabled(args: rest, store: store, mode: "disable")
        case "toggle":
            try runSetEnabled(args: rest, store: store, mode: "toggle")
        case "bind":
            try runBind(args: rest, store: store)
        case "unbind":
            try runUnbind(args: rest, store: store)
        case "config":
            try runConfig(args: rest, store: store)
        case "start":
            try runStart()
        case "quit", "stop":
            try runQuit()
        case "monitor":
            try runMonitor(args: rest, store: store)
        case "completions", "completion":
            try runCompletions(args: rest)
        default:
            throw CLIError("Unknown command '\(cmd)'. Run `touchy --help` for usage.")
        }
    } catch {
        fputs("error: \(error)\n", stderr)
        exit(1)
    }
}

main()
