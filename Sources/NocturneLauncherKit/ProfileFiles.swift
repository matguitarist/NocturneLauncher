import Foundation

public enum ProfileName {
    public static func clean(_ text: String, fallback: String) -> String {
        let words = text.split(whereSeparator: \.isWhitespace)
        return words.isEmpty ? fallback : words.joined(separator: " ")
    }

    public static func copy(of name: String, existing: [String], suffix: String) -> String {
        let taken = Set(existing)
        let first = "\(name) \(suffix)"
        if !taken.contains(first) { return first }
        var number = 2
        while taken.contains("\(first) \(number)") { number += 1 }
        return "\(first) \(number)"
    }

    public static func dated(_ name: String, date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let stamp = String(format: "%04d-%02d-%02d %02d-%02d", c.year!, c.month!, c.day!, c.hour!, c.minute!)
        let safe = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        return "\(safe) – \(stamp)"
    }
}

public enum ProfileFiles {
    static let notCopied: Set<String> = ["cache"]
    public static let settings = ["nocturnerecomp.toml"]

    public static func duplicate(_ profile: URL, to copy: URL) throws {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: copy, withIntermediateDirectories: true)
            for item in try fm.contentsOfDirectory(at: profile, includingPropertiesForKeys: nil) where !notCopied.contains(item.lastPathComponent) {
                try fm.copyItem(at: item, to: copy.appending(path: item.lastPathComponent))
            }
            try fm.createDirectory(at: copy.appending(path: "cache", directoryHint: .isDirectory), withIntermediateDirectories: true)
        } catch {
            try? fm.removeItem(at: copy)
            throw error
        }
    }

    public static func hasSaves(profile: URL) -> Bool {
        let userDir = profile.appending(path: "user", directoryHint: .isDirectory)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: userDir.path)) ?? []
        return !names.filter { !$0.hasPrefix(".") }.isEmpty
    }

    public static func keepSaves(profile: URL, in kept: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: kept, withIntermediateDirectories: true)
        do {
            for path in settings where fm.fileExists(atPath: profile.appending(path: path).path) {
                try fm.copyItem(at: profile.appending(path: path), to: kept.appending(path: path))
            }
            let userDir = profile.appending(path: "user", directoryHint: .isDirectory)
            if fm.fileExists(atPath: userDir.path) {
                try fm.moveItem(at: userDir, to: kept.appending(path: "user", directoryHint: .isDirectory))
            }
        } catch {
            try? fm.removeItem(at: kept)
            throw error
        }
    }
}
