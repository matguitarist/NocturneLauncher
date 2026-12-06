import Foundation

/// Per-profile mods under `<profile>/mods/`.
public enum ModFiles {
    public struct Item: Equatable, Identifiable, Sendable {
        public var url: URL
        public var isDirectory: Bool
        public var size: Int64

        public var id: String { url.path }
        public var name: String { url.lastPathComponent }

        public init(url: URL, isDirectory: Bool, size: Int64) {
            self.url = url
            self.isDirectory = isDirectory
            self.size = size
        }
    }

    public static func folder(in profileFolder: URL) -> URL {
        profileFolder.appending(path: "mods", directoryHint: .isDirectory)
    }

    public static func list(in profileFolder: URL) -> [Item] {
        let fm = FileManager.default
        let dir = folder(in: profileFolder)
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey]) else { return [] }
        return files
            .filter { !$0.lastPathComponent.hasPrefix(".") }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map { url in
                let vals = try? url.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])
                return Item(url: url, isDirectory: vals?.isDirectory ?? false, size: Int64(vals?.fileSize ?? 0))
            }
    }

    public static func add(_ source: URL, to profileFolder: URL) throws -> URL {
        let fm = FileManager.default
        let dir = folder(in: profileFolder)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let dst = dir.appending(path: source.lastPathComponent)
        if fm.fileExists(atPath: dst.path) { try fm.removeItem(at: dst) }
        try fm.copyItem(at: source, to: dst)
        return dst
    }

    public static func remove(_ item: Item) throws {
        try FileManager.default.removeItem(at: item.url)
    }
}
