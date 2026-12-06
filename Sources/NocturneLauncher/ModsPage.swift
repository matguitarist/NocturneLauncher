import AppKit
import NocturneLauncherKit
import SwiftUI
import UniformTypeIdentifiers

struct ModsPage: View {
    @Environment(AppModel.self) private var model
    @State private var items: [ModFiles.Item] = []
    @State private var adding = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let profile = model.currentProfile {
                List {
                    Section {
                        if items.isEmpty {
                            Text("No mods installed in this profile yet. Add mod folders or archives here, or manage them from NocturneRecomp's start screen.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(items) { item in
                                HStack {
                                    Image(systemName: item.isDirectory ? "folder" : "doc")
                                        .foregroundStyle(.secondary)
                                    Text(item.name)
                                    Spacer()
                                    if !item.isDirectory {
                                        Text(ByteCountFormatter.string(fromByteCount: item.size, countStyle: .file))
                                            .font(.callout)
                                            .foregroundStyle(.secondary)
                                    }
                                    Button("Remove", systemImage: "trash", role: .destructive) {
                                        remove(item, profile: profile)
                                    }
                                    .labelStyle(.iconOnly)
                                    .buttonStyle(.borderless)
                                }
                            }
                        }
                    } header: {
                        HStack {
                            Text("Profile Mods")
                            Spacer()
                            Button("Add…") { adding = true }
                                .buttonStyle(.borderless)
                            Button("Open Folder") {
                                let folder = ModFiles.folder(in: profile.folder)
                                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                                NSWorkspace.shared.open(folder)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
                .onAppear { reload(profile) }
                .onChange(of: profile.uuid) { reload(profile) }
                .fileImporter(isPresented: $adding, allowedContentTypes: [.folder, .item], allowsMultipleSelection: true) { result in
                    guard case .success(let urls) = result else { return }
                    for url in urls {
                        let scoped = url.startAccessingSecurityScopedResource()
                        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                        do {
                            _ = try ModFiles.add(url, to: profile.folder)
                            model.log.post(.info, "Added mod \(url.lastPathComponent)", source: "Mods")
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                    reload(profile)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if let errorMessage {
                        HStack {
                            Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                                .symbolRenderingMode(.multicolor)
                            Spacer()
                            Button("Done") { self.errorMessage = nil }
                        }
                        .padding(.horizontal, Space.lg)
                        .padding(.vertical, Space.md)
                        .background(.bar)
                    }
                }
            } else {
                ContentUnavailableView(
                    "No Profile Yet",
                    systemImage: SidebarItem.mods.symbol,
                    description: Text("Install NocturneRecomp from the Play page to manage mods.")
                )
            }
        }
        .navigationTitle("Mods")
    }

    private func reload(_ profile: Profile) {
        items = ModFiles.list(in: profile.folder)
    }

    private func remove(_ item: ModFiles.Item, profile: Profile) {
        do {
            try ModFiles.remove(item)
            model.log.post(.info, "Removed mod \(item.name)", source: "Mods")
            reload(profile)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
