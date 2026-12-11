import AVKit
import SnipCore
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var model = AppModel.shared
    @State private var updater = Updater.shared
    @State private var dropTargeted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 14) {
            if case .ready(let version) = updater.state {
                UpdateBanner(version: version, exporting: model.isExporting) { updater.restart() }
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
            if model.hasVideo {
                EditorView(model: model)
            } else {
                EmptyStateView(targeted: dropTargeted, loading: model.loading) { model.showOpenPanel() }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.snipBackground)
        .tint(.bruyere)
        .focusEffectDisabled()
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: updater.state)
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            model.open(url)
            return true
        } isTargeted: { dropTargeted = $0 }
        .navigationTitle(model.url?.lastPathComponent ?? "Snip")
        .toolbar {
            ToolbarItemGroup {
                Button { model.showOpenPanel() } label: { Label("Open", systemImage: "folder") }
                    .help("Open a video (⌘O)")
                    .focusable(false)
                Button { model.beginTrim() } label: { Label("Trim", systemImage: "timeline.selection") }
                    .help("Show the trim handles (⌘T)")
                    .disabled(!model.canTrim)
                Toggle(isOn: Binding(get: { model.cropOn }, set: { _ in model.toggleCrop() })) {
                    Label("Crop", systemImage: "crop")
                }
                .tint(Color.bruyere)
                .help("Crop the picture (C)")
                .disabled(!model.hasVideo || model.isTrimming || model.isExporting)
            }
        }
        .toolbarBackground(Color.snipBackground, for: .windowToolbar)
        .alert(model.notice?.title ?? "", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
            Button("Close", role: .cancel) { model.notice = nil }
        } message: {
            Text(model.notice?.message ?? "")
        }
    }
}

struct EmptyStateView: View {
    let targeted: Bool
    let loading: Bool
    let choose: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "scissors")
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(Color.bruyere)
                .frame(width: 84, height: 84)
                .background(Color.bruyere.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            Text(loading ? "Opening…" : "Drop a video here")
                .font(.system(size: 22, weight: .semibold))
            Text("Snip trims and crops videos right on your Mac.\nDrag a .mov or .mp4 onto this window or onto the Dock icon.")
                .font(.system(size: 13))
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Button("Choose a video…", action: choose)
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 6)
                .disabled(loading)
        }
        .padding(48)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Color.bruyere.opacity(targeted ? 0.9 : 0.25), style: StrokeStyle(lineWidth: targeted ? 2.5 : 1.5, dash: [7, 6]))
                .padding(10)
        }
    }
}

struct EditorView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                if let player = model.player {
                    PlayerContainer(player: player, cropOn: model.cropOn)
                }
                if model.cropOn, let info = model.info {
                    CropOverlay(model: model, display: info.displaySize)
                }
            }
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))

            Card {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(model.trimRange == nil ? "Whole video" : "Trimmed")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.secondaryText)
                        Text(model.trimSummary)
                            .font(.system(size: 13).monospacedDigit())
                    }
                    if model.trimRange != nil && !model.isTrimming {
                        Button("Reset") { model.clearTrim() }
                            .buttonStyle(QuietButtonStyle())
                            .help("Use the whole video again")
                    }

                    Spacer(minLength: 8)

                    if model.cropOn {
                        Picker("Aspect", selection: Binding(get: { model.aspect }, set: { model.setAspect($0) })) {
                            ForEach(AspectPreset.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                    }
                    VStack(alignment: .trailing, spacing: 3) {
                        Text("Output")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.secondaryText)
                        Text(verbatim: "\(Int(model.outputSize.width)) × \(Int(model.outputSize.height)) px")
                            .font(.system(size: 13).monospacedDigit())
                    }

                    ExportControl(model: model)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }
        }
    }
}

struct ExportControl: View {
    @Bindable var model: AppModel

    var body: some View {
        switch model.exportState {
        case .running(let progress):
            HStack(spacing: 10) {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .frame(width: 140)
                Button("Cancel") { model.cancelExport() }
                    .buttonStyle(QuietButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
        case .saved(let url):
            HStack(spacing: 10) {
                Label("Saved", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Color.bruyere)
                    .fixedSize()
                    .help(url.lastPathComponent)
                Button("Export") { model.export() }
                    .buttonStyle(PrimaryButtonStyle())
            }
        case .idle:
            Button("Export") { model.export() }
                .buttonStyle(PrimaryButtonStyle())
                .help("Save next to the original (⌘E)")
        }
    }
}

struct UpdateBanner: View {
    let version: String
    let exporting: Bool
    let restart: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.down.circle.fill").foregroundStyle(Color.bruyere)
            Text("Snip \(version) is ready.")
                .font(.system(size: 13, weight: .medium))
            Button("Restart", action: restart)
                .buttonStyle(QuietButtonStyle())
                .disabled(exporting)
                .help(exporting ? "Available once the export finishes" : "Restart Snip to use the new version")
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .background(Color.card, in: Capsule())
    }
}
