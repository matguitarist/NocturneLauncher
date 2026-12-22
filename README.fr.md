# Nocturne Launcher

> [English version](README.md)

Un lanceur natif en SwiftUI pour Mac Apple Silicon qui installe, met à jour et lance
[NocturneRecomp](https://github.com/birabittoh/NocturneRecomp) (recompilation statique de
*Castlevania: Symphony of the Night* Xbox Live Arcade) à partir de votre propre paquet XBLA, en
gardant sauvegardes, réglages et mods isolés par profil.

**[Télécharger Nocturne Launcher](https://github.com/matguitarist/NocturneLauncher/releases/latest/download/NocturneLauncher.dmg)** · macOS 26 ou plus récent, Apple Silicon.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/play-dark.webp">
  <img src="docs/screenshots/play-light.webp" alt="Page Jouer de Nocturne Launcher pour Castlevania: Symphony of the Night">
</picture>

## Ce qu’il fait

- **Vérifie votre paquet XBLA sur place** (World et/ou Japon) sans jamais copier ni envoyer de fichiers du jeu.
- **Installe et met à jour NocturneRecomp** depuis ses versions officielles en conservant vos sauvegardes et réglages.
- **Profils, mods et sauvegardes :** créez des profils isolés avec sauvegardes zippées automatiques, gestion des mods et réglages d’affichage, de jeu et de manette par profil.
- **Journaux et mises à jour Sparkle :** consultez le journal d’exécution dans l’app et recevez les mises à jour automatiquement.
- **Français et anglais :** suit macOS ou se choisit dans les Réglages.

## Prérequis

- Mac Apple Silicon sous macOS 26 ou plus récent.
- Votre propre copie légale du paquet XBLA de *Castlevania: Symphony of the Night* (World et/ou Japon).

## Compiler depuis les sources

```zsh
./build.sh --open
swift test --scratch-path ~/Library/Developer/NocturneLauncher/test-build
```

## Licence

MIT. Voir [LICENSE](LICENSE). Lanceur non officiel — sans lien avec Konami ni les auteurs de
NocturneRecomp. Aucun fichier protégé du jeu n’est inclus.
