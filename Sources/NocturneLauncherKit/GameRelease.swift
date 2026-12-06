import DownloadKit
import Foundation

/// NocturneRecomp's macOS build from its latest GitHub release (`birabittoh/NocturneRecomp`).
public struct GameRelease: Equatable, Sendable, Codable {
    public static let owner = "birabittoh"
    public static let repo = "NocturneRecomp"

    public var version: String
    public var tag: String
    public var dmgName: String
    public var dmgURL: URL
    public var size: Int
    public var sha256: String
    public var published: Date?

    public init(version: String, tag: String, dmgName: String, dmgURL: URL, size: Int, sha256: String, published: Date? = nil) {
        self.version = version
        self.tag = tag
        self.dmgName = dmgName
        self.dmgURL = dmgURL
        self.size = size
        self.sha256 = sha256
        self.published = published
    }

    public enum Failure: Error, Equatable, Sendable {
        case offline
        case github(Int)
        case badResponse
        case noMacBuild
        case noChecksum
        case damaged
    }

    public static var architecture: String {
        #if arch(arm64)
        "arm64"
        #else
        "amd64"
        #endif
    }

    static func options(_ session: URLSession, retry: RetryPolicy = .none) -> DownloadOptions {
        DownloadOptions(session: session, userAgent: "NocturneLauncher", retry: retry)
    }

    public static func latest(architecture: String = architecture, session: URLSession = .shared) async throws(Failure) -> GameRelease {
        let options = options(session)
        let response: GitHubRelease
        do { response = try await GitHubRelease.latest(owner: owner, repo: repo, token: nil, options: options) } catch { throw Failure(error) }
        let (release, asset) = try pick(response, architecture: architecture)
        let hash: String?
        do { hash = try await response.checksum(for: asset, options: options) } catch { throw Failure(error) }
        guard let hash else { throw .noChecksum }
        var verified = release
        verified.sha256 = hash
        return verified
    }

    static func pick(_ response: GitHubRelease, architecture: String) throws(Failure) -> (GameRelease, GitHubRelease.Asset) {
        let suffix = "-mac-\(architecture).dmg"
        guard let dmg = response.assets.first(where: { $0.name.hasPrefix("nocturnerecomp-") && $0.name.hasSuffix(suffix) }) else {
            throw .noMacBuild
        }
        let release = GameRelease(version: response.version, tag: response.tag, dmgName: dmg.name, dmgURL: dmg.url,
                                  size: Int(dmg.size), sha256: "", published: response.published)
        return (release, dmg)
    }

    public func dmgFile(in downloads: URL) -> URL {
        downloads.appending(path: version, directoryHint: .isDirectory).appending(path: dmgName)
    }

    public func isDownloaded(in downloads: URL) -> Bool {
        !sha256.isEmpty && (try? SHA256Hex.ofFile(dmgFile(in: downloads))) == sha256
    }

    public func download(into downloads: URL, session: URLSession = .shared,
                         progress: (@Sendable (Int, Int) -> Void)? = nil,
                         checking: (@Sendable () -> Void)? = nil) async throws -> URL {
        let final = dmgFile(in: downloads)
        let size = size
        do {
            try await Download.file(dmgURL, to: final, sha256: sha256, options: Self.options(session, retry: .standard)) { step in
                progress?(Int(step.received), step.total.map(Int.init) ?? size)
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled && Task.isCancelled {
            throw CancellationError()
        } catch let error as DownloadError {
            throw Failure(error)
        } catch let error as URLError {
            throw Failure(error)
        }
        checking?()
        return final
    }
}

extension GameRelease.Failure {
    init(_ error: any Error) {
        switch error {
        case let error as DownloadError where error.status != nil: self = .github(error.status ?? 0)
        case DownloadError.checksumMismatch: self = .damaged
        case DownloadError.badResponse, DownloadError.invalidChecksum, DownloadError.rangesNotSupported: self = .badResponse
        default: self = .offline
        }
    }
}
