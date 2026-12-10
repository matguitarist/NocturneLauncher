import ArchiveKit
import CryptoKit
import Foundation

/// Checks an XBLA `LIVE`/STFS package or Xbox 360 `.zar` (ZArchive) — plain file, `.zar`, `.zip`, or `.7z` —
/// against NocturneRecomp's supported World (`xbla-world`) and Japan (`xbla-jp`) releases.
public enum PackageCheck {
    public enum Kind: String, Codable, Equatable, Sendable {
        /// Plain XBLA LIVE/STFS package file.
        case file
        /// `.zip` holding an XBLA LIVE/STFS package.
        case zip
        /// `.7z` holding an XBLA LIVE/STFS package.
        case sevenZip = "7z"
        /// `.zar` (ZArchive) holding an extracted Xbox 360 game tree (`default.xex` + assets).
        case zarTree
        /// `.zar` (ZArchive) holding an XBLA LIVE/STFS package file.
        case zarSTFS
    }

    public struct Package: Equatable, Sendable {
        public var url: URL
        public var release: XBLARelease
        public var kind: Kind
        /// Archive member path (for `.zip`/`.7z`/`.zarSTFS`) or folder prefix to strip (for `.zarTree`).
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
        case missingZstd
    }

    /// 256 MiB cap for reading an XBLA package out of an archive.
    static let maxBytes = 256 * 1024 * 1024

    public static func check(_ url: URL) async throws(Problem) -> Package {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "zar":
            return try checkZAR(url)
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
            if ZArchiveReader.isZArchive(data) {
                return try checkZAR(url)
            }
            let (release, sha) = try verify(data: data)
            return Package(url: url, release: release, kind: .file, member: "", xexSHA256: sha)
        }
    }

    private static func checkZAR(_ url: URL) throws(Problem) -> Package {
        let reader: ZArchiveReader
        do {
            reader = try ZArchiveReader(url: url)
        } catch {
            throw .notXBLAPackage
        }
        let files = reader.listFiles()

        // 1. Direct extracted Xbox 360 tree (`default.xex` at root or inside a subfolder).
        if let xex = files.first(where: { $0.path.lowercased() == "default.xex" || $0.path.lowercased().hasSuffix("/default.xex") }) {
            let xexData: Data
            do {
                xexData = try reader.readFile(xex)
            } catch .missingZstd {
                throw .missingZstd
            } catch {
                throw .unreadable
            }
            let sha = SHA256.hash(data: xexData).map { String(format: "%02x", $0) }.joined()
            guard let release = XBLARelease.matching(xexSHA256: sha) else { throw .unsupportedRelease }
            let prefix = xex.path.contains("/") ? String(xex.path.dropLast("default.xex".count)) : ""
            return Package(url: url, release: release, kind: .zarTree, member: prefix, xexSHA256: sha)
        }

        // 2. Raw STFS/LIVE package stored inside the `.zar`.
        for entry in files where entry.size > UInt64(STFSExtractor.fileTableOffset) && entry.size <= UInt64(maxBytes) {
            let fileData: Data
            do {
                fileData = try reader.readFile(entry)
            } catch .missingZstd {
                throw .missingZstd
            } catch {
                continue
            }
            if STFSExtractor.isSTFS(fileData) {
                let (release, sha) = try verify(data: fileData)
                return Package(url: url, release: release, kind: .zarSTFS, member: entry.path, xexSHA256: sha)
            }
        }
        throw .archiveWithoutPackage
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
        case .file: return try Data(contentsOf: package.url, options: .mappedIfSafe)
        case .zip: return try await Zip.read(package.member, from: package.url, limit: maxBytes)
        case .sevenZip: return try await AnyArchive.read(package.member, from: package.url, limit: maxBytes)
        case .zarSTFS:
            let reader = try ZArchiveReader(url: package.url)
            guard let entry = reader.listFiles().first(where: { $0.path == package.member }) else { throw Problem.unreadable }
            return try reader.readFile(entry)
        case .zarTree:
            throw Problem.unreadable
        }
    }

    private static func readArchive(_ url: URL, kind: Kind) async throws(Problem) -> (String, Data) {
        if kind == .zip { return try await readZip(url) }
        let entries: [String]
        do {
            entries = try await AnyArchive.names(url)
        } catch {
            throw .unreadable
        }
        for entry in entries where isCandidate(entry) {
            guard let data = try? await AnyArchive.read(entry, from: url, limit: maxBytes) else { continue }
            if STFSExtractor.isSTFS(data) {
                return (entry, data)
            }
        }
        throw .archiveWithoutPackage
    }

    /// A zip's directory is read once (`Zip.open`), then each candidate entry by `Entry`.
    private static func readZip(_ url: URL) async throws(Problem) -> (String, Data) {
        let zip: Zip.Opened
        do {
            zip = try Zip.open(url)
        } catch {
            throw .unreadable
        }
        for entry in zip.entries where !entry.isDirectory && isCandidate(entry.name) {
            guard let data = try? await zip.read(entry, limit: maxBytes) else { continue }
            if STFSExtractor.isSTFS(data) {
                return (entry.name, data)
            }
        }
        throw .archiveWithoutPackage
    }

    private static func isCandidate(_ name: String) -> Bool {
        !name.hasSuffix("/") && !name.hasPrefix("__MACOSX/")
    }
}
