import SwiftUI

@main
struct CameraUtilityApp: App {
    @State private var model = CameraModel(client: HelperClient())

    var body: some Scene {
        Window("Camera Utility", id: "main") {
            ContentView(model: model).task { await model.watch() }
        }
        .windowResizability(.contentSize)
        .commands {
            CommandMenu("Appareil") {
                Button("Régler l'heure") { Task { await model.synchronize() } }
                    .keyboardShortcut("t")
                    .disabled(!model.canSynchronize)
                Button("Enregistrer les textes") { Task { await model.saveTexts() } }
                    .keyboardShortcut("s")
                    .disabled(!model.canSaveTexts)
                Divider()
                Button("Relire l'appareil") { Task { await model.refresh() } }
                    .keyboardShortcut("r")
                    .disabled(!model.canRefresh)
            }
        }
    }
}
