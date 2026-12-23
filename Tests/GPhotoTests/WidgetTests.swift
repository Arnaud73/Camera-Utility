import CameraCore
import CGPhoto2
@testable import GPhoto
import XCTest

final class WidgetTests: XCTestCase {
    func testClockRoundTripThroughLibgphoto2() throws {
        let widget = try Widgets.makeClock(name: "datetime", time: WallClock(seconds: 1_798_074_000))
        defer { gp_widget_free(widget) }
        XCTAssertEqual(try Widgets.clock(widget).seconds, 1_798_074_000)
        XCTAssertEqual(Widgets.name(widget), "datetime")
        XCTAssertTrue(Widgets.isWritable(widget))
        gp_widget_set_readonly(widget, 1)
        XCTAssertFalse(Widgets.isWritable(widget))
    }

    func testTextRoundTripIncludingEmpty() throws {
        for value in ["Arnaud", ""] {
            let widget = try Widgets.makeText(name: "ownername", value: value)
            defer { gp_widget_free(widget) }
            XCTAssertEqual(Widgets.text(widget), value)
            XCTAssertEqual(gp_widget_changed(widget), 1, "otherwise libgphoto2 skips the write")
        }
    }

    func testFindsDateSettingByTypeButSkipsUTC() throws {
        var root: OpaquePointer?, section: OpaquePointer?
        gp_widget_new(GP_WIDGET_WINDOW, "root", &root)
        gp_widget_new(GP_WIDGET_SECTION, "settings", &section)
        defer { gp_widget_free(root) }
        gp_widget_append(root, section)
        gp_widget_append(section, try Widgets.makeClock(name: "datetimeutc", time: .init(seconds: 1)))
        XCTAssertNil(Widgets.findClock(in: root!))
        gp_widget_append(section, try Widgets.makeClock(name: "date-time", time: .init(seconds: 2)))
        XCTAssertEqual(Widgets.findClock(in: root!).flatMap(Widgets.name), "date-time")
    }

    /// Reproduces the conversion in libgphoto2 2.5.34 (_put_UINT32_as_localtime) in summer.
    func testNeutralTimeZoneMakesLibgphoto2ConversionExact() {
        GPhoto.useNeutralTimeZone()
        var input = time_t(1_783_944_000)
        var parts = tm()
        localtime_r(&input, &parts)
        XCTAssertEqual(mktime(&parts), input)
    }
}
