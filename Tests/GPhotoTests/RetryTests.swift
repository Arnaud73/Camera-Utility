import CameraCore
@testable import GPhoto
import XCTest

final class RetryTests: XCTestCase {
    private func attempt(_ results: [CameraError.Kind?]) -> (opened: Bool, failure: CameraError.Kind?, releases: Int) {
        var remaining = results, releases = 0
        do {
            try GPhoto.retryWhileBusy(attempts: results.count, pause: 0, release: { releases += 1 }) {
                if let kind = remaining.removeFirst() { throw CameraError(kind, "") }
            }
            return (true, nil, releases)
        } catch {
            return (false, (error as? CameraError)?.kind, releases)
        }
    }

    /// Sequence observed with the 5D Mark II on macOS 27.
    func testTransientNotFoundAfterBusyIsRetried() {
        let result = attempt([.busy, .notFound, .busy, nil])
        XCTAssertTrue(result.opened)
        XCTAssertEqual(result.releases, 2)
    }

    func testStillBusyIsReportedAsBusy() {
        XCTAssertEqual(attempt([.busy, .notFound]).failure, .busy)
    }

    func testMissingCameraFailsAtOnceWithoutStoppingAnything() {
        let result = attempt([.notFound, nil])
        XCTAssertEqual(result.failure, .notFound)
        XCTAssertEqual(result.releases, 0)
    }
}
