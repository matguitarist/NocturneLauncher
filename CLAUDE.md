# Nocturne Launcher (`NocturneLauncher`)

A native Apple silicon Mac launcher in SwiftUI that installs, updates, and plays
[NocturneRecomp](https://github.com/birabittoh/NocturneRecomp) (static recompilation of
*Castlevania: Symphony of the Night* Xbox Live Arcade, built on ReXGlue SDK) from your own XBLA
`LIVE`/STFS package(s), keeping saves, settings, and mods isolated across profiles.

Shared rules for my Mac apps (build and check, design rules, skills, git):
@~/.claude/mac-app-conventions.md

Shared rules for how every project is laid out and named:
@~/.claude/project-layout.md

## Layout

- `Sources/NocturneLauncher/` the app. `App.swift` has the window, menus, and the database location.
- `Sources/NocturneLauncherKit/` NocturneRecomp & XBLA STFS logic: releases (`Game.swift`), STFS
  verification & extraction (`STFSExtractor.swift`, `PackageCheck.swift`), GitHub DMG download &
  updates (`GameRelease.swift`, `UpdateCheck.swift`), profile layout (`ProfileBuilder.swift`,
  `ProfileFiles.swift`), `nocturnerecomp.toml` settings (`GameSettings.swift`), save backups
  (`SaveBackup.swift`), mods (`ModFiles.swift`), art (`GameArt.swift`), launch & reports
  (`GameLaunch.swift`, `GameReport.swift`), and credits (`Credits.swift`).
  Tests in `Tests/NocturneLauncherKitTests/`.
- Shared kits: `LogKit`, `ProcessKit`, `ArchiveKit`, `DownloadKit`, `FileKit`, `AppTestKit`,
  and `Sparkle`.

## How NocturneRecomp works in this launcher

- **Prebuilt macOS arm64 DMG (`birabittoh/NocturneRecomp`).** Downloads
  `nocturnerecomp-<tag>-mac-arm64.dmg` (SHA-256 verified), mounts it read-only via `hdiutil`, copies
  `NocturneRecomp.app` intact into `<DataFolder>/Releases/<version>/NocturneRecomp.app` (preserving
  bundled `libvulkan.1.dylib`, `libMoltenVK.dylib`, and `MoltenVK_icd.json`), and strips quarantine.
- **Per-profile isolation.** Launches `NocturneRecomp.app/Contents/MacOS/nocturnerecomp` with
  `--game_data_root`, `--user_data_root`, `--cache_root`, `--mods_data_root`, `--mods_dump_root`,
  `--update_data_root`, and `--config` pointing inside `<DataFolder>/Profiles/<uuid>/`.
- **XBLA packages (World & Japan).** Recognizes both World (`xbla-world`) and Japan (`xbla-jp`)
  `LIVE`/STFS packages (plain file, `.zip`, or `.7z`) by verifying `default.xex` SHA-256. Either one
  is enough to play; installing both adds Japan's story movies, Japanese voices, and artwork.
