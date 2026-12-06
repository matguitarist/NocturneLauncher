import Foundation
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
}
