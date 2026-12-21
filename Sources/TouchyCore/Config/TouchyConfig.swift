import Foundation

public enum TouchyConstants {
    public static let appName = "Touchy"
    public static let version = "1.0.1" // x-release-please-version
    public static let bundleIdentifier = "dev.gridness.touchy"
    public static let configChangedNotification = Notification.Name("dev.gridness.touchy.configChanged")

    public static var defaultConfigURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config", isDirectory: true)
            .appendingPathComponent("touchy", isDirectory: true)
            .appendingPathComponent("config.json", isDirectory: false)
    }

    public static var ipcSocketURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Caches", isDirectory: true)
            .appendingPathComponent(bundleIdentifier, isDirectory: true)
            .appendingPathComponent("control.sock", isDirectory: false)
    }
}

public enum TrackpadEdge: String, CaseIterable, Codable, Sendable, Identifiable, Hashable, CodingKeyRepresentable {
    case left
    case right
    case top
    case bottom

    public var id: String { rawValue }

    public var isVertical: Bool {
        switch self {
        case .left, .right:
            return true
        case .top, .bottom:
            return false
        }
    }

    public var displayName: String {
        switch self {
        case .left: return "Left"
        case .right: return "Right"
        case .top: return "Top"
        case .bottom: return "Bottom"
        }
    }

    public var axisHint: String {
        isVertical ? "Up / Down" : "Left / Right"
    }
}

public struct ActionID: RawRepresentable, Hashable, Codable, Sendable, Identifiable, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue.lowercased()
    }

    public var id: String { rawValue }
    public var description: String { rawValue }

    public static let volume = ActionID(rawValue: "volume")
    public static let brightness = ActionID(rawValue: "brightness")

    public static let builtIn: [ActionID] = [.volume, .brightness]

    public var displayName: String {
        switch self {
        case .volume: return "Volume"
        case .brightness: return "Brightness"
        default: return rawValue.capitalized
        }
    }

    public var symbolName: String {
        switch self {
        case .volume: return "speaker.wave.2.fill"
        case .brightness: return "sun.max.fill"
        default: return "slider.horizontal.3"
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self.init(rawValue: raw)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

public struct EdgeBinding: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var action: ActionID?
    public var sensitivity: Double
    public var invert: Bool

    public init(
        enabled: Bool,
        action: ActionID?,
        sensitivity: Double = 1.2,
        invert: Bool = false
    ) {
        self.enabled = enabled
        self.action = action
        self.sensitivity = EdgeBinding.clampSensitivity(sensitivity)
        self.invert = invert
    }

    public var isActive: Bool {
        enabled && action != nil
    }

    public static func clampSensitivity(_ value: Double) -> Double {
        min(max(value, 0.2), 3.0)
    }
}

public struct GestureTuning: Codable, Equatable, Sendable {
    /// Width of the left/right edge zone as a fraction of trackpad width (0.03...0.20).
    /// Top/bottom height is scaled by trackpad aspect ratio so physical strip width matches.
    public var edgeWidth: Double

    /// Corner exclusion margin along the edge axis (0.0...0.20) to avoid adjacent-edge ambiguity.
    public var cornerMargin: Double

    /// Minimum travel along the edge axis before engaging the slider (0.01...0.12).
    public var deadzone: Double

    /// Maximum allowed deviation from the edge axis in physical degrees (10...60).
    public var maxAngleDegrees: Double

    /// Contacts with majorAxis exceeding this value in millimeters are treated as palms.
    public var palmMaxAxisMM: Double

    public init(
        edgeWidth: Double = 0.07,
        cornerMargin: Double = 0.08,
        deadzone: Double = 0.04,
        maxAngleDegrees: Double = 32.0,
        palmMaxAxisMM: Double = 22.0
    ) {
        self.edgeWidth = min(max(edgeWidth, 0.03), 0.20)
        self.cornerMargin = min(max(cornerMargin, 0.0), 0.20)
        self.deadzone = min(max(deadzone, 0.01), 0.12)
        self.maxAngleDegrees = min(max(maxAngleDegrees, 10.0), 60.0)
        self.palmMaxAxisMM = min(max(palmMaxAxisMM, 14.0), 40.0)
    }

    private enum CodingKeys: String, CodingKey {
        case edgeWidth
        case cornerMargin
        case deadzone
        case maxAngleDegrees
        case palmMaxAxisMM
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = GestureTuning()
        self.init(
            edgeWidth: try c.decodeIfPresent(Double.self, forKey: .edgeWidth) ?? defaults.edgeWidth,
            cornerMargin: try c.decodeIfPresent(Double.self, forKey: .cornerMargin) ?? defaults.cornerMargin,
            deadzone: try c.decodeIfPresent(Double.self, forKey: .deadzone) ?? defaults.deadzone,
            maxAngleDegrees: try c.decodeIfPresent(Double.self, forKey: .maxAngleDegrees) ?? defaults.maxAngleDegrees,
            palmMaxAxisMM: try c.decodeIfPresent(Double.self, forKey: .palmMaxAxisMM) ?? defaults.palmMaxAxisMM
        )
    }
}

public struct FeedbackConfig: Codable, Equatable, Sendable {
    public var showHUD: Bool
    public var haptics: Bool

    public init(showHUD: Bool = true, haptics: Bool = true) {
        self.showHUD = showHUD
        self.haptics = haptics
    }
}

public struct TouchyConfig: Codable, Equatable, Sendable {
    public var version: Int
    public var enabled: Bool
    public var edges: [TrackpadEdge: EdgeBinding]
    public var tuning: GestureTuning
    public var feedback: FeedbackConfig

    public init(
        version: Int = 1,
        enabled: Bool = true,
        edges: [TrackpadEdge: EdgeBinding] = TouchyConfig.defaultEdges,
        tuning: GestureTuning = GestureTuning(),
        feedback: FeedbackConfig = FeedbackConfig()
    ) {
        self.version = version
        self.enabled = enabled
        self.edges = TouchyConfig.normalizedEdges(edges)
        self.tuning = tuning
        self.feedback = feedback
    }

    public static var defaultEdges: [TrackpadEdge: EdgeBinding] {
        [
            .left: EdgeBinding(enabled: true, action: .brightness, sensitivity: 1.2, invert: false),
            .right: EdgeBinding(enabled: true, action: .volume, sensitivity: 1.2, invert: false),
            .top: EdgeBinding(enabled: false, action: nil, sensitivity: 1.2, invert: false),
            .bottom: EdgeBinding(enabled: false, action: nil, sensitivity: 1.2, invert: false),
        ]
    }

    public static var defaultConfig: TouchyConfig {
        TouchyConfig()
    }

    public func binding(for edge: TrackpadEdge) -> EdgeBinding {
        edges[edge] ?? EdgeBinding(enabled: false, action: nil)
    }

    public mutating func setBinding(_ binding: EdgeBinding, for edge: TrackpadEdge) {
        var clamped = binding
        clamped.sensitivity = EdgeBinding.clampSensitivity(binding.sensitivity)
        edges[edge] = clamped
    }

    public static func normalizedEdges(_ input: [TrackpadEdge: EdgeBinding]) -> [TrackpadEdge: EdgeBinding] {
        var result: [TrackpadEdge: EdgeBinding] = [:]
        for edge in TrackpadEdge.allCases {
            var binding = input[edge] ?? EdgeBinding(enabled: false, action: nil)
            binding.sensitivity = EdgeBinding.clampSensitivity(binding.sensitivity)
            result[edge] = binding
        }
        return result
    }

    private enum CodingKeys: String, CodingKey {
        case version
        case enabled
        case edges
        case tuning
        case feedback
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        self.enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        let decodedEdges = try c.decodeIfPresent([TrackpadEdge: EdgeBinding].self, forKey: .edges) ?? Self.defaultEdges
        self.edges = Self.normalizedEdges(decodedEdges)
        self.tuning = try c.decodeIfPresent(GestureTuning.self, forKey: .tuning) ?? GestureTuning()
        self.feedback = try c.decodeIfPresent(FeedbackConfig.self, forKey: .feedback) ?? FeedbackConfig()
    }
}
