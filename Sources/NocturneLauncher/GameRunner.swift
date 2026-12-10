import AppKit
import NocturneLauncherKit
import ProcessKit
import SwiftData

@MainActor
final class GameRunner {
    let profileID: UUID
    let startedAt = Date.now
    let log: URL
    private let process: Shell.RunningCommand
    private(set) var stoppedByUser = false
    let profileFolder: URL
    private(set) var pid: Int32 = 0

    static func logFolder(for profile: Profile) -> URL {
        DataFolder.url.appending(path: "Logs/\(profile.uuid.uuidString)", directoryHint: .isDirectory)
    }

    enum StartError: Error, Equatable {
        case gameMissing, couldNotStart(String)

        var message: String {
            switch self {
            case .gameMissing: String(localized: "NocturneRecomp.app is missing for this profile. Update or reinstall the profile.")
            case .couldNotStart(let reason): String(localized: "Unable to start NocturneRecomp: \(reason)")
            }
        }
    }

    init(
        profile: Profile,
        extraArguments: [String] = [],
        environment extra: [String: String] = [:],
        onExit: @escaping @MainActor (Int32) -> Void
    ) throws(StartError) {
        let fm = FileManager.default
        let prep: GameLaunch.Prepared
        do {
            prep = try GameLaunch.prepare(appBundle: profile.appBundle, profileFolder: profile.folder, extraArguments: extraArguments)
        } catch {
            throw .gameMissing
        }

        let logs = Self.logFolder(for: profile)
        try? fm.createDirectory(at: logs, withIntermediateDirectories: true)
        Self.pruneLogs(in: logs, keep: 4)
        let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false)).replacingOccurrences(of: ":", with: "-")
        log = logs.appending(path: "\(stamp).log")
        fm.createFile(atPath: log.path, contents: nil)
        profileID = profile.uuid
        profileFolder = profile.folder

        let options = Shell.Options(directory: prep.workingDirectory, environment: extra, stdout: .file(log), stderr: .merged)
        do {
            process = try Shell.start(prep.executable.path, prep.arguments, options: options) { output in
                let status = output.signal ?? output.status
                Task { @MainActor in onExit(status) }
            }
        } catch {
            throw .couldNotStart(error.localizedDescription)
        }
        pid = process.pid
    }

    var isRunning: Bool { process.isRunning }

    func stop() {
        stoppedByUser = true
        process.stop()
    }

    static func pruneLogs(in folder: URL, keep: Int) {
        let fm = FileManager.default
        let logs = ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "log" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in logs.dropFirst(keep) { try? fm.removeItem(at: old) }
    }
}

extension AppModel {
    var isPlaying: Bool { playStartedAt != nil || startingGame }

    func play(extraArguments: [String] = [], environment: [String: String] = [:]) async {
        guard game == nil, !startingGame, install == nil, let profile = currentProfile else { return }
        startingGame = true
        defer { startingGame = false }
        playFailure = nil
        lastGameFailure = nil
        if autoBackupBeforePlay, ProfileFiles(.nocturne).hasSaves(game: profile.folder) {
            if let zip = try? await SaveBackup(.nocturne).backup(saves: profile.savesFolder, into: DataFolder.backups(for: profile.uuid), profileName: profile.name, label: "before play") {
                log.post(.info, "Backed up saves before play: \(zip.lastPathComponent)", source: "Saves")
            }
        }
        log.post(.info, "Starting \(profile.name) (NocturneRecomp \(profile.gameVersion))", source: "Play")
        do {
            game = try GameRunner(profile: profile, extraArguments: extraArguments, environment: environment) { [weak self] status in
                self?.gameEnded(status: status)
            }
        } catch {
            log.post(.error, "\(error.message) (\(error))", source: "Play")
            playFailure = error
        }
    }

    func stopGame() {
        if game != nil { log.post(.info, "Stop", source: "Play") }
        game?.stop()
    }

    private func gameEnded(status: Int32) {
        guard let game else { return }
        let profiles = (try? context.fetch(FetchDescriptor<Profile>())) ?? []
        if let profile = profiles.first(where: { $0.uuid == game.profileID }) {
            profile.playTime += Date.now.timeIntervalSince(game.startedAt)
            profile.lastPlayedAt = .now
            try? context.save()
        }
        if GameReport.isFailure(status: status, stoppedByUser: game.stoppedByUser) {
            lastGameFailure = GameFailure(
                profile: game.profileID,
                log: game.log,
                status: status,
                pid: game.pid,
                profileFolder: game.profileFolder
            )
        }
        let seconds = Int(Date.now.timeIntervalSince(game.startedAt))
        log.post(
            status == 0 || game.stoppedByUser ? .info : .error,
            "The game ended after \(seconds) s with status \(status)\(game.stoppedByUser ? " (stopped)" : ""). Log: \(game.log.path)",
            source: "Play"
        )
        self.game = nil
    }
}

struct GameFailure: Equatable {
    var profile: UUID
    var log: URL
    var status: Int32
    var pid: Int32
    var profileFolder: URL
}

struct LogSheetItem: Identifiable, Equatable {
    var log: URL
    var profileName: String
    var id: URL { log }
}

extension AppModel {
    func showGameLog() {
        guard let failure = lastGameFailure else { return }
        let name = currentProfile?.name ?? Game.name
        logSheet = LogSheetItem(log: failure.log, profileName: name)
    }

    static var reportFolder: URL {
        Store.isOverridden ? DataFolder.url.appending(path: "Reports", directoryHint: .isDirectory) : URL.desktopDirectory
    }

    @discardableResult
    func reportProblem(reveal: Bool = true) async -> URL? {
        guard let failure = lastGameFailure else { return nil }
        let profile = currentProfile
        let files = GameReport.files(profile: failure.profileFolder, sessionLog: failure.log)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let about = """
        Nocturne Launcher \(version)
        NocturneRecomp \(profile?.gameVersion ?? "?")
        macOS \(ProcessInfo.processInfo.operatingSystemVersionString), arm64
        Exit code: \(failure.status)
        Date: \(Date.now.formatted(.iso8601))

        What happened, and roughly when:

        """
        let folder = Self.reportFolder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            let zip = try await GameReport.makeZip(files: files, about: about, in: folder)
            log.post(.info, "Saved a problem report with \(files.count) files: \(zip.path)", source: "Report")
            if reveal { NSWorkspace.shared.activateFileViewerSelecting([zip]) }
            reportError = nil
            return zip
        } catch {
            log.post(.error, "Report a Problem failed: \(error)", source: "Report")
            reportError = error == .nothingToReport
                ? String(localized: "The game left nothing to report.")
                : String(localized: "Unable to save the report. There may not be enough space on the disk.")
            return nil
        }
    }
}
