import CameraCore
import XCTest

final class TextTests: XCTestCase {
    private func camera() -> FakeCamera {
        let camera = FakeCamera()
        camera.stored = [TextSetting(name: "ownername", value: "", writable: true),
                         TextSetting(name: "artist", value: "Zoe", writable: true),
                         TextSetting(name: "copyright", value: "x", writable: false)]
        return camera
    }
    private func service(_ camera: FakeCamera) -> CameraService {
        CameraService(zone: camera.zone, open: { _ in camera })
    }

    func testPrepare() throws {
        XCTAssertEqual(try TextSetting.prepare(" © Zoé Lebœuf ", for: "copyright"), "(c) Zoe Leboeuf")
        XCTAssertEqual(try TextSetting.prepare("", for: "artist"), "")
        XCTAssertThrowsError(try TextSetting.prepare("写真", for: "artist"))
        XCTAssertThrowsError(try TextSetting.prepare(String(repeating: "a", count: 32), for: "ownername"))
        XCTAssertThrowsError(try TextSetting.prepare("a", for: "iso"))
    }

    func testWritesOnlyChangedTexts() throws {
        let fake = camera()
        let status = try service(fake).setTexts(["ownername": "Zoé", "artist": "Zoe"], on: FakeCamera.device)
        XCTAssertEqual(fake.textWrites, ["ownername"])
        XCTAssertEqual(status.texts.first?.value, "Zoe")
    }

    func testRefusesReadOnlyBeforeAnyWrite() {
        let fake = camera()
        XCTAssertThrowsError(try service(fake).setTexts(["ownername": "Zoe", "copyright": "y"], on: FakeCamera.device))
        XCTAssertEqual(fake.textWrites, [])
    }

    func testTruncationIsReported() {
        let fake = camera()
        fake.maxStored = 3
        XCTAssertThrowsError(try service(fake).setTexts(["ownername": "Zoelle"], on: FakeCamera.device)) {
            XCTAssertEqual(($0 as? CameraError)?.kind, .notVerified)
        }
    }
}
