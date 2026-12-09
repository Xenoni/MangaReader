// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "MangaReader",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v17),
    ],
    products: [
        // The main app. xtool packages it as a .app (see `product:` in xtool.yml).
        .library(
            name: "MangaReader",
            targets: ["MangaReader"]
        ),
        // Only used by the CI project (project.yml) to link the logic.
        .library(
            name: "MangaCore",
            targets: ["MangaCore"]
        ),
    ],
    dependencies: [
        // HTML parsing with CSS selectors, for imported "html" sources.
        // Exact version: changing it is a reviewed decision (Package.resolved and CI pin its commit).
        .package(url: "https://github.com/scinfu/SwiftSoup.git", exact: "2.14.3"),
    ],
    targets: [
        // Pure logic (models, sources, library) and the app's texts. No SwiftUI, so
        // it builds and is tested on Linux with `swift test`.
        .target(
            name: "MangaCore",
            dependencies: [
                .product(name: "SwiftSoup", package: "SwiftSoup"),
            ],
            resources: [.process("Resources")]
        ),
        // SwiftUI UI. All its code is inside `#if canImport(SwiftUI)`
        // so the package also builds on Linux when running the tests.
        .target(
            name: "MangaReader",
            dependencies: ["MangaCore"]
        ),
        .testTarget(
            name: "MangaCoreTests",
            dependencies: ["MangaCore"]
        ),
    ],
    // Swift 5 mode, to avoid strict-concurrency errors while
    // the project is small. It can move to .v6 later.
    swiftLanguageModes: [.v5]
)
