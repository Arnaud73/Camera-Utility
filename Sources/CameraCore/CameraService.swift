import Foundation

/// An open connection to a camera.
public protocol CameraSession: AnyObject {
    /// nil when the camera does not expose a clock.
    func readClock() throws -> (time: WallClock, writable: Bool)?
    func writeClock(_ time: WallClock) throws
    func info() -> [InfoItem]
    /// Only the texts this camera exposes.
    func texts() -> [TextSetting]
    func writeText(_ value: String, to name: String) throws
    func close()
}

/// Reads and configures the camera, whatever the model.
public struct CameraService {
    let open: (DetectedCamera) throws -> CameraSession
    let zone: TimeZone
    let now: () -> Date
    let sleep: (TimeInterval) -> Void

    public init(zone: TimeZone,
                now: @escaping () -> Date = { Date() },
                sleep: @escaping (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) },
                open: @escaping (DetectedCamera) throws -> CameraSession) {
        self.zone = zone; self.now = now; self.sleep = sleep; self.open = open
    }

    public func status(of camera: DetectedCamera) throws -> CameraStatus {
        let before = now()
        let session = try open(camera)
        defer { session.close() }
        let reading = try session.readClock()
        let after = now()
        let clock = reading.map { value in
            ClockReading(camera: value.time,
                         offset: ClockOffset.seconds(camera: value.time,
                                                     macBefore: WallClock(date: before, in: zone),
                                                     macAfter: WallClock(date: after, in: zone)),
                         readAt: after, writable: value.writable)
        }
        return CameraStatus(camera: camera, clock: clock, info: session.info(), texts: session.texts())
    }

    /// Sets the camera to the Mac's time, then reconnects to read back what was stored.
    public func synchronize(_ camera: DetectedCamera) throws -> CameraStatus {
        do {
            let session = try open(camera)
            defer { session.close() }
            guard let current = try session.readClock(), current.writable else {
                throw CameraError(.unsupported, "Cet appareil ne permet pas de régler l'heure par USB.")
            }
            // The clock has one-second resolution: writing right on the second avoids losing one.
            let instant = now().timeIntervalSince1970
            let next = instant.rounded(.down) + 1
            sleep(next - instant)
            try session.writeClock(WallClock(date: Date(timeIntervalSince1970: next), in: zone))
        }
        let result = try status(of: camera)
        guard result.isOnTime else {
            let detail = result.clock.map { ClockOffset.describe($0.offset).lowercased() } ?? "heure illisible"
            throw CameraError(.notVerified, "L'appareil a accepté l'heure, mais la relecture ne correspond pas (\(detail)).")
        }
        return result
    }

    /// Writes the changed texts, then reconnects to check what the camera kept.
    public func setTexts(_ values: [String: String], on camera: DetectedCamera) throws -> CameraStatus {
        let wanted = try values.reduce(into: [String: String]()) { result, item in
            result[item.key] = try TextSetting.prepare(item.value, for: item.key)
        }
        do {
            let session = try open(camera)
            defer { session.close() }
            let current = session.texts()
            // Check everything before the first write.
            for name in wanted.keys.sorted() where current.first(where: { $0.name == name })?.writable != true {
                throw CameraError(.unsupported, "\(TextSetting.label(name)) : cet appareil ne permet pas de le modifier.")
            }
            for setting in current {
                if let value = wanted[setting.name], value != setting.value {
                    try session.writeText(value, to: setting.name)
                }
            }
        }
        let result = try status(of: camera)
        for name in wanted.keys.sorted() {
            let kept = result.texts.first { $0.name == name }?.value
            guard kept == wanted[name] else {
                throw CameraError(.notVerified, "\(TextSetting.label(name)) : l'appareil a gardé « \(kept ?? "") ».")
            }
        }
        return result
    }
}
