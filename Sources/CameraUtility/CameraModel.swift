import CameraCore
import Foundation
import Observation

@MainActor @Observable
final class CameraModel {
    enum Activity { case idle, reading, synchronizing, saving }

    private(set) var cameras: [DetectedCamera] = []
    private(set) var status: CameraStatus?
    private(set) var activity = Activity.idle
    private(set) var errorMessage: String?
    private(set) var confirmation: String?
    /// Text being edited, by setting name.
    var drafts: [String: String] = [:]
    var selection: DetectedCamera?

    private let client: CameraClient
    private var detectionFailed = false
    /// Last values read, to tell unsaved edits apart.
    private var savedTexts: [String: String] = [:]
    private var textsCamera: DetectedCamera?

    init(client: CameraClient) { self.client = client }

    var canRefresh: Bool { activity == .idle && selection != nil }
    var canSynchronize: Bool { activity == .idle && status?.clock?.writable == true }

    var changedTexts: [String: String] { drafts.filter { savedTexts[$0.key] != $0.value } }
    var canSaveTexts: Bool { activity == .idle && status != nil && !changedTexts.isEmpty }

    /// Watches for cameras. While nothing changes, no session is opened with the camera.
    func watch() async {
        while !Task.isCancelled {
            await poll()
            try? await Task.sleep(for: .seconds(3))
        }
    }

    func poll() async {
        guard activity == .idle else { return }
        do {
            let found = try await client.list()
            guard activity == .idle else { return }
            if detectionFailed { detectionFailed = false; errorMessage = nil }
            guard found != cameras else { return }
            cameras = found
            if let selection, found.contains(selection) { return }
            selection = found.first
            await refresh()
        } catch {
            detectionFailed = true
            errorMessage = error.localizedDescription
        }
    }

    func refresh() async {
        await perform(.reading) { try await self.client.status(of: $0) }
    }

    func synchronize() async {
        await perform(.synchronizing) { try await self.client.synchronize($0) }
        if errorMessage == nil && status != nil { confirmation = "Heure réglée et relue" }
    }

    func saveTexts() async {
        guard canSaveTexts else { return }
        let values: [String: String]
        do {
            values = try changedTexts.reduce(into: [:]) { $0[$1.key] = try TextSetting.prepare($1.value, for: $1.key) }
        } catch {
            confirmation = nil
            errorMessage = error.localizedDescription
            return
        }
        // An error must not clear the edits or the display.
        await perform(.saving, keepingStatus: true) { try await self.client.setTexts(values, on: $0) }
        if errorMessage == nil {
            for name in values.keys { drafts[name] = savedTexts[name] }
            confirmation = "Textes enregistrés et relus"
        }
    }

    /// Takes the values read from the camera without overwriting unsaved edits.
    private func loadTexts(from status: CameraStatus) {
        if textsCamera != status.camera { drafts = [:]; savedTexts = [:]; textsCamera = status.camera }
        for text in status.texts where text.writable {
            if drafts[text.name] == nil || drafts[text.name] == savedTexts[text.name] { drafts[text.name] = text.value }
            savedTexts[text.name] = text.value
        }
    }

    private func perform(_ kind: Activity, keepingStatus: Bool = false, _ work: (DetectedCamera) async throws -> CameraStatus) async {
        guard activity == .idle else { return }
        errorMessage = nil
        confirmation = nil
        guard let camera = selection else { status = nil; return }
        if status?.camera != camera { status = nil }
        activity = kind
        defer { activity = .idle }
        do {
            let result = try await work(camera)
            loadTexts(from: result)
            status = result
        } catch {
            if !keepingStatus { status = nil }
            errorMessage = error.localizedDescription
        }
    }
}
