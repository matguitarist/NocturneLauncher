import NocturneLauncherKit
import SwiftUI
import UniformTypeIdentifiers

struct WelcomePage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        LauncherWelcome(title: String(localized: "Play Symphony of the Night on This Mac"),
                        subtitle: String(localized: "Nocturne Launcher installs NocturneRecomp, a native static recompilation of Castlevania: Symphony of the Night (XBLA), using your own game package."),
                        subtitleWidth: 480,
                        announcement: title,
                        back: model.forceWelcome && model.currentProfile != nil ? { model.forceWelcome = false } : nil) {
            RomDropZone(verdict: verdict, isChecking: isChecking, title: title, detail: detail,
                        accessibilityLabel: String(localized: "Choose your XBLA package"),
                        accent: Palette.accent, cornerRadius: Radius.card, padding: Space.xxl,
                        choose: { model.showChooser = true }, drop: { url in Task { await model.choose(url) } },
                        decorate: { AnyView($0.gridProbe("drop-content", area: "drop-zone")) })
                .gridArea("drop-zone", inset: Space.xxl)
        } footer: {
            footer
        }
        .fileImporter(isPresented: $model.showChooser, allowedContentTypes: [.item]) { result in
            if case .success(let url) = result { Task { await model.choose(url) } }
        }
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

    private var verdict: RomVerdict? {
        switch model.welcome {
        case .ready: .match
        case .failed: .wrongGame
        case .empty, .checking: nil
        }
    }

    private var isChecking: Bool { model.isCheckingPackage }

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
        case .empty: String(localized: "Xbox 360 LIVE/STFS file, .zar, .zip, or .7z")
        case .checking(let name), .failed(_, let name): name
        case .ready: model.packages.map(\.name).joined(separator: ", ")
        }
    }
}
