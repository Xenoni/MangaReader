// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "MangaReader",
    platforms: [
        .iOS(.v17),
    ],
    products: [
        // La app principal. xtool la empaqueta como .app (ver `product:` en xtool.yml).
        .library(
            name: "MangaReader",
            targets: ["MangaReader"]
        ),
        // Solo la usa el proyecto de CI (project.yml) para enlazar la lógica.
        .library(
            name: "MangaCore",
            targets: ["MangaCore"]
        ),
    ],
    dependencies: [
        // Lectura de HTML con selectores CSS, para las fuentes importadas de tipo «html».
        // Versión exacta: cambiarla es una decisión revisada (Package.resolved y el CI fijan su commit).
        .package(url: "https://github.com/scinfu/SwiftSoup.git", exact: "2.14.3"),
    ],
    targets: [
        // Lógica pura (modelos, fuentes, biblioteca). Sin SwiftUI, así que
        // compila y se prueba en Linux con `swift test`.
        .target(
            name: "MangaCore",
            dependencies: [
                .product(name: "SwiftSoup", package: "SwiftSoup"),
            ]
        ),
        // UI SwiftUI. Todo el código está dentro de `#if canImport(SwiftUI)`
        // para que el paquete también compile en Linux al correr los tests.
        .target(
            name: "MangaReader",
            dependencies: ["MangaCore"]
        ),
        .testTarget(
            name: "MangaCoreTests",
            dependencies: ["MangaCore"]
        ),
    ],
    // Modo Swift 5 para evitar errores de concurrencia estricta mientras
    // el proyecto es pequeño. Puedes pasar a .v6 más adelante.
    swiftLanguageModes: [.v5]
)
