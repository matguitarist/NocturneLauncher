import AppKit
import AppShellUpdates
import NocturneLauncherKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.settingsTab) {
            ForEach(SettingsTab.allCases) { tab in
                page(tab)
                    .tabItem { Label(tab.title, systemImage: tab.symbol) }
                    .tag(tab)
            }
        }
        .noInitialFocus()
    }

    @ViewBuilder
    private func page(_ tab: SettingsTab) -> some View {
        Form {
            switch tab {
            case .general: GeneralSettings()
            case .display: DisplaySettingsView()
            case .sound: SoundSettingsView()
            case .gameplay: GameplaySettingsView()
            case .appearance: AppearanceSettings()
            case .updates: UpdateSettings()
            }
        }
        .formStyle(.grouped)
        .fitsContent()
        .frame(width: 540)
    }
}

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, display, sound, gameplay, appearance, updates

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .display: String(localized: "Display")
        case .sound: String(localized: "Sound")
        case .gameplay: String(localized: "Gameplay")
        case .appearance: String(localized: "Appearance")
        case .updates: String(localized: "Updates")
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .display: "display"
        case .sound: "speaker.wave.2"
        case .gameplay: "sparkles"
        case .appearance: "paintpalette"
        case .updates: "arrow.triangle.2.circlepath"
        }
    }
}

struct GeneralSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Section("Language") {
            Picker("Language", selection: $model.language) {
                Text("System (\(AppLanguage.systemName))").tag(AppLanguage.system)
                ForEach(AppLanguage.available, id: \.self) { language in
                    Text(verbatim: language.name).tag(language)
                }
            }
            if model.language != AppLanguage.atLaunch {
                HStack {
                    Text("The new language applies after a restart.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Restart Now") { AppLanguage.relaunch() }
                }
            }
        }
        PackageSettingsSection()
        Section {
            Toggle("Back up saves automatically before playing", isOn: $model.autoBackupBeforePlay)
        } header: {
            Text("Saves")
        } footer: {
            Text("Saves are always backed up automatically before updating NocturneRecomp.")
        }
        GameArtSection()
        DataFolderSection()
        AboutSection()
    }
}

struct PackageSettingsSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            ForEach(XBLARelease.allCases) { release in
                LabeledContent(release.shortName) {
                    if let pkg = model.package(for: release) {
                        Text(verbatim: pkg.name)
                            .truncationMode(.middle)
                            .lineLimit(1)
                            .help(pkg.path)
                    } else {
                        Text("Not added").foregroundStyle(.secondary)
                    }
                }
            }
            HStack {
                Spacer()
                Button("Choose XBLA Package…") {
                    model.sidebar = .play
                    model.forceWelcome = true
                    model.showChooser = true
                }
                .disabled(model.isPlaying || model.install != nil)
            }
        } header: {
            Text("XBLA Packages")
        } footer: {
            Text("Either World or Japan is enough to play. Adding both unlocks Japan's story movies, Japanese voices, and Dracula X artwork.")
        }
    }
}

struct DataFolderSection: View {
    @Environment(AppModel.self) private var model
    @State private var choosing = false
    @State private var size: Int64?

    var body: some View {
        let folder = DataFolder.url
        Section {
            LabeledContent("Location") {
                Text(verbatim: folder.path(percentEncoded: false).replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                    .truncationMode(.middle)
                    .lineLimit(1)
                    .textSelection(.enabled)
                    .help(folder.path(percentEncoded: false))
            }
            LabeledContent("Size") {
                Text(size.map { $0.formatted(.byteCount(style: .file).locale(.app)) } ?? String(localized: "Calculating…"))
            }
            if let move = model.dataMove {
                ProgressView(value: Double(move.done), total: Double(max(move.total, 1))) {
                    Text("Moving the data folder…")
                }
            }
            if DataFolder.isMissing {
                Label("The disk with the data folder isn't connected. Connect it, then reopen Nocturne Launcher.", systemImage: "externaldrive.badge.exclamationmark")
                    .symbolRenderingMode(.multicolor)
            }
            if let error = model.dataMoveError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
            }
            HStack {
                Spacer()
                Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
                    .help("Show the data folder in Finder")
                    .disabled(DataFolder.isMissing)
                Button("Move…") { choosing = true }
                    .help("Move profiles, saves and logs to another folder, such as an external drive")
                    .disabled(model.game != nil || model.install != nil || model.dataMove != nil || DataFolder.isMissing)
            }
        } header: {
            Text("Data Folder")
        } footer: {
            Text(footer)
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
            guard case .success(let parent) = result else { return }
            Task {
                await model.moveDataFolder(into: parent)
                await measure()
            }
        }
        .task { await measure() }
    }

    private var footer: String {
        if model.game != nil { return String(localized: "Quit the game to move the data folder.") }
        if model.install != nil { return String(localized: "Wait for the install to finish to move the data folder.") }
        return String(localized: "Profiles with their saves, mods, and logs. Moving copies them, checks the copy, then deletes the old folder.")
    }

    private func measure() async {
        size = await Task.detached(priority: .utility) { DataFolder.size() }.value
    }
}

struct AboutSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            LabeledContent("Nocturne Launcher", value: UpdateSettings.version)
            LabeledContent("NocturneRecomp") {
                Text(model.newestVersion.map { String(localized: "Version \($0)") } ?? String(localized: "Not installed yet"))
            }
            LabeledContent("Made by") {
                Text(verbatim: Credits.portAuthor)
            }
            LabeledContent("License") {
                Link(Credits.portLicenseName, destination: Credits.nocturneRecompLicense)
            }
            HStack {
                Link("NocturneRecomp", destination: Credits.nocturneRecomp)
                Spacer()
                Link("ReXGlue SDK", destination: Credits.rexglueSDK)
                Spacer()
                Link("SOTN Decomp", destination: Credits.sotnDecomp)
            }
        } header: {
            Text("About")
        } footer: {
            Text("Nocturne Launcher ships no game files. Unofficial: not affiliated with Konami or NocturneRecomp's authors.")
        }
    }
}

enum AboutCredits {
    @MainActor static func credits(version: String?) -> [AboutPanel.Credit] {
        let installed = version.map { String(localized: "NocturneRecomp \($0) installed") } ?? String(localized: "NocturneRecomp not installed yet")
        return [
            .text(installed + "\n" + String(localized: "NocturneRecomp is by \(Credits.portAuthor), built on ReXGlue SDK.")),
            .links([
                ("NocturneRecomp", Credits.nocturneRecomp),
                ("MIT", Credits.nocturneRecompLicense),
                ("ReXGlue SDK", Credits.rexglueSDK),
            ]),
            .text(String(localized: "Nocturne Launcher ships no copyrighted game files.")),
        ]
    }

    @MainActor static func make(version: String?) -> NSAttributedString { AboutPanel.text(credits(version: version)) }

    @MainActor static func show(version: String?) { AboutPanel.show(credits(version: version)) }
}

struct UpdateSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Section("Automatic Updates") {
            Toggle(isOn: $model.checksForUpdates) {
                Text("Check for updates automatically")
                Text(updatesNote)
            }
            .disabled(!AppUpdater.shared.isAvailable)
            LabeledContent("Version \(Self.version)") {
                Button("Check Now") { AppUpdater.shared.checkForUpdates() }
                    .disabled(!AppUpdater.shared.isAvailable)
            }
        }
        Section("NocturneRecomp Releases") {
            LabeledContent("Latest on GitHub") {
                Text(model.latestRelease?.version ?? String(localized: "Not checked yet"))
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Check NocturneRecomp Now") {
                    Task { await model.checkForGameUpdates(force: true) }
                }
                .disabled(model.checkingGameUpdates || model.install != nil)
            }
        }
    }

    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?" }

    private var updatesNote: String {
        guard AppUpdater.shared.isAvailable else { return String(localized: "Updates are off in this build.") }
        guard let last = AppUpdater.shared.lastCheck else { return String(localized: "Looks once a day for a new version on GitHub.") }
        return String(localized: "Looks once a day for a new version on GitHub. Last checked \(last.formatted(.relative(presentation: .named))).")
    }
}
