import DownloadKit
import Foundation
import NocturneLauncherKit
import SwiftData

enum InstallState: Equatable {
    case checking
    case downloading(version: String, done: Int, total: Int)
    case verifying(version: String)
    case unpacking(version: String)
    case extractingAssets
    case failed(String)
}

extension AppModel {
    func startInstall(updating target: Profile? = nil) {
        guard install == nil, !isPlaying else { return }
        forceWelcome = false
        install = .checking
        let targetID = target?.uuid
        installTask = Task {
            await performInstall(updating: targetID)
        }
    }

    func cancelInstall() {
        installTask?.cancel()
        installTask = nil
        install = nil
        log.post(.info, "Cancelled NocturneRecomp install", source: "Install")
    }

    private func performInstall(updating targetID: UUID?) async {
        defer { installTask = nil }
        do {
            log.post(.info, "Looking up latest NocturneRecomp release on GitHub", source: "Install")
            let release: GameRelease
            if let cached = latestRelease?.release {
                release = cached
            } else {
                let latest = try await UpdateCheck.fetch()
                latestRelease = latest
                try? UpdateCheck.write(latest, to: DataFolder.updateCache)
                release = latest.release
            }
            try Task.checkCancellation()

            let dmg: URL
            if release.isDownloaded(in: DataFolder.downloads) {
                log.post(.info, "Using cached NocturneRecomp \(release.version)", source: "Install")
                dmg = release.dmgFile(in: DataFolder.downloads)
            } else {
                install = .downloading(version: release.version, done: 0, total: release.size)
                log.post(.info, "Downloading \(release.dmgName)", source: "Install")
                dmg = try await release.download(into: DataFolder.downloads, progress: { done, total in
                    Task { @MainActor in self.install = .downloading(version: release.version, done: done, total: total) }
                }, checking: {
                    Task { @MainActor in self.install = .verifying(version: release.version) }
                })
            }
            try Task.checkCancellation()

            install = .unpacking(version: release.version)
            log.post(.info, "Mounting and installing NocturneRecomp \(release.version)", source: "Install")
            let releasesRoot = DataFolder.releases
            _ = try await Task.detached(priority: .userInitiated) {
                try await ProfileBuilder.unpackRelease(dmg: dmg, version: release.version, into: releasesRoot)
            }.value
            try Task.checkCancellation()

            if let targetID, let existing = profiles.first(where: { $0.uuid == targetID }) {
                if ProfileFiles(.nocturne).hasSaves(game: existing.folder) {
                    if let zip = try? await SaveBackup(.nocturne).backup(saves: existing.savesFolder, into: DataFolder.backups(for: existing.uuid), profileName: existing.name, label: "before update") {
                        log.post(.info, "Backed up saves before update: \(zip.lastPathComponent)", source: "Saves")
                    }
                }
                existing.gameVersion = release.version
                try? context.save()
                selection = existing.uuid
                log.post(.info, "Updated \(existing.name) to NocturneRecomp \(release.version)", source: "Install")
            } else {
                let name = ProfileName.clean(profiles.isEmpty ? Game.name : ProfileName.copy(of: Game.name, existing: profiles.map(\.name), suffix: String(localized: "Copy")), fallback: Game.name)
                let profile = Profile(name: name, gameVersion: release.version)
                let folder = profile.folder
                try ProfileBuilder.ensureProfileDirectories(at: folder)

                let pkgs = packages.map(\.package)
                if !pkgs.isEmpty {
                    install = .extractingAssets
                    for pkg in pkgs {
                        try await Task.detached(priority: .userInitiated) {
                            try await ProfileBuilder.installPackage(pkg, into: folder)
                        }.value
                        log.post(.info, "Extracted \(pkg.release.folderName) into \(name)", source: "Install")
                    }
                }
                context.insert(profile)
                try? context.save()
                selection = profile.uuid
                log.post(.info, "Installed NocturneRecomp \(release.version) as \(profile.name)", source: "Install")
            }
            install = nil
        } catch is CancellationError {
            install = nil
        } catch let failure as GameRelease.Failure {
            log.post(.error, "NocturneRecomp download failed: \(failure)", source: "Install")
            install = .failed(failure.message)
        } catch let failure as ProfileBuilder.Failure {
            log.post(.error, "NocturneRecomp install failed: \(failure)", source: "Install")
            install = .failed(failure.message)
        } catch {
            log.post(.error, "NocturneRecomp install failed: \(error)", source: "Install")
            install = .failed(error.localizedDescription)
        }
    }

    func checkForGameUpdates(force: Bool) async {
        guard !checkingGameUpdates else { return }
        if !force, !UpdateCheck.isDue(lastCheck: latestRelease?.checkedAt) { return }
        checkingGameUpdates = true
        defer { checkingGameUpdates = false }
        do {
            let latest = try await UpdateCheck.fetch()
            latestRelease = latest
            try? UpdateCheck.write(latest, to: DataFolder.updateCache)
            log.post(.info, "Latest NocturneRecomp release on GitHub: \(latest.version)", source: "Updates")
        } catch {
            if force {
                log.post(.warning, "Could not check for NocturneRecomp updates: \(error)", source: "Updates")
            }
        }
    }

    func hasUpdate(for profile: Profile) -> Bool {
        guard let latest = latestRelease else { return false }
        return ReleaseVersion.isNewer(latest.version, than: profile.gameVersion)
    }
}

extension GameRelease.Failure {
    @MainActor var message: String {
        switch self {
        case .offline: String(localized: "Unable to reach GitHub. Check your internet connection and try again.")
        case .github(let status): String(localized: "GitHub returned HTTP \(status). Try again in a few minutes.")
        case .badResponse: String(localized: "GitHub returned an unexpected response.")
        case .noMacBuild: String(localized: "The latest NocturneRecomp release doesn't include a macOS build for this Mac.")
        case .noChecksum: String(localized: "The release is missing a SHA-256 checksum, so it can't be verified.")
        case .damaged: String(localized: "The downloaded image didn't match its checksum and was removed. Try again.")
        }
    }
}

extension ProfileBuilder.Failure {
    @MainActor var message: String {
        switch self {
        case .mountFailed(let detail): String(localized: "Unable to mount NocturneRecomp DMG: \(detail)")
        case .missingApp: String(localized: "The downloaded image doesn't contain NocturneRecomp.app.")
        case .installFailed(let detail): String(localized: "Unable to set up the profile: \(detail)")
        }
    }
}
