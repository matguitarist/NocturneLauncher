import Foundation
import ProcessKit

/// Mounts NocturneRecomp's macOS `.dmg`, stages `NocturneRecomp.app` cleanly (preserving MoltenVK),
/// and initializes isolated per-profile data directories.
public enum ProfileBuilder {
    public enum Failure: Error, Equatable, Sendable {
        case mountFailed(String)
        case missingApp
        case installFailed(String)
    }

    public static let subdirs = ["assets", "user", "cache", "mods", "dumps", "update"]

    /// Stages `NocturneRecomp.app` from `dmg` into `<releasesRoot>/<version>/NocturneRecomp.app`.
    public static func unpackRelease(dmg: URL, version: String, into releasesRoot: URL) async throws(Failure) -> URL {
        let fm = FileManager.default
        let targetDir = releasesRoot.appending(path: version, directoryHint: .isDirectory)
        let targetApp = targetDir.appending(path: Game.appBundleName, directoryHint: .isDirectory)
        let exec = targetApp.appending(path: "Contents/MacOS/\(Game.executableName)")
        if fm.isExecutableFile(atPath: exec.path) {
            return targetApp
        }

        let mountPoint = fm.temporaryDirectory.appending(path: "NocturneMount-\(UUID().uuidString)", directoryHint: .isDirectory)
        try? fm.createDirectory(at: mountPoint, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: mountPoint) }

        do {
            let attach = try await Shell.run(
                "/usr/bin/hdiutil",
                ["attach", "-nobrowse", "-readonly", "-noverify", "-mountpoint", mountPoint.path, dmg.path],
                options: Shell.Options(stdout: .discard, stderr: .capture)
            )
            guard attach.succeeded else {
                let err = String(decoding: attach.stderr, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                throw Failure.mountFailed(err)
            }
        } catch let failure as Failure {
            throw failure
        } catch {
            throw .mountFailed("\(error)")
        }

        defer {
            _ = try? Shell.runSync("/usr/bin/hdiutil", ["detach", "-force", mountPoint.path],
                                   options: Shell.Options(stdout: .discard, stderr: .discard))
        }

        let srcApp = mountPoint.appending(path: Game.appBundleName, directoryHint: .isDirectory)
        guard fm.fileExists(atPath: srcApp.path) else { throw .missingApp }

        let staging = releasesRoot.appending(path: ".stage-\(version)-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? fm.removeItem(at: staging) }
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            let stagedApp = staging.appending(path: Game.appBundleName, directoryHint: .isDirectory)
            let copy = try await Shell.run(
                "/usr/bin/ditto",
                [srcApp.path, stagedApp.path],
                options: Shell.Options(stdout: .discard, stderr: .capture)
            )
            guard copy.succeeded else {
                let err = String(decoding: copy.stderr, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                throw Failure.installFailed(err)
            }
            _ = try? await Shell.run("/usr/bin/xattr", ["-cr", stagedApp.path], options: Shell.Options(stdout: .discard, stderr: .discard))
            if fm.fileExists(atPath: targetDir.path) { try fm.removeItem(at: targetDir) }
            try fm.createDirectory(at: targetDir.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.moveItem(at: staging, to: targetDir)
        } catch let failure as Failure {
            throw failure
        } catch {
            throw .installFailed("\(error)")
        }
        return targetApp
    }

    /// Creates a profile's isolated folder structure (`assets`, `user`, `cache`, `mods`, `dumps`, `update`).
    public static func ensureProfileDirectories(at profileDir: URL) throws(Failure) {
        let fm = FileManager.default
        do {
            for sub in subdirs {
                try fm.createDirectory(at: profileDir.appending(path: sub, directoryHint: .isDirectory), withIntermediateDirectories: true)
            }
        } catch {
            throw .installFailed("\(error)")
        }
    }

    /// Extracts a verified XBLA package (STFS or `.zar`) into `<profile>/assets/<release.folderName>/`.
    public static func installPackage(_ package: PackageCheck.Package, into profileDir: URL) async throws(Failure) {
        try ensureProfileDirectories(at: profileDir)
        let target = profileDir.appending(path: "assets/\(package.release.folderName)", directoryHint: .isDirectory)
        let fm = FileManager.default
        // Extracted beside the installed game and swapped in one step, so a failure keeps the installed game whole;
        // never remove it first (removeItem stops halfway at a file it can't delete, and a failed extraction left nothing).
        let staging = target.deletingLastPathComponent().appending(path: ".\(package.release.folderName).partial", directoryHint: .isDirectory)
        try? fm.removeItem(at: staging)
        do {
            if package.kind == .zarTree {
                let reader = try ZArchiveReader(url: package.url)
                try reader.extract(into: staging, stripPrefix: package.member)
            } else {
                let data = try await PackageCheck.readData(for: package)
                try STFSExtractor.extract(data: data, into: staging)
            }
            if fm.fileExists(atPath: target.path) {
                // The old copy is kept aside until the swap is done, then deleted as far as it can be.
                let old = target.deletingLastPathComponent().appending(path: ".\(package.release.folderName).old", directoryHint: .isDirectory)
                try? fm.removeItem(at: old)
                _ = try fm.replaceItemAt(target, withItemAt: staging, backupItemName: old.lastPathComponent, options: .withoutDeletingBackupItem)
                try? fm.removeItem(at: old)
            } else {
                try fm.moveItem(at: staging, to: target)
            }
        } catch {
            try? fm.removeItem(at: staging)
            throw .installFailed("\(error)")
        }
    }

    /// Returns which XBLA releases (`xbla-world`, `xbla-jp`) are extracted inside `<profile>/assets/`.
    public static func installedReleases(in profileDir: URL) -> [XBLARelease] {
        let fm = FileManager.default
        return XBLARelease.allCases.filter { release in
            let xex = profileDir.appending(path: "assets/\(release.folderName)/default.xex")
            return fm.fileExists(atPath: xex.path)
        }
    }
}
