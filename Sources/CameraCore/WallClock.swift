import Foundation

/// The time shown by a clock that has no time zone, such as a camera's.
/// Stored in seconds as if the clock were in UTC: 14:00 on the clock is always 14:00 UTC.
/// This is exactly the value libgphoto2 exchanges when the process runs with TZ=UTC.
public struct WallClock: Codable, Equatable, Sendable {
    public var seconds: Int

    public init(seconds: Int) { self.seconds = seconds }

    /// The clock time in `zone` at `date`, including daylight saving time.
    public init(date: Date, in zone: TimeZone) {
        seconds = Int(date.timeIntervalSince1970.rounded(.down)) + zone.secondsFromGMT(for: date)
    }

    public func advanced(by interval: TimeInterval) -> WallClock {
        WallClock(seconds: seconds + Int(interval.rounded(.down)))
    }

    public func formatted(locale: Locale = Locale(identifier: "fr_FR")) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "d MMM yyyy HH:mm:ss"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(seconds)))
    }
}

public enum ClockOffset {
    /// Offset in seconds between the camera and the Mac (positive: the camera is ahead).
    /// We do not know when during the read the camera sampled its clock, so any value
    /// between the start and the end of the read counts as on time.
    public static func seconds(camera: WallClock, macBefore: WallClock, macAfter: WallClock) -> Int {
        if camera.seconds < macBefore.seconds { return camera.seconds - macBefore.seconds }
        if camera.seconds > macAfter.seconds { return camera.seconds - macAfter.seconds }
        return 0
    }

    public static func describe(_ offset: Int) -> String {
        if abs(offset) <= CameraStatus.tolerance { return "À l'heure" }
        let total = abs(offset)
        let units = [(total / 86400, "j"), (total % 86400 / 3600, "h"), (total % 3600 / 60, "min"), (total % 60, "s")]
        let text = units.filter { $0.0 > 0 }.prefix(2).map { "\($0.0) \($0.1)" }.joined(separator: " ")
        return offset > 0 ? "Avance de \(text)" : "Retard de \(text)"
    }
}
