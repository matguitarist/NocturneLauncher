import LauncherKitUI
import NocturneLauncherKit
import SwiftUI

struct DisplaySettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var settings = GameSettings()
    @State private var loadedProfileID: UUID?
    @State private var saveError: String?

    var body: some View {
        if let profile = model.currentProfile {
            ProfileSettingsSection(profiles: model.profiles, current: profile, isPlaying: model.isPlaying) {
                model.selection = $0.uuid
            }
            Group {
                Section("Window") {
                    Toggle("Full screen", isOn: $settings.fullscreen)
                    Toggle("V-Sync", isOn: $settings.vsync)
                }
                Section {
                    Picker("Screen filter", selection: $settings.screenFilter) {
                        Text("None").tag(GameSettings.ScreenFilter.none)
                        Text("Scanlines").tag(GameSettings.ScreenFilter.scanlines)
                        Text("LCD Grid").tag(GameSettings.ScreenFilter.lcdGrid)
                        Text("CRT").tag(GameSettings.ScreenFilter.crt)
                        Text("Enhanced").tag(GameSettings.ScreenFilter.enhanced)
                    }
                    LabeledContent("Filter intensity") {
                        HStack {
                            Slider(value: Binding(
                                get: { Double(settings.screenFilterIntensity) },
                                set: { settings.screenFilterIntensity = Int($0.rounded()) }
                            ), in: 0...100, step: 5)
                            Text("\(settings.screenFilterIntensity)%")
                                .monospacedDigit()
                                .frame(width: 40, alignment: .trailing)
                        }
                    }
                    .disabled(settings.screenFilter == .none || settings.screenFilter == .enhanced)
                    LabeledContent("Screen curvature") {
                        HStack {
                            Slider(value: Binding(
                                get: { Double(settings.screenCurvature) },
                                set: { settings.screenCurvature = Int($0.rounded()) }
                            ), in: 0...100, step: 5)
                            Text("\(settings.screenCurvature)%")
                                .monospacedDigit()
                                .frame(width: 40, alignment: .trailing)
                        }
                    }
                    LabeledContent("Gamma") {
                        HStack {
                            Slider(value: $settings.displayGamma, in: 0.6...1.6, step: 0.05)
                            Text(String(format: "%.2f", settings.displayGamma))
                                .monospacedDigit()
                                .frame(width: 40, alignment: .trailing)
                        }
                    }
                    LabeledContent("Overlay UI scale") {
                        HStack {
                            Slider(value: $settings.uiScale, in: 0.75...1.75, step: 0.05)
                            Text("\(Int((settings.uiScale * 100).rounded()))%")
                                .monospacedDigit()
                                .frame(width: 40, alignment: .trailing)
                        }
                    }
                } header: {
                    Text("Picture & CRT")
                } footer: {
                    Text("NocturneRecomp renders through bundled MoltenVK on macOS, so built-in CRT, scanlines, LCD grid, and curvature shaders work natively.")
                }
                .onAppear { load(profile) }
                .onChange(of: profile.uuid) { load(profile) }
                .onChange(of: settings) { _, newValue in
                    guard loadedProfileID == profile.uuid else { return }
                    save(newValue, profile)
                }
            }
            .disabled(model.isPlaying)
            // The game rewrites its files when it quits: read them again then.
            .onChange(of: model.isPlaying) { load(profile) }
            SettingsErrorSection(saveError)
        } else {
            Section {
                Text("Install NocturneRecomp first to configure display settings.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func load(_ profile: Profile) {
        loadedProfileID = nil
        settings = GameSettings.load(from: GameSettings.file(in: profile.folder))
        loadedProfileID = profile.uuid
    }

    private func save(_ settings: GameSettings, _ profile: Profile) {
        guard !model.isPlaying else { return }
        do {
            try settings.save(to: GameSettings.file(in: profile.folder))
            saveError = nil
        } catch {
            saveError = String(localized: "Unable to save these settings: \(error.localizedDescription)")
            model.log.post(.error, "Unable to save the settings of \(profile.name): \(error.localizedDescription)", source: "Settings")
        }
    }
}

/// Settings › Sound: the profile's volume, in nocturnerecomp.toml (audio_volume, 0 to 1).
struct SoundSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var settings = GameSettings()
    @State private var loadedProfileID: UUID?
    @State private var saveError: String?

    var body: some View {
        if let profile = model.currentProfile {
            ProfileSettingsSection(profiles: model.profiles, current: profile, isPlaying: model.isPlaying) {
                model.selection = $0.uuid
            }
            Group {
                Section {
                    VolumeRow(value: volume)
                } header: {
                    Text("Sound")
                } footer: {
                    Text("Saved in nocturnerecomp.toml for \(profile.name).")
                }
                .onAppear { load(profile) }
                .onChange(of: profile.uuid) { load(profile) }
                .onChange(of: settings) { _, newValue in
                    guard loadedProfileID == profile.uuid else { return }
                    save(newValue, profile)
                }
            }
            .disabled(model.isPlaying)
            // The game rewrites its files when it quits: read them again then.
            .onChange(of: model.isPlaying) { load(profile) }
            SettingsErrorSection(saveError)
        } else {
            Section {
                Text("Install NocturneRecomp first to configure sound settings.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// The file keeps a fraction; the row shows a percent in fives.
    private var volume: Binding<Int> {
        Binding { Int((settings.audioVolume * 100).rounded()) } set: { settings.audioVolume = Double($0) / 100 }
    }

    private func load(_ profile: Profile) {
        loadedProfileID = nil
        settings = GameSettings.load(from: GameSettings.file(in: profile.folder))
        loadedProfileID = profile.uuid
    }

    private func save(_ settings: GameSettings, _ profile: Profile) {
        guard !model.isPlaying else { return }
        do {
            try settings.save(to: GameSettings.file(in: profile.folder))
            saveError = nil
        } catch {
            saveError = String(localized: "Unable to save these settings: \(error.localizedDescription)")
            model.log.post(.error, "Unable to save the settings of \(profile.name): \(error.localizedDescription)", source: "Settings")
        }
    }
}

struct GameplaySettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var settings = GameSettings()
    @State private var loadedProfileID: UUID?
    @State private var saveError: String?

    var body: some View {
        if let profile = model.currentProfile {
            ProfileSettingsSection(profiles: model.profiles, current: profile, isPlaying: model.isPlaying) {
                model.selection = $0.uuid
            }
            Group {
                Section("Language & Releases") {
                    Picker("Game language", selection: $settings.language) {
                        Text("English").tag(GameSettings.GameLanguage.en)
                        Text("Français").tag(GameSettings.GameLanguage.fr)
                        Text("日本語").tag(GameSettings.GameLanguage.ja)
                        Text("Español").tag(GameSettings.GameLanguage.es)
                        Text("Deutsch").tag(GameSettings.GameLanguage.de)
                        Text("Italiano").tag(GameSettings.GameLanguage.it)
                    }
                    Toggle("Force English voices (when Japan package is installed)", isOn: $settings.forceEnglishVoices)
                    Picker("Artwork", selection: $settings.jpArtwork) {
                        Text("Automatic").tag(GameSettings.ArtworkStyle.auto)
                        Text("World").tag(GameSettings.ArtworkStyle.world)
                        Text("Japan (Dracula X)").tag(GameSettings.ArtworkStyle.jp)
                    }
                }
                Section {
                    Toggle("Show NocturneRecomp start screen on launch", isOn: $settings.showStartScreen)
                } header: {
                    Text("Startup")
                } footer: {
                    Text("Saved in nocturnerecomp.toml for \(profile.name). Press F4 in-game for the full overlay including randomizer and gamepad bindings.")
                }
                .onAppear { load(profile) }
                .onChange(of: profile.uuid) { load(profile) }
                .onChange(of: settings) { _, newValue in
                    guard loadedProfileID == profile.uuid else { return }
                    save(newValue, profile)
                }
            }
            .disabled(model.isPlaying)
            // The game rewrites its files when it quits: read them again then.
            .onChange(of: model.isPlaying) { load(profile) }
            SettingsErrorSection(saveError)
        } else {
            Section {
                Text("Install NocturneRecomp first to configure gameplay settings.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func load(_ profile: Profile) {
        loadedProfileID = nil
        settings = GameSettings.load(from: GameSettings.file(in: profile.folder))
        loadedProfileID = profile.uuid
    }

    private func save(_ settings: GameSettings, _ profile: Profile) {
        guard !model.isPlaying else { return }
        do {
            try settings.save(to: GameSettings.file(in: profile.folder))
            saveError = nil
        } catch {
            saveError = String(localized: "Unable to save these settings: \(error.localizedDescription)")
            model.log.post(.error, "Unable to save the settings of \(profile.name): \(error.localizedDescription)", source: "Settings")
        }
    }
}
