# Nocturne Launcher

> [Version française](README.fr.md)

A native Apple silicon Mac launcher in SwiftUI that installs, updates, and plays
[NocturneRecomp](https://github.com/birabittoh/NocturneRecomp) (*Castlevania: Symphony of the Night*
Xbox Live Arcade static recompilation) from your own XBLA package, keeping saves, settings, and mods
isolated across profiles.

**[Download Nocturne Launcher](https://github.com/matguitarist/NocturneLauncher/releases/latest/download/NocturneLauncher.dmg)** · macOS 26 or later, Apple silicon.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/play-dark.webp">
  <img src="docs/screenshots/play-light.webp" alt="Nocturne Launcher Play page for Castlevania: Symphony of the Night">
</picture>

## What it does

- **Verifies your XBLA package in place** (World and/or Japan) without copying or uploading game data.
- **Installs and updates NocturneRecomp** from its official releases while preserving your saves and settings.
- **Profiles, mods & save backups:** keep isolated profiles with automatic zipped save backups, mod management, and per-profile display/gameplay/controller settings.
- **Game logs & Sparkle updates:** inspect run logs in-app and update automatically.
- **English & French:** follows macOS or switches in Settings.

## Requirements

- Apple silicon Mac running macOS 26 or later.
- Your own legally dumped XBLA package of *Castlevania: Symphony of the Night* (World and/or Japan).

## Build from source

```zsh
./build.sh --open
swift test --scratch-path ~/Library/Developer/NocturneLauncher/test-build
```

## License

MIT. See [LICENSE](LICENSE). Unofficial fan launcher — not affiliated with Konami or
NocturneRecomp's authors. No copyrighted game files are included.
