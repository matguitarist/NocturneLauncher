import Foundation

/// Supported Xbox Live Arcade releases recognized by NocturneRecomp (`src/installer/release_id.cpp`).
public enum XBLARelease: String, CaseIterable, Codable, Equatable, Hashable, Identifiable, Sendable {
    case world = "xbla-world"
    case japan = "xbla-jp"

    public var id: String { rawValue }

    /// Subfolder inside `assets/`.
    public var folderName: String { rawValue }

    public var shortName: String {
        switch self {
        case .world: "World"
        case .japan: "Japan"
        }
    }

    public var title: String {
        switch self {
        case .world: "Castlevania: Symphony of the Night (XBLA, World)"
        case .japan: "Dracula X: Nocturne in the Moonlight (XBLA, Japan)"
        }
    }

    /// Exact SHA-256 of `default.xex` inside the STFS package.
    public var xexSHA256: String {
        switch self {
        case .world: "26a58b074c5dd6185b77a8111a0012866d11cba674b4b0810d79dbf07ad68aa6"
        case .japan: "a524d039ee167c89bfd710033ac6fb43bbc874ae4dec1473c51d08f7974ea61b"
        }
    }

    public static func matching(xexSHA256: String) -> XBLARelease? {
        let lower = xexSHA256.lowercased()
        return allCases.first { $0.xexSHA256 == lower }
    }
}

/// Constants for Castlevania: Symphony of the Night launched via NocturneRecomp.
public enum Game {
    public static let name = "Symphony of the Night"
    public static let fullName = "Castlevania: Symphony of the Night"
    public static let port = "NocturneRecomp"
    public static let appBundleName = "NocturneRecomp.app"
    public static let executableName = "nocturnerecomp"

    /// Release names used to discover box art, logos, backdrops, and manuals.
    public static let releaseNames: [String] = [
        "Castlevania - Symphony of the Night (USA)",
        "Castlevania - Symphony of the Night (World)",
        "Castlevania: Symphony of the Night",
        "Castlevania - Symphony of the Night",
        "Akumajou Dracula X - Gekka no Yasoukyoku (Japan)",
    ]
}
