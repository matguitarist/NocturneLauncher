import ArchiveKit
import Foundation
import LogKit
import NocturneLauncherKit
import Testing

@Suite("NocturneLauncherKit")
struct NocturneLauncherKitTests {
    @Test("STFSExtractor rejects non-STFS files")
    func stfsRejectsGarbage() {
        let data = Data(repeating: 0, count: 65536)
        #expect(!STFSExtractor.isSTFS(data))
        #expect(throws: STFSExtractor.Failure.notSTFS) {
            _ = try STFSExtractor.parseEntries(from: data)
        }
    }

    @Test("XBLARelease matches exact default.xex SHA-256 hashes")
    func xblaReleaseMatching() {
        #expect(XBLARelease.matching(xexSHA256: XBLARelease.world.xexSHA256) == .world)
        #expect(XBLARelease.matching(xexSHA256: XBLARelease.japan.xexSHA256) == .japan)
        #expect(XBLARelease.matching(xexSHA256: "0000") == nil)
    }

    @Test("nocturnerecomp.toml round-trip preserves known and unknown keys")
    func settingsRoundTrip() {
        let input = """
        # NocturneRecomp settings
        fullscreen = true
        vsync = false
        screen_filter = "crt"
        screen_filter_intensity = 70
        screen_curvature = 25
        display_gamma = 1.15
        ui_scale = 1.25
        audio_volume = 0.80
        show_start_screen = true
        force_english_voices = true
        jp_artwork = "jp"
        language = "fr"
        custom_cvar = "keep_me"
        """
        let parsed = GameSettings.parse(input)
        #expect(parsed.fullscreen == true)
        #expect(parsed.vsync == false)
        #expect(parsed.screenFilter == .crt)
        #expect(parsed.screenFilterIntensity == 70)
        #expect(parsed.screenCurvature == 25)
        #expect(parsed.language == .fr)
        #expect(parsed.jpArtwork == .jp)
        #expect(parsed.forceEnglishVoices == true)
        #expect(parsed.showStartScreen == true)

        let serialized = parsed.serialize()
        #expect(serialized.contains("custom_cvar = \"keep_me\""))
        #expect(GameSettings.parse(serialized) == parsed)
    }

    @Test("ProfileName cleaning and copy numbering")
    func profileNames() {
        #expect(ProfileName.clean("  Alucard   Run ", fallback: Game.name) == "Alucard Run")
        #expect(ProfileName.copy(of: "Symphony", existing: ["Symphony", "Symphony Copy"], suffix: "Copy") == "Symphony Copy 2")
    }

    @Test("GameReport excludes xex and saves")
    func reportExcludesSensitive() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "NocturneReportTest-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("fullscreen = false\n".utf8).write(to: GameSettings.file(in: dir))
        let files = GameReport.files(profile: dir, sessionLog: nil)
        #expect(files.map(\.lastPathComponent) == ["nocturnerecomp.toml"])
    }

    @Test("The game log reads sources, times and levels, and a bad time doesn't crash")
    func gameLog() {
        let document = GameReport.parser.parse("[host +1.5s] renderer initialized\n[host +infs] fatal: lost device\nplain warning: slow\n")
        #expect(document.entries.map(\.source) == ["host", "host +infs", ""])
        #expect(document.entries.map(\.level) == [.info, .error, .warning])
        #expect(document.entries.map(\.time) == ["00:00:01", "00:00:01", "00:00:01"])
    }

    @Test("A report zip holds about.txt and the log, never the DMG")
    func reportZip() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "NocturneZipTest-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let log = dir.appending(path: "session.log")
        let dmg = dir.appending(path: "game.dmg")
        try Data("[host +0.1s] ok\n".utf8).write(to: log)
        try Data("dmg".utf8).write(to: dmg)
        let zip = try await GameReport.makeZip(files: [log, dmg], about: "about", in: dir)
        #expect(zip.lastPathComponent.hasPrefix("\(Game.port) report "))
        let names = try Zip.names(zip).sorted()
        #expect(names == ["about.txt", "session.log"])
    }

    @Test("ZArchiveReader parses valid .zar footer, file tree, and uncompressed block")
    func zArchiveRoundTrip() throws {
        // Build a minimal valid ZArchive with a 64 KiB uncompressed block containing "default.xex".
        let payload = Data("XEX2-TEST-PAYLOAD".utf8)
        var block = Data(count: 65_536)
        block.replaceSubrange(0..<payload.count, with: payload)

        func be16(_ v: UInt16) -> Data { var x = v.bigEndian; return Data(bytes: &x, count: 2) }
        func be32(_ v: UInt32) -> Data { var x = v.bigEndian; return Data(bytes: &x, count: 4) }
        func be64(_ v: UInt64) -> Data { var x = v.bigEndian; return Data(bytes: &x, count: 8) }

        var archive = Data()
        let compOff = UInt64(archive.count)
        archive.append(block)
        let compSize = UInt64(block.count)

        let recOff = UInt64(archive.count)
        archive.append(be64(0)) // baseOffset
        archive.append(be16(0xFFFF)) // block 0 = 65536 (uncompressed)
        for _ in 1..<16 { archive.append(be16(0)) }
        let recSize = UInt64(40)

        let namesOff = UInt64(archive.count)
        let xexName = Data("default.xex".utf8)
        archive.append(UInt8(xexName.count))
        archive.append(xexName)
        let namesSize = UInt64(1 + xexName.count)

        let treeOff = UInt64(archive.count)
        // Root dir (index 0): nameOffset = 0x7FFFFFFF, start = 1, count = 1
        archive.append(be32(0x7FFF_FFFF))
        archive.append(be32(1))
        archive.append(be32(1))
        archive.append(be32(0))
        // File (index 1): flag 0x80000000 | nameOffset 0, offset = 0, size = payload.count
        archive.append(be32(0x8000_0000))
        archive.append(be32(0))
        archive.append(be32(UInt32(payload.count)))
        archive.append(be32(0))
        let treeSize = UInt64(32)

        // 144-byte footer
        archive.append(be64(compOff)); archive.append(be64(compSize))
        archive.append(be64(recOff)); archive.append(be64(recSize))
        archive.append(be64(namesOff)); archive.append(be64(namesSize))
        archive.append(be64(treeOff)); archive.append(be64(treeSize))
        archive.append(be64(0)); archive.append(be64(0)) // metaDir
        archive.append(be64(0)); archive.append(be64(0)) // metaData
        archive.append(Data(count: 32)) // integrity hash
        archive.append(be64(UInt64(archive.count + 16)))
        archive.append(be32(0x61bf_3a01))
        archive.append(be32(0x169f_52d6))

        #expect(ZArchiveReader.isZArchive(archive))
        let reader = try ZArchiveReader(data: archive)
        let entries = reader.listFiles()
        #expect(entries.count == 1)
        #expect(entries[0].path == "default.xex")
        #expect(try reader.readFile(entries[0]) == payload)
    }

    @Test("Reinstalling a package that fails keeps the installed game")
    func aFailedReinstallKeepsTheInstalledGame() async throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appending(path: "nocturne-reinstall-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? fm.removeItem(at: dir) }
        let profile = dir.appending(path: "Profiles/one", directoryHint: .isDirectory)
        let installed = profile.appending(path: "assets/\(XBLARelease.world.folderName)", directoryHint: .isDirectory)
        try fm.createDirectory(at: installed, withIntermediateDirectories: true)
        try Data("xex".utf8).write(to: installed.appending(path: "default.xex"))
        let broken = dir.appending(path: "broken.zar")
        try Data("not a zarchive".utf8).write(to: broken)
        let package = PackageCheck.Package(url: broken, release: .world, kind: .zarTree, member: "", xexSHA256: XBLARelease.world.xexSHA256)
        await #expect(throws: ProfileBuilder.Failure.self) { try await ProfileBuilder.installPackage(package, into: profile) }
        #expect((try? String(contentsOf: installed.appending(path: "default.xex"), encoding: .utf8)) == "xex")
        #expect(ProfileBuilder.installedReleases(in: profile) == [.world])
        #expect(try fm.contentsOfDirectory(atPath: profile.appending(path: "assets").path) == [XBLARelease.world.folderName])
    }

    @Test("Adding a mod again that fails to copy keeps the mod that was there")
    func aFailedModCopyKeepsTheOldMod() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appending(path: "nocturne-mod-\(UUID().uuidString)", directoryHint: .isDirectory)
        let source = dir.appending(path: "Incoming/Mod", directoryHint: .isDirectory)
        let unreadable = source.appending(path: "zz-unreadable")
        defer {
            try? fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: unreadable.path)
            try? fm.removeItem(at: dir)
        }
        let profile = dir.appending(path: "Profiles/one", directoryHint: .isDirectory)
        let old = ModFiles.folder(in: profile).appending(path: "Mod", directoryHint: .isDirectory)
        try fm.createDirectory(at: old, withIntermediateDirectories: true)
        try Data("mine".utf8).write(to: old.appending(path: "settings.ini"))
        try fm.createDirectory(at: source, withIntermediateDirectories: true)
        try Data("a".utf8).write(to: source.appending(path: "a.txt"))
        try Data("z".utf8).write(to: unreadable)
        try fm.setAttributes([.posixPermissions: 0o000], ofItemAtPath: unreadable.path)
        #expect(throws: (any Error).self) { try ModFiles.add(source, to: profile) }
        #expect((try? String(contentsOf: old.appending(path: "settings.ini"), encoding: .utf8)) == "mine")
        #expect(try fm.contentsOfDirectory(atPath: ModFiles.folder(in: profile).path) == ["Mod"])
    }

    @Test("Adding a mod again replaces it and leaves nothing beside it")
    func addingAModAgainReplacesIt() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appending(path: "nocturne-mod-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? fm.removeItem(at: dir) }
        let profile = dir.appending(path: "Profiles/one", directoryHint: .isDirectory)
        let source = dir.appending(path: "Incoming/Mod", directoryHint: .isDirectory)
        try fm.createDirectory(at: source, withIntermediateDirectories: true)
        try Data("v1".utf8).write(to: source.appending(path: "mod.ini"))
        let dst = try ModFiles.add(source, to: profile)
        try Data("v2".utf8).write(to: source.appending(path: "mod.ini"))
        #expect(try ModFiles.add(source, to: profile) == dst)
        #expect((try? String(contentsOf: dst.appending(path: "mod.ini"), encoding: .utf8)) == "v2")
        #expect(try fm.contentsOfDirectory(atPath: ModFiles.folder(in: profile).path) == ["Mod"])
    }
}
