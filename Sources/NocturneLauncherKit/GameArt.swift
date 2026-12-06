import Foundation
import ImageIO

/// Reads Castlevania: Symphony of the Night art & manuals in place from the player's media folder.
public struct GameArt: Equatable, Sendable {
    public var backdrop: URL?
    public var logo: URL?
    public var box: URL?
    public var manual: URL?

    public init(backdrop: URL? = nil, logo: URL? = nil, box: URL? = nil, manual: URL? = nil) {
        self.backdrop = backdrop
        self.logo = logo
        self.box = box
        self.manual = manual
    }

    public var isEmpty: Bool { backdrop == nil && logo == nil && box == nil && manual == nil }

    static let backdropFolders = ["fanart", "screenshots", "titlescreens", "Named_Snaps", "Named_Titles"]
    static let logoFolders = ["logos", "wheel", "marquees", "Named_Logos"]
    static let boxFolders = ["2dboxes", "covers", "boxart", "box2dfront", "Named_Boxarts", "3dboxes"]
    static let manualFolders = ["manuals"]
    static let imageExtensions = ["png", "jpg", "jpeg", "heic", "webp"]

    public static func standardRoots(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        [
            "Emulation/Media/xbox360",
            "Emulation/Media/psx",
            "ES-DE/downloaded_media/xbox360",
            "ES-DE/downloaded_media/psx",
            "Library/Application Support/RetroArch/thumbnails/Sony - PlayStation",
        ].map { home.appending(path: $0, directoryHint: .isDirectory) }
    }

    public static func find(in roots: [URL]) -> GameArt {
        let names = Game.releaseNames
        let retroArch = names.map { String($0.map { "&*/:`<>?\\|".contains($0) ? "_" : $0 }) }
        var seen = Set<String>()
        let allNames = (names + retroArch).filter { seen.insert($0).inserted }

        for root in roots where FileManager.default.fileExists(atPath: root.path) {
            let art = GameArt(
                backdrop: first(in: root, folders: backdropFolders, names: allNames, extensions: imageExtensions),
                logo: first(in: root, folders: logoFolders, names: allNames, extensions: imageExtensions),
                box: first(in: root, folders: boxFolders, names: allNames, extensions: imageExtensions),
                manual: first(in: root, folders: manualFolders, names: allNames, extensions: ["pdf"])
            )
            if !art.isEmpty { return art }
        }
        return GameArt()
    }

    static func first(in root: URL, folders: [String], names: [String], extensions: [String]) -> URL? {
        let fm = FileManager.default
        for folder in folders {
            let dir = root.appending(path: folder, directoryHint: .isDirectory)
            guard fm.fileExists(atPath: dir.path) else { continue }
            for name in names {
                for ext in extensions {
                    let file = dir.appending(path: "\(name).\(ext)")
                    if fm.fileExists(atPath: file.path) { return file }
                }
            }
        }
        return nil
    }

    public static func image(at url: URL, maxPixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
