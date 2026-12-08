@_exported import LauncherKit

// Profile names, copying a profile, keeping its saves, and save backups come from LauncherKit.

public extension SaveLayout {
    /// NocturneRecomp keeps saves and settings in the profile's `user/` folder, all of it backed up. A copy leaves out
    /// the shader cache and starts with an empty one.
    static let nocturne = SaveLayout(
        folder: "user",
        settings: ["nocturnerecomp.toml"],
        notCopied: ["cache"],
        emptyInCopy: ["cache"])
}
