// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "NocturneLauncher",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
        .package(url: "https://github.com/matguitarist/LogKit", from: "0.6.0"),
        .package(url: "https://github.com/matguitarist/ProcessKit", from: "0.2.1"),
        .package(url: "https://github.com/matguitarist/ArchiveKit", from: "0.2.0"),
        .package(url: "https://github.com/matguitarist/DownloadKit", from: "0.2.0"),
        .package(url: "https://github.com/matguitarist/FileKit", from: "0.2.0"),
        .package(url: "https://github.com/matguitarist/AppTestKit", from: "0.2.0"),
    ],
    targets: [
        .target(
            name: "NocturneLauncherKit",
            dependencies: [
                .product(name: "LogKit", package: "LogKit"),
                .product(name: "ProcessKit", package: "ProcessKit"),
                .product(name: "ArchiveKit", package: "ArchiveKit"),
                .product(name: "DownloadKit", package: "DownloadKit"),
            ]
        ),
        .executableTarget(
            name: "NocturneLauncher",
            dependencies: [
                "NocturneLauncherKit",
                .product(name: "Sparkle", package: "Sparkle"),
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
            ]
        ),
    ]
)
