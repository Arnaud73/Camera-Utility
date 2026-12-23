import CameraCore
import XCTest

final class FakeCamera: CameraSession {
    static let device = DetectedCamera(model: "Test", port: "usb:1,1")
    var skew = 0            // offset of the simulated clock
    var writable = true
    var hasClock = true
    var ignoresWrites = false
    var written: WallClock?
    var opened = 0, closed = 0
    var now: () -> Date = { Date() }
    var zone = TimeZone(identifier: "Europe/Paris")!

    func readClock() -> (time: WallClock, writable: Bool)? {
        hasClock ? (WallClock(seconds: WallClock(date: now(), in: zone).seconds + skew), writable) : nil
    }
    func writeClock(_ time: WallClock) {
        written = time
        if !ignoresWrites { skew = time.seconds - WallClock(date: now(), in: zone).seconds }
    }
    func info() -> [InfoItem] { [] }
    var stored: [TextSetting] = []
    var textWrites: [String] = []
    var maxStored = 100
    func texts() -> [TextSetting] { stored }
    func writeText(_ value: String, to name: String) {
        textWrites.append(name)
        stored = stored.map { $0.name == name ? TextSetting(name: name, value: String(value.prefix(maxStored)), writable: true) : $0 }
    }
    func close() { closed += 1 }
}

final class ClockTests: XCTestCase {
    let paris = TimeZone(identifier: "Europe/Paris")!
    var time = Date(timeIntervalSince1970: 1_798_070_400.4) // 2026-12-24 00:00 UTC

    private func service(_ camera: FakeCamera) -> CameraService {
        camera.now = { self.time }
        return CameraService(zone: paris, now: { self.time }, sleep: { self.time += $0 },
                            open: { _ in camera.opened += 1; return camera })
    }

    func testWallClockFollowsDaylightSaving() {
        XCTAssertEqual(WallClock(date: Date(timeIntervalSince1970: 1_798_070_400), in: paris).seconds, 1_798_070_400 + 3600)
        XCTAssertEqual(WallClock(date: Date(timeIntervalSince1970: 1_783_944_000), in: paris).seconds, 1_783_944_000 + 7200)
    }

    func testOffsetIgnoresReadingDelay() {
        let before = WallClock(seconds: 100), after = WallClock(seconds: 105)
        XCTAssertEqual(ClockOffset.seconds(camera: .init(seconds: 103), macBefore: before, macAfter: after), 0)
        XCTAssertEqual(ClockOffset.seconds(camera: .init(seconds: 90), macBefore: before, macAfter: after), -10)
        XCTAssertEqual(ClockOffset.seconds(camera: .init(seconds: 115), macBefore: before, macAfter: after), 10)
    }

    func testDescription() {
        XCTAssertEqual(ClockOffset.describe(1), "À l'heure")
        XCTAssertEqual(ClockOffset.describe(3600), "Avance de 1 h")
        XCTAssertEqual(ClockOffset.describe(-90_061), "Retard de 1 j 1 h")
    }

    func testSynchronizeWritesLocalTimeOnNextSecondThenReconnects() throws {
        let camera = FakeCamera()
        camera.skew = -5000
        let status = try service(camera).synchronize(FakeCamera.device)
        XCTAssertEqual(camera.written?.seconds, 1_798_070_401 + 3600)
        XCTAssertTrue(status.isOnTime)
        XCTAssertEqual(camera.opened, 2)
        XCTAssertEqual(camera.closed, 2)
    }

    func testSynchronizeReportsIgnoredWrite() {
        let camera = FakeCamera()
        camera.skew = -5000
        camera.ignoresWrites = true
        XCTAssertThrowsError(try service(camera).synchronize(FakeCamera.device)) {
            XCTAssertEqual(($0 as? CameraError)?.kind, .notVerified)
        }
    }

    func testCameraWithoutUsableClock() throws {
        for configure in [{ (c: FakeCamera) in c.hasClock = false }, { c in c.writable = false }] {
            let camera = FakeCamera()
            configure(camera)
            XCTAssertThrowsError(try service(camera).synchronize(FakeCamera.device)) {
                XCTAssertEqual(($0 as? CameraError)?.kind, .unsupported)
            }
            XCTAssertNil(camera.written)
            XCTAssertEqual(camera.closed, 1)
        }
    }
}
