import Foundation
import LogKit
import ProcessKit

public enum GameReport {
    public static func isFailure(status: Int32, stoppedByUser: Bool) -> Bool {
        if stoppedByUser { return false }
        return status != 0
    }

    public static func files(profile: URL, sessionLog: URL?) -> [URL] {
        let fm = FileManager.default
        var files: [URL] = []
        if let sessionLog, fm.fileExists(atPath: sessionLog.path) { files.append(sessionLog) }
        let config = GameSettings.file(in: profile)
        if fm.fileExists(atPath: config.path) { files.append(config) }
        return files.filter { !isSensitive($0) }
    }

    static func isSensitive(_ url: URL) -> Bool {
        ["xex", "bin", "zip", "7z", "dmg", "sav"].contains(url.pathExtension.lowercased())
    }

    public enum Failure: Error, Equatable, Sendable {
        case nothingToReport
        case zipFailed
    }

    public static func makeZip(files: [URL], about: String, in folder: URL, port: String = Game.port, date: Date = .now) throws(Failure) -> URL {
        let fm = FileManager.default
        guard !files.isEmpty else { throw .nothingToReport }
        let stamp = date.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false)).replacingOccurrences(of: ":", with: "-")
        var zip = folder.appending(path: "\(port) report \(stamp).zip")
        var n = 2
        while fm.fileExists(atPath: zip.path) {
            zip = folder.appending(path: "\(port) report \(stamp) \(n).zip")
            n += 1
        }
        let staging = fm.temporaryDirectory.appending(path: "Nocturne-report-\(UUID())", directoryHint: .isDirectory)
        defer { try? fm.removeItem(at: staging) }
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            try Data(about.utf8).write(to: staging.appending(path: "about.txt"))
        } catch { throw .zipFailed }
        let output: Shell.Output
        do {
            output = try Shell.runSync(
                "/usr/bin/zip",
                ["-q", "-j", zip.path, staging.appending(path: "about.txt").path] + files.map(\.path),
                options: Shell.Options(stdout: .discard, stderr: .discard)
            )
        } catch { throw .zipFailed }
        guard output.succeeded else {
            try? fm.removeItem(at: zip)
            throw .zipFailed
        }
        return zip
    }

    public static let parser = GameLogParser()

    public static func parseLine(_ line: Substring) -> ParsedLine? {
        let text = line.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        var source = ""
        var message = Substring(text)
        if text.first == "[", let close = text.firstIndex(of: "]") {
            source = String(text[text.index(after: text.startIndex)..<close])
            message = text[text.index(after: close)...].drop { $0 == " " }
        }
        return ParsedLine(time: nil, level: level(of: message), source: source, message: String(message))
    }

    static func level(of message: Substring) -> LogLevel {
        let lower = message.lowercased()
        if ["error", "failed", "fatal", "crash", "cannot ", "can't "].contains(where: lower.contains) { return .error }
        if ["warning", "warn:"].contains(where: lower.contains) { return .warning }
        return .info
    }
}

public struct GameLogParser: LogParser {
    public func parse(_ text: String) -> LogDocument {
        var entries: [LogEntry] = []
        LogLines.forEach(in: text) { line in
            guard let parsed = GameReport.parseLine(line) else { return }
            entries.append(LogEntry(id: entries.count, time: "00:00:00", level: parsed.level, source: parsed.source, message: parsed.message))
        }
        return LogDocument(entries: entries)
    }
}
