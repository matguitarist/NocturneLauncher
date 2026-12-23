import CoreGraphics
import Foundation
import LauncherKit
import PictureKit

public typealias GameArt = LauncherKit.GameArt

public extension GameArt {
    static func standardRoots(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        standardRoots(
            systems: ["xbox360", "psx"],
            retroArchSystems: ["Sony - PlayStation"],
            home: home
        )
    }

    static func find(in roots: [URL]) -> GameArt {
        find(
            releaseNames: Game.releaseNames,
            in: roots,
            imageExtensions: PictureFile.imageExtensions
        )
    }

    static func image(at url: URL, maxPixels: Int) -> CGImage? {
        Pictures.thumbnail(at: url, maxPixels: maxPixels)
    }
}
