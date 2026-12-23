import SwiftUI

@main
struct CameraUtilityApp: App {
    @State private var model = CameraModel(client: HelperClient())

    var body: some Scene {
        Window("Camera Utility", id: "main") {
            ContentView(model: model).task { await model.watch() }
        }
        .windowResizability(.contentSize)
    }
}
