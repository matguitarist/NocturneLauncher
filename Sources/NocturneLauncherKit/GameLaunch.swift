import Foundation

/// Builds the launch command for `NocturneRecomp.app/Contents/MacOS/nocturnerecomp` with every root
/// cvar pointed inside the profile folder for full per-profile isolation.
public enum GameLaunch {
    public struct Prepared: Sendable {
        public var executable: URL
        public var arguments: [String]
        public var workingDirectory: URL
    }

    public enum Problem: Error, Equatable, Sendable {
        case missingExecutable
    }

    public static func prepare(appBundle: URL, profileFolder: URL, extraArguments: [String] = []) throws(Problem) -> Prepared {
        let exec = appBundle.appending(path: "Contents/MacOS/\(Game.executableName)")
        guard FileManager.default.isExecutableFile(atPath: exec.path) else { throw .missingExecutable }
        try? ProfileBuilder.ensureProfileDirectories(at: profileFolder)

        let args = [
            "--game_data_root=\(profileFolder.appending(path: "assets").path)",
            "--user_data_root=\(profileFolder.appending(path: "user").path)",
            "--cache_root=\(profileFolder.appending(path: "cache").path)",
            "--mods_data_root=\(profileFolder.appending(path: "mods").path)",
            "--mods_dump_root=\(profileFolder.appending(path: "dumps").path)",
            "--update_data_root=\(profileFolder.appending(path: "update").path)",
            "--config=\(GameSettings.file(in: profileFolder).path)",
        ] + extraArguments

        return Prepared(executable: exec, arguments: args, workingDirectory: profileFolder)
    }
}
