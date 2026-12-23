import CameraCore
import Foundation

protocol CameraClient: Sendable {
    func list() async throws -> [DetectedCamera]
    func status(of camera: DetectedCamera) async throws -> CameraStatus
    func synchronize(_ camera: DetectedCamera) async throws -> CameraStatus
    func setTexts(_ values: [String: String], on camera: DetectedCamera) async throws -> CameraStatus
}

/// Runs `camera-clock`, bundled with the app. A separate process isolates the app from USB hangs
/// and from the neutral time zone libgphoto2 needs.
struct HelperClient: CameraClient {
    var executable = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/camera-clock")
    var timeout: TimeInterval = 45

    func list() async throws -> [DetectedCamera] { try await run(["list"]).cameras ?? [] }
    func status(of camera: DetectedCamera) async throws -> CameraStatus {
        try unwrap(await run(["status", "--port", camera.port]).status)
    }
    func synchronize(_ camera: DetectedCamera) async throws -> CameraStatus {
        try unwrap(await run(["sync", "--port", camera.port]).status)
    }

    func setTexts(_ values: [String: String], on camera: DetectedCamera) async throws -> CameraStatus {
        try unwrap(await run(["set"] + values.flatMap { [$0.key, $0.value] } + ["--port", camera.port]).status)
    }

    private func unwrap(_ status: CameraStatus?) throws -> CameraStatus {
        guard let status else { throw CameraError(.other, "Réponse inattendue de camera-clock.") }
        return status
    }

    func run(_ arguments: [String]) async throws -> Reply {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try runBlocking(arguments) })
            }
        }
    }

    private func runBlocking(_ arguments: [String]) throws -> Reply {
        let process = Process()
        let output = Pipe()
        process.executableURL = executable
        process.arguments = arguments + ["--json"]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch {
            throw CameraError(.other, "Impossible de lancer camera-clock : \(error.localizedDescription)")
        }
        let watchdog = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        watchdog.cancel()
        if process.terminationReason == .uncaughtSignal {
            throw CameraError(.other, process.terminationStatus == SIGTERM
                ? "L'appareil ne répond pas. Éteignez-le, rallumez-le, puis réessayez."
                : "camera-clock s'est arrêté. Vérifiez que libgphoto2 est installé (brew install libgphoto2).")
        }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else {
            throw CameraError(.other, "Réponse illisible de camera-clock.")
        }
        if let error = reply.error { throw error }
        return reply
    }
}
