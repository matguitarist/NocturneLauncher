import DownloadKit
import Foundation

public enum UpdateCheck {
    public static let interval: TimeInterval = 24 * 3600

    public struct Notes: Codable, Equatable, Sendable {
        public var version: String
        public var published: Date?
        public var body: String
        public var page: URL?

        public init(version: String, published: Date?, body: String, page: URL?) {
            self.version = version
            self.published = published
            self.body = body
            self.page = page
        }
    }

    public struct Latest: Codable, Equatable, Sendable {
        public var release: GameRelease
        public var notes: [Notes]
        public var checkedAt: Date

        public init(release: GameRelease, notes: [Notes], checkedAt: Date) {
            self.release = release
            self.notes = notes
            self.checkedAt = checkedAt
        }

        public var version: String { release.version }

        public func notes(since installed: String) -> [Notes] {
            notes.filter { ReleaseVersion.isNewer($0.version, than: installed) }
        }
    }

    public static func isDue(lastCheck: Date?, now: Date = .now) -> Bool {
        guard let lastCheck else { return true }
        let age = now.timeIntervalSince(lastCheck)
        return age >= interval || age < 0
    }

    public static func fetch(session: URLSession = .shared, now: Date = .now) async throws(GameRelease.Failure) -> Latest {
        let release = try await GameRelease.latest(session: session)
        let notes = (try? await GameRelease.recentNotes(session: session)) ?? []
        return Latest(release: release, notes: notes, checkedAt: Date(timeIntervalSince1970: now.timeIntervalSince1970.rounded(.down)))
    }

    public static func read(from file: URL) -> Latest? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(Latest.self, from: data)
    }

    public static func write(_ latest: Latest, to file: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(latest).write(to: file, options: .atomic)
    }
}

extension GameRelease {
    static func recentNotes(session: URLSession = .shared) async throws(Failure) -> [UpdateCheck.Notes] {
        do {
            return notes(from: try await GitHubRelease.all(owner: owner, repo: repo, limit: 10, token: nil, options: options(session)))
        } catch {
            throw Failure(error)
        }
    }

    static func notes(from releases: [GitHubRelease]) -> [UpdateCheck.Notes] {
        releases.filter { !$0.isDraft && !$0.isPrerelease }
            .map { UpdateCheck.Notes(version: $0.version, published: $0.published, body: $0.notes, page: $0.page) }
            .sorted { ReleaseVersion.isNewer($0.version, than: $1.version) }
    }
}

public enum ReleaseNotes {
    public enum Block: Equatable, Sendable {
        case heading(String)
        case paragraph(String)
        case bullet(String)
    }

    public static func blocks(_ text: String) -> [Block] {
        var blocks: [Block] = []
        var current: Block?
        func flush() { if let current { blocks.append(current) }; current = nil }
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { flush(); continue }
            if line.hasPrefix("#") {
                flush()
                blocks.append(.heading(line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)))
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                flush()
                current = .bullet(String(line.dropFirst(2)))
            } else {
                switch current {
                case .bullet(let text) where raw.first == " " || raw.first == "\t": current = .bullet(text + " " + line)
                case .paragraph(let text): current = .paragraph(text + " " + line)
                default:
                    flush()
                    current = .paragraph(line)
                }
            }
        }
        flush()
        return blocks
    }
}
