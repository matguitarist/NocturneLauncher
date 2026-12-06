import Foundation

/// Reads and writes NocturneRecomp's `nocturnerecomp.toml` cvars, preserving unknown keys.
public struct GameSettings: Equatable, Sendable {
    public enum ScreenFilter: String, CaseIterable, Identifiable, Sendable {
        case none, scanlines, lcdGrid = "lcd_grid", crt, enhanced
        public var id: String { rawValue }
    }

    public enum ArtworkStyle: String, CaseIterable, Identifiable, Sendable {
        case auto, world, jp
        public var id: String { rawValue }
    }

    public enum GameLanguage: String, CaseIterable, Identifiable, Sendable {
        case en, fr, ja, es, de, it
        public var id: String { rawValue }
    }

    // Display
    public var fullscreen: Bool = false
    public var vsync: Bool = true
    public var screenFilter: ScreenFilter = .none
    public var screenFilterIntensity: Int = 50
    public var screenCurvature: Int = 0
    public var displayGamma: Double = 1.0
    public var uiScale: Double = 1.0

    // Audio & Gameplay
    public var audioVolume: Double = 1.0
    public var showStartScreen: Bool = false
    public var forceEnglishVoices: Bool = false
    public var jpArtwork: ArtworkStyle = .auto
    public var language: GameLanguage = .en

    var extraLines: [String] = []

    public init() {}

    public static func file(in profileFolder: URL) -> URL {
        profileFolder.appending(path: "nocturnerecomp.toml")
    }

    public static func load(from url: URL) -> GameSettings {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return GameSettings() }
        return parse(text)
    }

    public static func parse(_ text: String) -> GameSettings {
        var s = GameSettings()
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: true) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let eq = line.firstIndex(of: "=") else {
                s.extraLines.append(line)
                continue
            }
            let key = line[..<eq].trimmingCharacters(in: .whitespaces).lowercased()
            let val = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            switch key {
            case "fullscreen": s.fullscreen = val == "true"
            case "vsync": s.vsync = val == "true"
            case "screen_filter": if let v = ScreenFilter(rawValue: val) { s.screenFilter = v }
            case "screen_filter_intensity": if let v = Int(val) { s.screenFilterIntensity = min(100, max(0, v)) }
            case "screen_curvature": if let v = Int(val) { s.screenCurvature = min(100, max(0, v)) }
            case "display_gamma": if let v = Double(val) { s.displayGamma = min(2.0, max(0.5, v)) }
            case "ui_scale": if let v = Double(val) { s.uiScale = min(2.0, max(0.5, v)) }
            case "audio_volume": if let v = Double(val) { s.audioVolume = min(1.0, max(0.0, v)) }
            case "show_start_screen": s.showStartScreen = val == "true"
            case "force_english_voices": s.forceEnglishVoices = val == "true"
            case "jp_artwork": if let v = ArtworkStyle(rawValue: val) { s.jpArtwork = v }
            case "language": if let v = GameLanguage(rawValue: val) { s.language = v }
            default: s.extraLines.append(line)
            }
        }
        return s
    }

    public func serialize() -> String {
        var lines: [String] = [
            "# NocturneRecomp settings",
            "fullscreen = \(fullscreen ? "true" : "false")",
            "vsync = \(vsync ? "true" : "false")",
            "screen_filter = \"\(screenFilter.rawValue)\"",
            "screen_filter_intensity = \(screenFilterIntensity)",
            "screen_curvature = \(screenCurvature)",
            String(format: "display_gamma = %.2f", displayGamma),
            String(format: "ui_scale = %.2f", uiScale),
            String(format: "audio_volume = %.2f", audioVolume),
            "show_start_screen = \(showStartScreen ? "true" : "false")",
            "force_english_voices = \(forceEnglishVoices ? "true" : "false")",
            "jp_artwork = \"\(jpArtwork.rawValue)\"",
            "language = \"\(language.rawValue)\"",
        ]
        lines += extraLines
        return lines.joined(separator: "\n") + "\n"
    }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(serialize().utf8).write(to: url, options: .atomic)
    }

    public static func == (lhs: GameSettings, rhs: GameSettings) -> Bool {
        lhs.serialize() == rhs.serialize()
    }
}
