# Nocturne Launcher (`NocturneLauncher`)

A native Apple silicon Mac launcher in SwiftUI that installs, updates, and plays
[NocturneRecomp](https://github.com/birabittoh/NocturneRecomp) (static recompilation of
*Castlevania: Symphony of the Night* XBLA) with isolated profiles, per-profile `nocturnerecomp.toml`
settings, mods, save backups, and automatic updates.

## Main jobs

1. Pick and verify the player's own XBLA `LIVE`/STFS package(s) — World (`xbla-world`) and/or Japan
   (`xbla-jp`) — by verifying `default.xex` SHA-256 without permanently copying the raw package.
2. Download and verify the latest `birabittoh/NocturneRecomp` macOS arm64 `.dmg` from GitHub, mount
   and stage `NocturneRecomp.app` (with bundled MoltenVK), and set up isolated portable profiles.
3. Play *Castlevania: Symphony of the Night* with per-profile saves, automatic save backups before
   updating/playing, Display & Gameplay settings (`nocturnerecomp.toml`), per-profile mods, optional
   game art, and update notifications.

## Look

Native macOS 26 with a Crimson Moon brand accent (when Mac accent is Multicolor). English and French
throughout.
