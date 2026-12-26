// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "NocturneLauncher",
    platforms: [.macOS(.v26)],
    dependencies: [
        // Profile names and files, save backups, upstream updates, shared by my game launchers.
        .package(url: "https://github.com/matguitarist/LauncherKit", from: "0.10.0"),
        // Sparkle updates, the language picker and window behavior, shared by my Mac apps. Brings Sparkle.
        .package(url: "https://github.com/matguitarist/AppShellKit", from: "0.5.1"),
        .package(url: "https://github.com/matguitarist/LogKit", from: "0.8.0"),
        .package(url: "https://github.com/matguitarist/ProcessKit", from: "0.5.0"),
        .package(url: "https://github.com/matguitarist/ArchiveKit", from: "0.4.1"),
        .package(url: "https://github.com/matguitarist/DownloadKit", from: "0.5.0"),
        .package(url: "https://github.com/matguitarist/FileKit", from: "0.5.0"),
        .package(url: "https://github.com/matguitarist/AppTestKit", from: "0.4.1"),
        .package(url: "https://github.com/matguitarist/PictureKit", from: "0.5.2"),
    ],
    targets: [
        .target(
            name: "NocturneLauncherKit",
            dependencies: [.product(name: "LauncherKit", package: "LauncherKit"), 
                .product(name: "LogKit", package: "LogKit"),
                .product(name: "ProcessKit", package: "ProcessKit"),
                .product(name: "ArchiveKit", package: "ArchiveKit"),
                .product(name: "DownloadKit", package: "DownloadKit"),
                .product(name: "PictureKit", package: "PictureKit"),
            ]
        ),
        .executableTarget(
            name: "NocturneLauncher",
            dependencies: [
                "NocturneLauncherKit",
                .product(name: "AppShellDesign", package: "AppShellKit"),
                .product(name: "AppShellUpdates", package: "AppShellKit"),
                .product(name: "LauncherKitUI", package: "LauncherKit"),
                .product(name: "LogKitUI", package: "LogKit"),
                .product(name: "ProcessKit", package: "ProcessKit"),
                .product(name: "ArchiveKit", package: "ArchiveKit"),
                .product(name: "DownloadKit", package: "DownloadKit"),
                .product(name: "FileKit", package: "FileKit"),
                .product(name: "AppTestKit", package: "AppTestKit"),
            ],
            swiftSettings: [.defaultIsolation(MainActor.self)],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(
            name: "NocturneLauncherKitTests",
            dependencies: [
                "NocturneLauncherKit",
                .product(name: "ProcessKit", package: "ProcessKit"),
                .product(name: "DownloadKit", package: "DownloadKit"),
                .product(name: "ArchiveKit", package: "ArchiveKit"),
                .product(name: "LogKit", package: "LogKit"),
            ]
        ),
    ]
)
