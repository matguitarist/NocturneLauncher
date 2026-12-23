import AppKit
import AppShellUpdates
import AppTestKit
import DownloadKit
import FileKit
import LogKit
import LogKitUI
import NocturneLauncherKit
import ProcessKit
import SwiftData
import SwiftUI

@main
struct NocturneLauncherApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel(container: Store.makeContainer())

    init() {
        ThemeStore.configure(brand: AccentOption(id: "brand", name: "Crimson Moon", shades: .init(light: 0xFCA5A5, base: 0xBE123C, deep: 0x881337)))
    }

    var body: some Scene {
        Window("Nocturne Launcher", id: "main") {
            ContentView()
                .environment(model)
                .whatsNew(app: "Nocturne Launcher", repository: "matguitarist/NocturneLauncher")
                .themed()
                .overlay { if GridOverlay.enabled { GridOverlay() } }
                .frame(minWidth: 820, minHeight: 520)
                .modelContainer(model.container)
        }
        .defaultSize(width: 1000, height: 680)
        .windowToolbarStyle(.unified)
        .commands {
            SidebarCommands()
            ToolbarCommands()
            CommandGroup(replacing: .newItem) {
                Button("Choose XBLA Package…") { model.sidebar = .play; model.forceWelcome = true; model.showChooser = true }
                    .keyboardShortcut("o")
                    .disabled(model.isCheckingPackage)
            }
            CommandMenu("Game") {
                Button("Play") { model.sidebar = .play; Task { await model.play() } }
                    .keyboardShortcut("r")
                    .disabled(model.isPlaying || model.install != nil || model.currentProfile == nil)
                Button("Stop") { model.sidebar = .play; model.confirmStop = true }
                    .keyboardShortcut(".")
                    .disabled(!model.isPlaying)
                Divider()
                Button("Check for NocturneRecomp Updates") { Task { await model.checkForGameUpdates(force: true) } }
                    .disabled(model.checkingGameUpdates || model.install != nil)
            }
            CommandMenu("Profile") {
                let profile = model.currentProfile
                let off = profile == nil || model.renameTarget != nil || model.deleteTarget != nil
                Button("Rename…") { model.renameTarget = profile }
                    .disabled(off)
                Button("Duplicate") { if let profile { model.startDuplicate(profile) } }
                    .keyboardShortcut("d")
                    .disabled(off || model.duplicating || profile.map(model.isBusy) == true)
                Button("Show in Finder") { if let profile { model.reveal(profile) } }
                    .keyboardShortcut("r", modifiers: [.command, .option])
                    .disabled(off)
                Divider()
                Button("Back Up Saves") { if let profile { model.startBackup(profile) } }
                    .keyboardShortcut("b")
                    .disabled(off || model.backingUp || model.backupsFor != nil)
                Button("Saves…") { model.backupsFor = profile }
                    .keyboardShortcut("b", modifiers: [.command, .shift])
                    .disabled(off || model.backupsFor != nil)
                Divider()
                Button("Delete…") { model.deleteTarget = profile }
                    .keyboardShortcut(.delete)
                    .disabled(off || profile.map(model.isBusy) == true)
            }
            PageCommands(pages: SidebarItem.allCases, title: \.title) { model.sidebar = $0 }
            StandardCommands(
                app: "Nocturne Launcher",
                repository: "matguitarist/NocturneLauncher",
                updates: AppUpdates(isAvailable: AppUpdater.shared.isAvailable) { AppUpdater.shared.checkForUpdates() },
                about: { AboutCredits.show(version: model.newestVersion) },
                log: .page { model.sidebar = .log },
                logShortcut: KeyboardShortcut("l", modifiers: [.command, .option])
            ) {
                Button("NocturneRecomp on GitHub") {
                    NSWorkspace.shared.open(Credits.nocturneRecomp)
                }
            }
        }

        Settings {
            SettingsView()
                .environment(model)
                .themed()
        }
        .windowResizability(.contentSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        _ = AppUpdater.shared
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@Observable
final class AppModel {
    var sidebar: SidebarItem? = .play
    var gameArt: GameArt = GameArt()
    var showsArt = Store.isOverridden || UserDefaults.standard.object(forKey: AppModel.showsArtKey) as? Bool ?? true {
        didSet {
            if !Store.isOverridden { UserDefaults.standard.set(showsArt, forKey: AppModel.showsArtKey) }
            refreshArt()
        }
    }
    var artFolder: URL? = Store.isOverridden ? nil : UserDefaults.standard.string(forKey: AppModel.artFolderKey).map { URL(fileURLWithPath: $0, isDirectory: true) } {
        didSet {
            if !Store.isOverridden { UserDefaults.standard.set(artFolder?.path, forKey: AppModel.artFolderKey) }
            refreshArt()
        }
    }
    var settingsTab: SettingsTab = .general
    var language = AppLanguage.current {
        didSet { language.apply() }
    }
    var checksForUpdates = AppUpdater.shared.automaticallyChecks {
        didSet { AppUpdater.shared.automaticallyChecks = checksForUpdates }
    }
    var autoBackupBeforePlay = Store.isOverridden ? false : UserDefaults.standard.bool(forKey: "autoBackupBeforePlay") {
        didSet {
            if !Store.isOverridden { UserDefaults.standard.set(autoBackupBeforePlay, forKey: "autoBackupBeforePlay") }
        }
    }

    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let log = Store.log
    let logViewer: LogViewerModel

    var welcome: WelcomeState = .empty
    var showChooser = false
    var selection: UUID?
    var forceWelcome = false

    var profiles: [Profile] {
        (try? context.fetch(FetchDescriptor<Profile>(sortBy: [SortDescriptor(\.installedAt, order: .reverse)]))) ?? []
    }

    var packages: [PackageSource] {
        (try? context.fetch(FetchDescriptor<PackageSource>())) ?? []
    }

    func package(for release: XBLARelease) -> PackageSource? {
        packages.first { $0.release == release }
    }

    var newestVersion: String? { profiles.first?.gameVersion }

    var currentProfile: Profile? {
        profiles.first { $0.uuid == selection } ?? profiles.first
    }

    var game: GameRunner? { didSet { playStartedAt = game?.startedAt } }
    var playStartedAt: Date?
    var startingGame = false
    var playFailure: GameRunner.StartError?
    var confirmStop = false
    var lastGameFailure: GameFailure?
    var logSheet: LogSheetItem?
    var reportError: String?

    var install: InstallState?
    var installTask: Task<Void, Never>?

    var latestRelease: UpdateCheck.Latest?
    var checkingGameUpdates = false

    var dataMove: (done: Int64, total: Int64)?
    var dataMoveError: String?
    var dataFolderMoves = 0

    var renameTarget: Profile?
    var deleteTarget: Profile?
    var duplicating = false
    var profileMessage: ProfileMessage?
    var backupsFor: Profile?
    var backingUp = false
    var backupMessage: String?
    var backupError: String?

    var isCheckingPackage: Bool {
        if case .checking = welcome { return true }
        return false
    }

    init(container: ModelContainer) {
        self.container = container
        logViewer = LogViewerModel(store: Store.log)
        if !packages.isEmpty { welcome = .ready }
    }

    func choose(_ url: URL) async {
        welcome = .checking(url.lastPathComponent)
        let result = await Task.detached(priority: .userInitiated) { () async -> Result<PackageCheck.Package, PackageCheck.Problem> in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do throws(PackageCheck.Problem) { return .success(try await PackageCheck.check(url)) } catch { return .failure(error) }
        }.value
        switch result {
        case .success(let found):
            log.post(.info, "XBLA package accepted (\(found.release.shortName)): \(found.url.path)", source: "Package")
            for old in packages where old.release == found.release { context.delete(old) }
            context.insert(PackageSource(package: found))
            try? context.save()
            welcome = .ready
            // If a profile already exists, also extract this release into it immediately.
            if let profile = currentProfile {
                let folder = profile.folder
                do {
                    try await Task.detached(priority: .userInitiated) {
                        try await ProfileBuilder.installPackage(found, into: folder)
                    }.value
                    log.post(.info, "Extracted \(found.release.folderName) into \(profile.name)", source: "Package")
                } catch {
                    log.post(.error, "Failed to extract \(found.release.folderName): \(error)", source: "Package")
                }
            }
            refreshArt()
        case .failure(let problem):
            log.post(.warning, "Package refused: \(url.path): \(problem)", source: "Package")
            welcome = .failed(problem, url.lastPathComponent)
        }
    }

    func moveDataFolder(into parent: URL) async {
        guard game == nil, install == nil, dataMove == nil else { return }
        dataMoveError = nil
        dataMove = (0, 0)
        let source = DataFolder.url
        let keeping = DataFolder.keeping(for: source)
        let result = await Task.detached(priority: .userInitiated) { () -> Result<URL, FolderMove.Failure> in
            let scoped = parent.startAccessingSecurityScopedResource()
            defer { if scoped { parent.stopAccessingSecurityScopedResource() } }
            return Result { () throws(FolderMove.Failure) in
                try FolderMove.move(source, into: parent, keeping: keeping) { done, total in
                    Task { @MainActor in self.dataMove = (done, total) }
                }
            }
        }.value
        switch result {
        case .success(let moved):
            log.post(.info, "Moved the data folder from \(source.path) to \(moved.path)", source: "Data")
            DataFolder.setLocation(moved)
            dataFolderMoves += 1
        case .failure(let failure):
            log.post(.error, "Unable to move the data folder to \(parent.path): \(failure)", source: "Data")
            dataMoveError = failure.message
        }
        dataMove = nil
    }

    func load() {
        let count = (try? context.fetchCount(FetchDescriptor<Profile>())) ?? 0
        log.post(.info, "Opened the database (\(count) profiles)", source: "App")
        refreshArt()
        latestRelease = UpdateCheck.read(from: DataFolder.updateCache)
        if DataFolder.isMissing {
            log.post(.warning, "The data folder's disk isn't connected: \(DataFolder.url.path)", source: "Data")
        }
        if !Store.isOverridden, !profiles.isEmpty, UpdateCheck.isDue(lastCheck: latestRelease?.checkedAt) {
            Task { await checkForGameUpdates(force: false) }
        }
    }
}

nonisolated enum Store {
    static var isOverridden: Bool { TestRun.isTestRun() }

    static var url: URL {
        if let test = TestRun.store() { return test }
        let dir = URL.applicationSupportDirectory.appending(path: "NocturneLauncher", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "NocturneLauncher.store")
    }

    static func makeContainer() -> ModelContainer {
        do {
            return try ModelContainer(for: Profile.self, PackageSource.self, configurations: ModelConfiguration(url: url))
        } catch {
            fatalError("Could not open the database at \(url.path): \(error)")
        }
    }

    static var logURL: URL {
        isOverridden ? url.deletingPathExtension().appendingPathExtension("log") : LogStore.defaultFileURL(app: "NocturneLauncher")
    }

    @MainActor static let log = LogStore(fileURL: logURL)
}

nonisolated enum DataFolder {
    private static let key = "dataFolderPath"

    static var defaultURL: URL {
        if let test = TestRun.store() {
            return test.deletingPathExtension().appendingPathExtension("data")
        }
        return URL.applicationSupportDirectory.appending(path: "NocturneLauncher", directoryHint: .isDirectory)
    }

    static var url: URL {
        if Store.isOverridden { return defaultURL }
        if let saved = UserDefaults.standard.string(forKey: key), !saved.isEmpty {
            return URL(fileURLWithPath: saved, isDirectory: true)
        }
        return defaultURL
    }

    static func setLocation(_ folder: URL) {
        if Store.isOverridden { return }
        UserDefaults.standard.set(folder.path, forKey: key)
    }

    static var isMissing: Bool {
        guard !Store.isOverridden, let saved = UserDefaults.standard.string(forKey: key), !saved.isEmpty else { return false }
        return !FileManager.default.fileExists(atPath: saved)
    }

    static func keeping(for source: URL) -> Set<String> {
        ["NocturneLauncher.store", "NocturneLauncher.store-shm", "NocturneLauncher.store-wal"]
    }

    static var profiles: URL { url.appending(path: "Profiles", directoryHint: .isDirectory) }
    static var downloads: URL { url.appending(path: "Downloads", directoryHint: .isDirectory) }
    static var releases: URL { url.appending(path: "Releases", directoryHint: .isDirectory) }
    static var keptSaves: URL { url.appending(path: "Kept Saves", directoryHint: .isDirectory) }
    static var updateCache: URL { url.appending(path: "latest-release.json") }

    static func appBundle(version: String) -> URL {
        releases.appending(path: "\(version)/\(Game.appBundleName)", directoryHint: .isDirectory)
    }

    static func backups(for profileID: UUID) -> URL {
        url.appending(path: "Backups/\(profileID.uuidString)", directoryHint: .isDirectory)
    }

    static func size() -> Int64 {
        FolderMove.size(of: url, excluding: keeping(for: url))
    }
}
