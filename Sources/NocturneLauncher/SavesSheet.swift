import AppKit
import NocturneLauncherKit
import SwiftUI

extension AppModel {
    func startBackup(_ profile: Profile) {
        Task { await backupSaves(for: profile) }
    }

    func backupSaves(for profile: Profile, label: String? = nil) async {
        guard !backingUp else { return }
        backingUp = true
        defer { backingUp = false }
        backupMessage = nil
        backupError = nil
        let saves = profile.savesFolder
        let folder = DataFolder.backups(for: profile.uuid)
        let name = profile.name
        let result = await Task.detached(priority: .userInitiated) { () async -> Result<URL, SaveBackup.Failure> in
            do throws(SaveBackup.Failure) {
                return .success(try await SaveBackup(.nocturne).backup(saves: saves, into: folder, profileName: name, label: label))
            } catch {
                return .failure(error)
            }
        }.value
        switch result {
        case .success(let zip):
            log.post(.info, "Backed up saves for \(name) to \(zip.lastPathComponent)", source: "Saves")
            backupMessage = String(localized: "Saved backup: \(zip.lastPathComponent)")
        case .failure(.noSaves):
            backupError = String(localized: "There are no saves in this profile yet.")
        case .failure(let error):
            log.post(.error, "Backup failed for \(name): \(error)", source: "Saves")
            backupError = String(localized: "Unable to back up saves.")
        }
    }
}

struct SavesSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let profile: Profile

    @State private var backups: [SaveBackup.Backup] = []
    @State private var confirmRestore: SaveBackup.Backup?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text("Saves — \(profile.name)")
                    .font(.title2.bold())
                Text("Back up this profile's user data folder or restore an earlier backup.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .padding(Space.lg)
            Divider()
            List {
                Section("Backups") {
                    if backups.isEmpty {
                        Text("No backups yet.").foregroundStyle(.secondary)
                    } else {
                        ForEach(backups, id: \.url) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.url.deletingPathExtension().lastPathComponent)
                                    Text(item.date.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Restore") { confirmRestore = item }
                                    .disabled(model.isPlaying)
                            }
                        }
                    }
                }
            }
            .listStyle(.inset)
            if let message = model.backupMessage {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, Space.lg)
                    .padding(.vertical, Space.sm)
            }
            if let error = model.backupError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
                    .font(.callout)
                    .padding(.horizontal, Space.lg)
                    .padding(.vertical, Space.sm)
            }
            Divider()
            HStack(spacing: Space.md) {
                Button("Back Up Now") {
                    Task {
                        await model.backupSaves(for: profile)
                        reload()
                    }
                }
                .disabled(model.backingUp || model.isPlaying)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(Space.lg)
        }
        .frame(width: 500, height: 440)
        .onAppear { reload() }
        .confirmationDialog("Restore this backup?", isPresented: Binding(get: { confirmRestore != nil }, set: { if !$0 { confirmRestore = nil } })) {
            Button("Restore", role: .destructive) {
                if let item = confirmRestore {
                    Task { await restore(item) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("A safety backup of your current saves will be made first.")
        }
    }

    private func reload() {
        backups = SaveBackup(.nocturne).list(in: DataFolder.backups(for: profile.uuid))
    }

    private func restore(_ item: SaveBackup.Backup) async {
        if ProfileFiles(.nocturne).hasSaves(game: profile.folder) {
            await model.backupSaves(for: profile, label: "before restore")
        }
        let saves = profile.savesFolder
        let result = await Task.detached(priority: .userInitiated) { () async -> Result<Void, SaveBackup.Failure> in
            do throws(SaveBackup.Failure) { try await SaveBackup(.nocturne).restore(item.url, into: saves); return .success(()) } catch { return .failure(error) }
        }.value
        switch result {
        case .success:
            model.backupError = nil
            model.backupMessage = String(localized: "Restored backup.")
            reload()
        case .failure:
            model.backupError = String(localized: "Unable to restore that backup.")
        }
    }
}
