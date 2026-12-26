import AppKit
import AppTestKit
import NocturneLauncherKit
import SwiftData

extension SelfTest {
    static func runIfRequested(model: AppModel) {
        run {
            let before = (try? model.context.fetchCount(FetchDescriptor<Profile>())) ?? -1
            check("the database opens empty", before == 0, "\(before) profiles")
            check("the database file is in /tmp", Store.isOverridden && Store.url.path.hasPrefix("/tmp/"))

            model.log.post(.info, "selftest marker", source: "SelfTest")
            check("log file created", FileManager.default.fileExists(atPath: Store.logURL.path))

            let tmpProfile = DataFolder.url.appending(path: "SelfTestProfile", directoryHint: .isDirectory)
            var settings = GameSettings()
            settings.fullscreen = true
            settings.screenFilter = .crt
            settings.screenFilterIntensity = 75
            settings.screenCurvature = 20
            settings.language = .fr
            try? settings.save(to: GameSettings.file(in: tmpProfile))
            let reloaded = GameSettings.load(from: GameSettings.file(in: tmpProfile))
            check("nocturnerecomp.toml round-trip", reloaded == settings)

            let userDir = SaveLayout.nocturne.saves(game: tmpProfile)
            try? FileManager.default.createDirectory(at: userDir, withIntermediateDirectories: true)
            let sampleSave = Data("sotn-save".utf8)
            try? sampleSave.write(to: userDir.appending(path: "save0.bin"))
            let backupDir = DataFolder.url.appending(path: "SelfTestBackups", directoryHint: .isDirectory)
            if let zip = try? await SaveBackup(.nocturne).backup(saves: userDir, into: backupDir, profileName: "SelfTest") {
                check("save backup created", FileManager.default.fileExists(atPath: zip.path))
                try? FileManager.default.removeItem(at: userDir.appending(path: "save0.bin"))
                try? await SaveBackup(.nocturne).restore(zip, into: userDir)
                let restored = try? Data(contentsOf: userDir.appending(path: "save0.bin"))
                check("save backup restored", restored == sampleSave)
            } else {
                check("save backup created", false)
            }

            await checkSidebar(model: model)
        }
    }
}
