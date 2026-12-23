import CameraCore
import SwiftUI

struct ContentView: View {
    @Bindable var model: CameraModel

    var body: some View {
        Group {
            if model.selection == nil {
                emptyState
            } else {
                Form {
                    if let message = model.errorMessage { errorSection(message) }
                    if let status = model.status {
                        clockSection(status)
                        if !status.texts.isEmpty { textsSection(status.texts) }
                        if !status.info.isEmpty { infoSection(status.info) }
                    } else if model.activity != .idle {
                        Section { ProgressView("Lecture de l'appareil…").frame(maxWidth: .infinity) }
                    }
                }
                .formStyle(.grouped)
                .scrollDisabled(true)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(width: 460)
        .navigationTitle(model.selection?.model ?? "Camera Utility")
        .navigationSubtitle(subtitle)
        .toolbar { toolbar }
    }

    private var subtitle: String {
        switch model.activity {
        case .idle: model.confirmation ?? ""
        case .reading: "Lecture…"
        case .synchronizing: "Réglage de l'heure…"
        case .saving: "Enregistrement…"
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if model.cameras.count > 1 {
            ToolbarItem {
                Picker("Appareil", selection: $model.selection) {
                    ForEach(model.cameras, id: \.self) { Text("\($0.model) (\($0.port))").tag(Optional($0)) }
                }
                .disabled(model.activity != .idle)
                .onChange(of: model.selection) { Task { await model.refresh() } }
            }
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Relire l'appareil", systemImage: "arrow.clockwise") { Task { await model.refresh() } }
                .help("Relire l'appareil")
                .disabled(!model.canRefresh)
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Aucun appareil", systemImage: "camera")
        } description: {
            Text(model.errorMessage ?? "Branchez l'appareil en USB et allumez-le.")
        }
        .frame(height: 260)
    }

    private func errorSection(_ message: String) -> some View {
        Section {
            Label {
                Text(message).fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
            }
        }
    }

    @ViewBuilder private func clockSection(_ status: CameraStatus) -> some View {
        if let clock = status.clock {
            Section {
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    time("Appareil", clock.camera.advanced(by: max(0, timeline.date.timeIntervalSince(clock.readAt))))
                }
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    time("Mac", WallClock(date: timeline.date, in: .autoupdatingCurrent))
                }
                HStack {
                    Label {
                        Text(ClockOffset.describe(clock.offset))
                    } icon: {
                        Image(systemName: status.isOnTime ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            .foregroundStyle(status.isOnTime ? .green : .orange)
                    }
                    Spacer()
                    if clock.writable {
                        Button("Régler l'heure") { Task { await model.synchronize() } }
                            .disabled(!model.canSynchronize)
                    }
                }
            } header: {
                Text("Date et heure")
            } footer: {
                if !clock.writable { Text("Cet appareil ne permet pas de régler l'heure par USB.") }
            }
        } else {
            Section("Date et heure") {
                Text("Cet appareil ne donne pas accès à son horloge.").foregroundStyle(.secondary)
            }
        }
    }

    private func time(_ title: String, _ value: WallClock) -> some View {
        LabeledContent(title) { Text(value.formatted()).monospacedDigit() }
    }

    private func textsSection(_ items: [TextSetting]) -> some View {
        Section {
            ForEach(items, id: \.name) { item in
                if item.writable {
                    TextField(item.label, text: Binding(get: { model.drafts[item.name] ?? "" },
                                                        set: { model.drafts[item.name] = $0 }),
                              prompt: Text("Vide"))
                        .onSubmit { Task { await model.saveTexts() } }
                } else {
                    LabeledContent(item.label, value: item.value)
                }
            }
            .disabled(model.activity != .idle)
            if items.contains(where: \.writable) {
                HStack {
                    Spacer()
                    Button("Enregistrer") { Task { await model.saveTexts() } }.disabled(!model.canSaveTexts)
                }
            }
        } header: {
            Text("Textes ajoutés aux photos")
        } footer: {
            Text("Les accents sont retirés, car l'appareil ne les accepte pas.")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func infoSection(_ items: [InfoItem]) -> some View {
        Section("Informations") {
            ForEach(items, id: \.name) { item in
                LabeledContent(item.name) {
                    Text(item.value).textSelection(.enabled).lineLimit(1).truncationMode(.middle).help(item.value)
                }
            }
        }
    }
}
