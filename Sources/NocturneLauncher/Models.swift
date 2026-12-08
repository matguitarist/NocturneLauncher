import AppShellUpdates
import FileKit
import Foundation
import NocturneLauncherKit
import SwiftData

@Model
final class Profile {
    var name: String
    var gameVersion: String
    var installedAt: Date = Date.now
    var lastPlayedAt: Date?
    var playTime: Double = 0
    var uuid: UUID = UUID()

    init(name: String, gameVersion: String) {
        self.name = name
        self.gameVersion = gameVersion
    }

    var folder: URL { DataFolder.profiles.appending(path: uuid.uuidString, directoryHint: .isDirectory) }
    var savesFolder: URL { folder.appending(path: "user", directoryHint: .isDirectory) }
    var appBundle: URL { DataFolder.appBundle(version: gameVersion) }
}

@Model
final class PackageSource {
    var path: String
    var bookmark: Data?
    var kindRaw: String
    var member: String
    var xexSHA256: String
    var releaseRaw: String = XBLARelease.world.rawValue
    var checkedAt: Date = Date.now

    init(package: PackageCheck.Package) {
        path = package.url.path
        bookmark = try? package.url.bookmarkData(options: .minimalBookmark)
        kindRaw = package.kind.rawValue
        member = package.member
        xexSHA256 = package.xexSHA256
        releaseRaw = package.release.rawValue
    }

    var url: URL {
        if let bookmark {
            var stale = false
            if let resolved = try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale) { return resolved }
        }
        return URL(fileURLWithPath: path)
    }

    var name: String { url.lastPathComponent }
    var release: XBLARelease { XBLARelease(rawValue: releaseRaw) ?? .world }
    var package: PackageCheck.Package {
        PackageCheck.Package(url: url, release: release, kind: PackageCheck.Kind(rawValue: kindRaw) ?? .file, member: member, xexSHA256: xexSHA256)
    }
}

extension FolderMove.Failure {
    @MainActor var message: String {
        switch self {
        case .destinationExists(let name):
            String(localized: "That folder already has an item named “\(name)”. Choose another folder.")
        case .insideItself:
            String(localized: "Choose a folder outside the current data folder.")
        case .notEnoughSpace(let needed, let available):
            String(localized: "Not enough space: the data needs \(needed.formatted(.byteCount(style: .file).locale(.app))), the disk has \(available.formatted(.byteCount(style: .file).locale(.app))) free.")
        case .copyFailed:
            String(localized: "Unable to move the data. The old folder is unchanged.")
        case .verifyFailed(let path):
            String(localized: "The copy doesn't match the original (\(path)). The old folder is unchanged.")
        }
    }
}

enum WelcomeState: Equatable {
    case empty
    case checking(String)
    case failed(PackageCheck.Problem, String)
    case ready
}

extension PackageCheck.Problem {
    var message: String {
        switch self {
        case .unreadable: String(localized: "Unable to read this file. It may be damaged.")
        case .notXBLAPackage: String(localized: "This isn't an Xbox 360 LIVE/STFS or .zar package. Choose your dumped XBLA file, .zar, .zip, or .7z.")
        case .archiveWithoutPackage: String(localized: "This archive doesn't contain a valid Symphony of the Night XBLA package.")
        case .unsupportedRelease: String(localized: "This package isn't a supported Symphony of the Night XBLA release (World or Japan).")
        case .missingZstd: String(localized: "Reading compressed .zar archives requires libzstd (install via Homebrew: brew install zstd).")
        }
    }
}
