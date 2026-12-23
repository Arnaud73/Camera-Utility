import CameraCore
import SwiftUI

struct ContentView: View {
    @Bindable var model: CameraModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if let status = model.status {
                clock(status)
                if !status.texts.isEmpty { Divider(); texts(status.texts); Divider() }
                if !status.info.isEmpty { info(status.info) }
            }
            if let message = model.errorMessage {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if model.selection != nil { actions }
        }
        .padding(20)
        .frame(width: 400, alignment: .leading)
    }

    @ViewBuilder private var header: some View {
        if model.cameras.count > 1 {
            Picker("Appareil", selection: $model.selection) {
                ForEach(model.cameras, id: \.self) { Text("\($0.model) (\($0.port))").tag(Optional($0)) }
            }
            .disabled(model.activity != .idle)
            .onChange(of: model.selection) { Task { await model.refresh() } }
        } else if let camera = model.selection {
            Label(camera.model, systemImage: "camera.fill").font(.title2.bold())
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Label("Aucun appareil", systemImage: "camera").font(.title2.bold())
                Text("Branchez l'appareil en USB et allumez-le.").foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private func clock(_ status: CameraStatus) -> some View {
        if let clock = status.clock {
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                    row("Appareil", clock.camera.advanced(by: max(0, timeline.date.timeIntervalSince(clock.readAt))).formatted())
                    row("Mac", WallClock(date: timeline.date, in: .autoupdatingCurrent).formatted())
                }
            }
            Label(ClockOffset.describe(clock.offset),
                  systemImage: status.isOnTime ? "checkmark.circle.fill" : "clock.badge.exclamationmark")
                .foregroundStyle(status.isOnTime ? .green : .orange)
            if !clock.writable {
                Text("Cet appareil ne permet pas de régler l'heure par USB.").foregroundStyle(.secondary)
            }
        } else {
            Text("Cet appareil ne donne pas accès à son horloge.").foregroundStyle(.secondary)
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        GridRow {
            Text(title).foregroundStyle(.secondary)
            Text(value).font(.title3.monospacedDigit())
        }
    }

    private func info(_ items: [InfoItem]) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
            ForEach(items, id: \.name) { item in
                GridRow {
                    Text(item.name).foregroundStyle(.secondary)
                    Text(item.value).textSelection(.enabled)
                }
            }
        }
        .font(.callout)
    }

    private func texts(_ items: [TextSetting]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Textes ajoutés aux photos").font(.headline)
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 8) {
                ForEach(items, id: \.name) { item in
                    GridRow {
                        Text(item.label).foregroundStyle(.secondary)
                        if item.writable {
                            TextField(item.label, text: Binding(get: { model.drafts[item.name] ?? "" },
                                                                set: { model.drafts[item.name] = $0 }),
                                      prompt: Text("Vide"))
                                .labelsHidden()
                                .textFieldStyle(.roundedBorder)
                                .onSubmit { Task { await model.saveTexts() } }
                        } else {
                            Text(item.value)
                        }
                    }
                }
            }
            HStack {
                Text("Les accents sont retirés, car l'appareil ne les accepte pas.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Enregistrer") { Task { await model.saveTexts() } }.disabled(!model.canSaveTexts)
            }
        }
        .disabled(model.activity != .idle)
    }

    private var actions: some View {
        HStack {
            Button("Régler l'heure") { Task { await model.synchronize() } }
                .buttonStyle(.borderedProminent)
                .disabled(!model.canSynchronize)
            Button("Relire") { Task { await model.refresh() } }
                .disabled(model.activity != .idle)
            Spacer()
            switch model.activity {
            case .idle:
                if let text = model.confirmation { Text(text).foregroundStyle(.secondary) }
            case .reading:
                ProgressView().controlSize(.small)
                Text("Lecture…").foregroundStyle(.secondary)
            case .synchronizing:
                ProgressView().controlSize(.small)
                Text("Réglage…").foregroundStyle(.secondary)
            case .saving:
                ProgressView().controlSize(.small)
                Text("Enregistrement…").foregroundStyle(.secondary)
            }
        }
    }
}
