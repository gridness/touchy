import CMultitouchSupport
import Foundation

public enum TouchContactState: UInt32, Sendable, Equatable {
    case notTracking = 0
    case startInRange = 1
    case hoverInRange = 2
    case makeTouch = 3
    case touching = 4
    case breakTouch = 5
    case lingerInRange = 6
    case outOfRange = 7

    public init(raw: UInt32) {
        self = TouchContactState(rawValue: raw) ?? .notTracking
    }

    public var isActiveContact: Bool {
        self == .makeTouch || self == .touching
    }
}

public struct TouchSample: Sendable, Equatable {
    public let pathIndex: Int32
    public let fingerID: Int32
    public let x: Double
    public let y: Double
    public let majorAxisMM: Double
    public let minorAxisMM: Double
    public let zTotal: Double
    public let state: TouchContactState

    public init(
        pathIndex: Int32 = 1,
        fingerID: Int32,
        x: Double,
        y: Double,
        majorAxisMM: Double = 10.0,
        minorAxisMM: Double = 8.0,
        zTotal: Double = 1.0,
        state: TouchContactState = .touching
    ) {
        self.pathIndex = pathIndex
        self.fingerID = fingerID
        self.x = x
        self.y = y
        self.majorAxisMM = majorAxisMM
        self.minorAxisMM = minorAxisMM
        self.zTotal = zTotal
        self.state = state
    }

    public init(mtTouch: TouchyMTTouch) {
        self.pathIndex = mtTouch.pathIndex
        self.fingerID = mtTouch.fingerID
        self.x = Double(mtTouch.normalized.position.x)
        self.y = Double(mtTouch.normalized.position.y)
        self.majorAxisMM = Double(mtTouch.majorAxis)
        self.minorAxisMM = Double(mtTouch.minorAxis)
        self.zTotal = Double(mtTouch.zTotal)
        self.state = TouchContactState(raw: mtTouch.state)
    }
}

public struct TouchFrame: Sendable, Equatable {
    public let timestamp: Double
    public let contacts: [TouchSample]

    public init(timestamp: Double, contacts: [TouchSample]) {
        self.timestamp = timestamp
        self.contacts = contacts
    }
}

public struct TrackpadGeometry: Sendable, Equatable {
    public let widthMM: Double
    public let heightMM: Double

    public static let defaultMacBook = TrackpadGeometry(widthMM: 122.0, heightMM: 74.0)

    public init(widthMM: Double, heightMM: Double) {
        self.widthMM = widthMM > 0 ? widthMM : Self.defaultMacBook.widthMM
        self.heightMM = heightMM > 0 ? heightMM : Self.defaultMacBook.heightMM
    }

    public init(deviceInfo: TouchyMTDeviceInfo) {
        let w = Double(deviceInfo.surfaceWidth) / 100.0
        let h = Double(deviceInfo.surfaceHeight) / 100.0
        self.init(widthMM: w, heightMM: h)
    }

    public var aspectRatio: Double {
        widthMM / heightMM
    }
}

public enum EdgeGestureEvent: Sendable, Equatable {
    case candidateStarted(edge: TrackpadEdge)
    case candidateCancelled
    case engaged(edge: TrackpadEdge, action: ActionID)
    case changed(edge: TrackpadEdge, action: ActionID, delta: Double, totalDelta: Double)
    case ended(edge: TrackpadEdge, action: ActionID)
}
