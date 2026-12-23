import Foundation

public struct DetectedCamera: Codable, Equatable, Hashable, Sendable {
    public let model: String
    public let port: String
    public init(model: String, port: String) { self.model = model; self.port = port }
}

public struct ClockReading: Codable, Equatable, Sendable {
    public let camera: WallClock
    public let offset: Int
    public let readAt: Date
    public let writable: Bool
    public init(camera: WallClock, offset: Int, readAt: Date, writable: Bool) {
        self.camera = camera; self.offset = offset; self.readAt = readAt; self.writable = writable
    }
}

public struct InfoItem: Codable, Equatable, Sendable {
    public let name: String
    public let value: String
    public init(name: String, value: String) { self.name = name; self.value = value }
}

public struct CameraStatus: Codable, Equatable, Sendable {
    /// Camera clocks have one-second resolution and the connection adds a small delay.
    public static let tolerance = 2

    public let camera: DetectedCamera
    /// nil when the camera does not expose its clock.
    public let clock: ClockReading?
    /// Only what this model provides.
    public let info: [InfoItem]
    public let texts: [TextSetting]
    public init(camera: DetectedCamera, clock: ClockReading?, info: [InfoItem], texts: [TextSetting] = []) {
        self.camera = camera; self.clock = clock; self.info = info; self.texts = texts
    }

    public var isOnTime: Bool { clock.map { abs($0.offset) <= Self.tolerance } ?? false }
}

public struct CameraError: Error, Codable, Equatable, Sendable, LocalizedError {
    public enum Kind: String, Codable, Sendable { case notFound, busy, unsupported, notVerified, other }
    public let kind: Kind
    public let message: String
    public init(_ kind: Kind, _ message: String) { self.kind = kind; self.message = message }
    public var errorDescription: String? { message }
}

/// JSON reply of `camera-clock --json`.
public struct Reply: Codable, Equatable, Sendable {
    public var cameras: [DetectedCamera]?
    public var status: CameraStatus?
    public var error: CameraError?
    public init(cameras: [DetectedCamera]? = nil, status: CameraStatus? = nil, error: CameraError? = nil) {
        self.cameras = cameras; self.status = status; self.error = error
    }
}
