import NocturneLauncherKit
import SwiftUI
import UniformTypeIdentifiers

struct WelcomePage: View {
    @Environment(AppModel.self) private var model
    @State private var dropTargeted = false

    var body: some View {
        @Bindable var model = model
        VStack(spacing: Space.xxl) {
            VStack(spacing: Space.sm) {
                Text("Play Symphony of the Night on This Mac")
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                Text("Nocturne Launcher installs NocturneRecomp, a native static recompilation of Castlevania: Symphony of the Night (XBLA), using your own game package.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 480)
            }
            dropZone
            footer
            if model.forceWelcome, model.currentProfile != nil {
                Button("Back to Play") { model.forceWelcome = false }
                    .buttonStyle(.borderless)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(Space.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fileImporter(isPresented: $model.showChooser, allowedContentTypes: [.item]) { result in
            if case .success(let url) = result { Task { await model.choose(url) } }
        }
        .onChange(of: model.welcome) {
            AccessibilityNotification.Announcement(title).post()
        }
    }

    private var dropZone: some View {
        Button { if !isChecking { model.showChooser = true } } label: {
            VStack(spacing: Space.md) {
                Group {
                    if isChecking {
                        ProgressView().controlSize(.large)
                    } else {
                        Image(systemName: symbol)
                            .font(.system(size: 40))
                            .foregroundStyle(symbolStyle)
                    }
                }
                .frame(height: 48)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail {
                    Text(detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gridProbe("drop-content", area: "drop-zone")
            .padding(Space.xxl)
            .frame(width: 440, height: 216)
            .cardBackground(highlighted: dropTargeted)
            .gridArea("drop-zone", inset: Space.xxl)
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(dropTargeted ? Palette.accent : borderColor, style: StrokeStyle(lineWidth: 2, dash: [8, 4]))
            }
            .contentShape(.rect(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Choose your XBLA package")
        .accessibilityValue(title)
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first, !isChecking else { return false }
            Task { await model.choose(url) }
            return true
        } isTargeted: { dropTargeted = $0 }
    }

    @ViewBuilder private var footer: some View {
        switch model.welcome {
        case .ready:
            VStack(spacing: Space.sm) {
                Button("Install NocturneRecomp") { model.startInstall() }
                    .disabled(model.install != nil)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                Button("Add Another Package (World / Japan)…") { model.showChooser = true }
                    .buttonStyle(.borderless)
            }
        case .failed:
            Button("Choose Another…") { model.showChooser = true }
                .controlSize(.large)
        case .empty, .checking:
            VStack(spacing: Space.md) {
                HStack(spacing: Space.md) {
                    Button("Choose XBLA Package…") { model.showChooser = true }
                        .controlSize(.large)
                        .disabled(isChecking)
                    Button("Install NocturneRecomp First") { model.startInstall() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(isChecking || model.install != nil)
                }
                Text("Drop your World and/or Japan XBLA LIVE package here, or install NocturneRecomp and pick it from its built-in start screen.")
                    .font(.callout)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 460)
            }
        }
    }

    private var isChecking: Bool { model.isCheckingPackage }

    private var symbol: String {
        switch model.welcome {
        case .ready: "checkmark.circle.fill"
        case .failed: "xmark.octagon.fill"
        case .empty, .checking: "arrow.down.doc"
        }
    }

    private var verdictColor: Color? {
        switch model.welcome {
        case .ready: .green
        case .failed: .red
        case .empty, .checking: nil
        }
    }

    private var symbolStyle: AnyShapeStyle {
        verdictColor.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary)
    }

    private var borderColor: Color {
        verdictColor?.opacity(0.7) ?? Color.secondary.opacity(0.4)
    }

    private var title: String {
        switch model.welcome {
        case .empty: return String(localized: "Drop your XBLA LIVE package here, or choose it.")
        case .checking: return String(localized: "Checking your XBLA package…")
        case .failed(let problem, _): return problem.message
        case .ready:
            let names = model.packages.map(\.release.shortName).sorted().joined(separator: " + ")
            return String(localized: "XBLA package verified (\(names))")
        }
    }

    private var detail: String? {
        switch model.welcome {
        case .empty: String(localized: "Xbox 360 LIVE/STFS file (no extension), .zip, or .7z")
        case .checking(let name), .failed(_, let name): name
        case .ready: model.packages.map(\.name).joined(separator: ", ")
        }
    }
}
