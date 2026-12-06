import ArchiveKit
import Foundation

/// Checks an XBLA `LIVE`/STFS package (plain file or inside `.zip`/`.7z`) against NocturneRecomp's
/// supported World (`xbla-world`) and Japan (`xbla-jp`) releases.
public enum PackageCheck {
    public enum Kind: String, Codable, Equatable, Sendable {
        case file, zip, sevenZip = "7z"
    }

    public struct Package: Equatable, Sendable {
        public var url: URL
        public var release: XBLARelease
        public var kind: Kind
        public var member: String
        public var xexSHA256: String

        public init(url: URL, release: XBLARelease, kind: Kind, member: String, xexSHA256: String) {
            self.url = url
            self.release = release
            self.kind = kind
            self.member = member
            self.xexSHA256 = xexSHA256
        }
    }

    public enum Problem: Error, Equatable, Sendable {
        case unreadable
        case notXBLAPackage
        case archiveWithoutPackage
        case unsupportedRelease
    }

    /// 256 MiB cap for reading an XBLA package out of an archive (SOTN XBLA is ~100–130 MiB).
    static let maxBytes = 256 * 1024 * 1024

    public static func check(_ url: URL) async throws(Problem) -> Package {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "zip":
            let (member, data) = try await readArchive(url, kind: .zip)
            let (release, sha) = try verify(data: data)
            return Package(url: url, release: release, kind: .zip, member: member, xexSHA256: sha)
        case "7z":
            let (member, data) = try await readArchive(url, kind: .sevenZip)
            let (release, sha) = try verify(data: data)
            return Package(url: url, release: release, kind: .sevenZip, member: member, xexSHA256: sha)
        default:
            guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { throw .unreadable }
            let (release, sha) = try verify(data: data)
            return Package(url: url, release: release, kind: .file, member: "", xexSHA256: sha)
        }
    }

    public static func verify(data: Data) throws(Problem) -> (XBLARelease, String) {
        let sha: String
        do {
            sha = try STFSExtractor.defaultXexSHA256(from: data)
        } catch {
            throw .notXBLAPackage
        }
        guard let release = XBLARelease.matching(xexSHA256: sha) else {
            throw .unsupportedRelease
        }
        return (release, sha)
    }

    public static func readData(for package: Package) async throws -> Data {
        switch package.kind {
        case .file: try Data(contentsOf: package.url, options: .mappedIfSafe)
        case .zip: try await Zip.read(package.member, from: package.url, limit: maxBytes)
        case .sevenZip: try await AnyArchive.read(package.member, from: package.url, limit: maxBytes)
        }
    }

    private static func readArchive(_ url: URL, kind: Kind) async throws(Problem) -> (String, Data) {
        let entries: [String]
        do {
            entries = kind == .zip ? try Zip.names(url) : try await AnyArchive.names(url)
        } catch {
            throw .unreadable
        }
        let candidates = entries.filter { !$0.hasSuffix("/") && !$0.hasPrefix("__MACOSX/") }
        for entry in candidates {
            let data: Data
            do {
                data = kind == .zip
                    ? try await Zip.read(entry, from: url, limit: maxBytes)
                    : try await AnyArchive.read(entry, from: url, limit: maxBytes)
            } catch {
                continue
            }
            if STFSExtractor.isSTFS(data) {
                return (entry, data)
            }
        }
        throw .archiveWithoutPackage
    }
}
