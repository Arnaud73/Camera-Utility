import CameraCore
@testable import CameraUtility
import SwiftUI
import XCTest

private final class FakeClient: CameraClient, @unchecked Sendable {
    var cameras: [DetectedCamera] = []
    var offset = -3725
    var failure: CameraError?
    var reads = 0
    var texts = ["ownername": "", "artist": "Ancien", "copyright": ""]

    func list() async throws -> [DetectedCamera] { cameras }
    func status(of camera: DetectedCamera) async throws -> CameraStatus {
        reads += 1
        if let failure { throw failure }
        let now = Date()
        let mac = WallClock(date: now, in: .current)
        return CameraStatus(camera: camera,
                            clock: ClockReading(camera: WallClock(seconds: mac.seconds + offset), offset: offset, readAt: now, writable: true),
                            info: [InfoItem(name: "Batterie", value: "75%"), InfoItem(name: "Déclenchements", value: "1234")],
                            texts: TextSetting.known.map { TextSetting(name: $0.name, value: texts[$0.name] ?? "", writable: true) })
    }
    func synchronize(_ camera: DetectedCamera) async throws -> CameraStatus {
        if failure == nil { offset = 0 }
        return try await status(of: camera)
    }
    func setTexts(_ values: [String: String], on camera: DetectedCamera) async throws -> CameraStatus {
        if failure == nil { texts.merge(values) { $1 } }
        return try await status(of: camera)
    }
}

@MainActor
final class ModelTests: XCTestCase {
    let camera = DetectedCamera(model: "Appareil simulé", port: "usb:1,1")

    func testPlugSynchronizeUnplug() async {
        let client = FakeClient()
        let model = CameraModel(client: client)
        await model.poll()
        XCTAssertNil(model.selection)

        client.cameras = [camera]
        await model.poll()
        await model.poll()
        XCTAssertEqual(client.reads, 1, "a known camera must not be read again on every poll")
        XCTAssertTrue(model.canSynchronize)
        snapshot(model, "ecart")

        await model.synchronize()
        XCTAssertNotNil(model.confirmation)
        XCTAssertEqual(model.status?.isOnTime, true)
        snapshot(model, "regle")

        client.cameras = []
        await model.poll()
        XCTAssertNil(model.status)
        XCTAssertNil(model.confirmation)
        snapshot(model, "aucun")
    }

    func testFailureIsShownAndNotReportedAsSuccess() async {
        let client = FakeClient()
        client.cameras = [camera]
        let model = CameraModel(client: client)
        await model.poll()
        client.failure = CameraError(.busy, "Occupé")
        await model.synchronize()
        XCTAssertNil(model.confirmation)
        XCTAssertEqual(model.errorMessage, "Occupé")
    }

    func testDraftsSurviveSyncAndErrorsThenSave() async {
        let client = FakeClient()
        client.cameras = [camera]
        let model = CameraModel(client: client)
        await model.poll()
        XCTAssertFalse(model.canSaveTexts)
        model.drafts["ownername"] = "Zoé"
        await model.synchronize()
        XCTAssertEqual(model.changedTexts, ["ownername": "Zoé"])

        client.failure = CameraError(.busy, "Occupé")
        await model.saveTexts()
        XCTAssertEqual(model.errorMessage, "Occupé")
        XCTAssertNotNil(model.status)
        XCTAssertEqual(model.drafts["ownername"], "Zoé")

        client.failure = nil
        await model.saveTexts()
        XCTAssertEqual(client.texts["ownername"], "Zoe")
        XCTAssertEqual(client.texts["artist"], "Ancien")
        XCTAssertEqual(model.drafts["ownername"], "Zoe")
        XCTAssertFalse(model.canSaveTexts)
        XCTAssertNotNil(model.confirmation)
        snapshot(model, "textes")
    }

    /// Writes images of the window, light and dark, when SNAPSHOT_DIR is set.
    private func snapshot(_ model: CameraModel, _ name: String) {
        guard let directory = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let controller = NSHostingController(rootView: ContentView(model: model))
            controller.sceneBridgingOptions = .all
            let window = NSWindow(contentViewController: controller)
            window.appearance = NSAppearance(named: appearance)
            window.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            guard let view = window.contentView?.superview,
                  let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?
                .write(to: URL(fileURLWithPath: "\(directory)/\(name)-\(suffix).png"))
        }
    }
}
