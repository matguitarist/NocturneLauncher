import Foundation
import LauncherKit

/// Problem reports and the game log, through LauncherKit's ProblemReport and GameLog.
public enum GameReport {
    /// The shared report rules, plus what only this launcher keeps beside a profile: the NocturneRecomp DMG and saves.
    public static let report = ProblemReport(excluded: ProblemReport.standardExcluded.union(["dmg", "sav"]))

    /// The game log's parser.
    public static let parser = GameLog.Parser()

    public static func isFailure(status: Int32, stoppedByUser: Bool) -> Bool {
        ProblemReport.isFailure(status: status, stoppedByUser: stoppedByUser, crashFilesBefore: [], after: [])
    }

    public static func files(profile: URL, sessionLog: URL?) -> [URL] {
        let fm = FileManager.default
        var files: [URL] = []
        if let sessionLog, fm.fileExists(atPath: sessionLog.path) { files.append(sessionLog) }
        let config = GameSettings.file(in: profile)
        if fm.fileExists(atPath: config.path) { files.append(config) }
        return files.filter(report.mayInclude)
    }

    /// The report zip, "<port> report <date>.zip" in `folder`, with `about` as about.txt.
    public static func makeZip(files: [URL], about: String, in folder: URL, port: String = Game.port, date: Date = .now) async throws(ProblemReport.Failure) -> URL {
        try await report.makeZip(files: files, about: about, in: folder, game: port, date: date)
    }
}
