import CameraCore
import CGPhoto2
import Foundation

func check(_ code: Int32) throws {
    guard code < 0 else { return }
    switch code {
    case GP_ERROR_IO_USB_CLAIM, GP_ERROR_IO_LOCK:
        throw CameraError(.busy, "L'appareil est utilisé par une autre app. Fermez Photos, Transfert d'images ou EOS Utility, puis réessayez.")
    case GP_ERROR_MODEL_NOT_FOUND, GP_ERROR_IO_USB_FIND, GP_ERROR_UNKNOWN_PORT:
        throw CameraError(.notFound, "Appareil introuvable. Vérifiez qu'il est allumé et branché.")
    default:
        throw CameraError(.other, "Erreur gphoto2 : \(String(cString: gp_result_as_string(code))) (\(code)).")
    }
}

public enum GPhoto {
    /// Call at startup, before any other libgphoto2 call.
    ///
    /// libgphoto2 2.5.34 converts to local time itself. On macOS that conversion fails during
    /// daylight saving time (mktime returns -1, which gives a date in 2106). With TZ=UTC it
    /// becomes a no-op and `WallClock` handles the time zone.
    /// For the same reason we avoid `syncdatetime`, which writes UTC in this version.
    public static func useNeutralTimeZone() {
        setenv("TZ", "UTC", 1)
        tzset()
    }

    public static func detect() throws -> [DetectedCamera] {
        let context = gp_context_new()
        defer { gp_context_unref(context) }
        var list: OpaquePointer?
        try check(gp_list_new(&list))
        defer { gp_list_free(list) }
        try check(gp_camera_autodetect(list, context))
        return (0..<gp_list_count(list)).compactMap { index in
            var name: UnsafePointer<CChar>?, value: UnsafePointer<CChar>?
            guard gp_list_get_name(list, index, &name) >= 0, gp_list_get_value(list, index, &value) >= 0,
                  let name, let value else { return nil }
            return DetectedCamera(model: String(cString: name), port: String(cString: value))
        }
    }

    /// Opens the camera. macOS may hold it through `ptpcamerad`: only in that case, stop that
    /// service (macOS restarts it on demand) and retry.
    public static func open(_ camera: DetectedCamera) throws -> CameraSession {
        try retryWhileBusy(release: releaseFromMacOS) { try GPhotoSession(camera) }
    }

    /// Right after a "busy" failure, libgphoto2 may leave the camera's USB port out of its list:
    /// a "not found" at that point is transient and must not end the retries.
    static func retryWhileBusy<T>(attempts: Int = 10, pause: TimeInterval = 0.1,
                                  release: () -> Void, _ open: () throws -> T) throws -> T {
        var busy: CameraError?
        for _ in 0..<attempts {
            do {
                return try open()
            } catch let error as CameraError where error.kind == .busy {
                busy = error
                release()
            } catch let error as CameraError where error.kind == .notFound && busy != nil {
                // Retry without stopping anything.
            }
            Thread.sleep(forTimeInterval: pause)
        }
        throw busy ?? CameraError(.other, "Connexion impossible.")
    }

    private static func releaseFromMacOS() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        // On macOS 27, ptpcamerad ignores SIGTERM while it holds a camera.
        process.arguments = ["-KILL", "ptpcamerad"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
    }
}

final class GPhotoSession: CameraSession {
    private var camera: UnsafeMutablePointer<Camera>?
    private let context = gp_context_new()
    /// Name of the date setting found on this camera.
    private var clockName: String?

    init(_ target: DetectedCamera) throws {
        do {
            try check(gp_camera_new(&camera))

            var abilitiesList: OpaquePointer?
            try check(gp_abilities_list_new(&abilitiesList))
            defer { gp_abilities_list_free(abilitiesList) }
            try check(gp_abilities_list_load(abilitiesList, context))
            let model = gp_abilities_list_lookup_model(abilitiesList, target.model)
            try check(model)
            var abilities = CameraAbilities()
            try check(gp_abilities_list_get_abilities(abilitiesList, model, &abilities))
            try check(gp_camera_set_abilities(camera, abilities))

            var ports: OpaquePointer?
            try check(gp_port_info_list_new(&ports))
            defer { gp_port_info_list_free(ports) }
            try check(gp_port_info_list_load(ports))
            let index = gp_port_info_list_lookup_path(ports, target.port)
            try check(index)
            var port: GPPortInfo?
            try check(gp_port_info_list_get_info(ports, index, &port))
            try check(gp_camera_set_port_info(camera, port))

            try check(gp_camera_init(camera, context))
        } catch {
            close()
            throw error
        }
    }

    func readClock() throws -> (time: WallClock, writable: Bool)? {
        guard let (root, widget) = try findClock() else { return nil }
        defer { gp_widget_free(root) }
        return try (Widgets.clock(widget), Widgets.isWritable(widget))
    }

    func writeClock(_ time: WallClock) throws {
        // Reuse the name found earlier: no read here, so the write happens at the intended moment.
        guard let clockName else { throw CameraError(.unsupported, "Horloge non disponible sur cet appareil.") }
        let widget = try Widgets.makeClock(name: clockName, time: time)
        defer { gp_widget_free(widget) }
        try check(gp_camera_set_single_config(camera, clockName, widget, context))
    }

    func info() -> [InfoItem] {
        let wanted = [("batterylevel", "Batterie"), ("shuttercounter", "Déclenchements"),
                      ("deviceversion", "Firmware"), ("serialnumber", "Numéro de série")]
        return wanted.compactMap { name, label in
            var widget: OpaquePointer?
            guard gp_camera_get_single_config(camera, name, &widget, context) >= 0, let widget else { return nil }
            defer { gp_widget_free(widget) }
            guard let value = Widgets.text(widget), !value.isEmpty else { return nil }
            return InfoItem(name: label, value: value)
        }
    }

    func texts() -> [TextSetting] {
        TextSetting.known.compactMap { setting in
            var widget: OpaquePointer?
            guard gp_camera_get_single_config(camera, setting.name, &widget, context) >= 0, let widget else { return nil }
            defer { gp_widget_free(widget) }
            guard Widgets.type(widget) == GP_WIDGET_TEXT else { return nil }
            return TextSetting(name: setting.name, value: Widgets.text(widget) ?? "", writable: Widgets.isWritable(widget))
        }
    }

    func writeText(_ value: String, to name: String) throws {
        let widget = try Widgets.makeText(name: name, value: value)
        defer { gp_widget_free(widget) }
        try check(gp_camera_set_single_config(camera, name, widget, context))
    }

    func close() {
        if let camera {
            gp_camera_exit(camera, context)
            gp_camera_unref(camera)
            self.camera = nil
        }
    }

    deinit {
        close()
        gp_context_unref(context)
    }

    /// Looks for "datetime" first, then for any date setting (some drivers use another name).
    private func findClock() throws -> (root: OpaquePointer, widget: OpaquePointer)? {
        var single: OpaquePointer?
        if gp_camera_get_single_config(camera, "datetime", &single, context) >= 0, let single {
            clockName = "datetime"
            return (single, single)
        }
        var root: OpaquePointer?
        let code = gp_camera_get_config(camera, &root, context)
        if code == GP_ERROR_NOT_SUPPORTED { return nil }
        try check(code)
        guard let root else { return nil }
        guard let widget = Widgets.findClock(in: root) else {
            gp_widget_free(root)
            return nil
        }
        clockName = Widgets.name(widget)
        return (root, widget)
    }
}

/// Reads and writes libgphoto2 settings; testable without a camera.
enum Widgets {
    static func type(_ widget: OpaquePointer) -> CameraWidgetType? {
        var type = GP_WIDGET_WINDOW
        return gp_widget_get_type(widget, &type) >= 0 ? type : nil
    }

    static func name(_ widget: OpaquePointer) -> String? {
        var name: UnsafePointer<CChar>?
        return gp_widget_get_name(widget, &name) >= 0 ? name.map { String(cString: $0) } : nil
    }

    static func isWritable(_ widget: OpaquePointer) -> Bool {
        var readonly: Int32 = 0
        return gp_widget_get_readonly(widget, &readonly) >= 0 && readonly == 0
    }

    static func clock(_ widget: OpaquePointer) throws -> WallClock {
        guard type(widget) == GP_WIDGET_DATE else {
            throw CameraError(.unsupported, "Le format d'horloge de cet appareil n'est pas pris en charge.")
        }
        var value: Int32 = 0
        try check(gp_widget_get_value(widget, &value))
        return WallClock(seconds: Int(value))
    }

    static func makeClock(name: String, time: WallClock) throws -> OpaquePointer {
        guard var value = Int32(exactly: time.seconds) else {
            throw CameraError(.unsupported, "Date hors limites pour gphoto2.")
        }
        var widget: OpaquePointer?
        try check(gp_widget_new(GP_WIDGET_DATE, name, &widget))
        guard let widget else { throw CameraError(.other, "Réglage gphoto2 non créé.") }
        gp_widget_set_name(widget, name)
        gp_widget_set_value(widget, &value)
        return widget
    }

    static func makeText(name: String, value: String) throws -> OpaquePointer {
        var widget: OpaquePointer?
        try check(gp_widget_new(GP_WIDGET_TEXT, name, &widget))
        guard let widget else { throw CameraError(.other, "Réglage gphoto2 non créé.") }
        gp_widget_set_name(widget, name)
        _ = value.withCString { gp_widget_set_value(widget, $0) }
        return widget
    }

    static func text(_ widget: OpaquePointer) -> String? {
        guard let type = type(widget), [GP_WIDGET_TEXT, GP_WIDGET_RADIO, GP_WIDGET_MENU].contains(type) else { return nil }
        var value: UnsafeMutablePointer<CChar>?
        guard gp_widget_get_value(widget, &value) >= 0, let value else { return nil }
        return String(cString: value)
    }

    /// `datetimeutc` is skipped: its value is UTC, not the time on the camera's clock.
    static func findClock(in widget: OpaquePointer) -> OpaquePointer? {
        if type(widget) == GP_WIDGET_DATE, name(widget) != "datetimeutc" { return widget }
        for index in 0..<max(0, gp_widget_count_children(widget)) {
            var child: OpaquePointer?
            if gp_widget_get_child(widget, index, &child) >= 0, let child, let found = findClock(in: child) {
                return found
            }
        }
        return nil
    }
}
