import Foundation

/// Contrato que cumple cada fuente de manga (MangaDex, otras webs, etc.).
/// Para añadir una fuente nueva: crea un struct que cumpla este protocolo
/// y regístralo en `SourceRegistry`.
public protocol Source: Sendable {
    var id: String { get }
    var name: String { get }

    func popular(page: Int) async throws -> [Manga]
    func search(query: String, page: Int) async throws -> [Manga]
    func chapters(for manga: Manga) async throws -> [Chapter]
    func pages(for chapter: Chapter) async throws -> [Page]

    /// Vuelve a pedir los datos de mangas ya guardados. Por defecto no hace nada.
    func details(for mangas: [Manga]) async throws -> [Manga]

    /// Códigos de idioma en los que el manga tiene capítulos. Vacío = la fuente no distingue idiomas.
    func availableLanguages(for manga: Manga) async throws -> [String]

    /// Cabeceras que exige la fuente para servir sus imágenes (portadas y páginas). Normalmente vacío.
    var imageHeaders: [String: String] { get }

    /// Capítulos en un idioma concreto. Con `nil`, o en una fuente sin idiomas, devuelve todos.
    func chapters(for manga: Manga, language: String?) async throws -> [Chapter]
}

public extension Source {
    func details(for mangas: [Manga]) async throws -> [Manga] { [] }
    var imageHeaders: [String: String] { [:] }
    func availableLanguages(for manga: Manga) async throws -> [String] { [] }
    func chapters(for manga: Manga, language: String?) async throws -> [Chapter] {
        try await chapters(for: manga)
    }
}

/// Lista de fuentes disponibles en la app.
public struct SourceRegistry: Sendable {
    public let sources: [any Source]

    public init(sources: [any Source] = [MangaDexSource()]) {
        precondition(!sources.isEmpty, "Debe haber al menos una fuente")
        self.sources = sources
    }

    /// Registro con las fuentes configuradas según los ajustes del usuario.
    /// - Parameters:
    ///   - custom: fuentes importadas por el usuario (ver `SourceDefinition`).
    ///   - builtIn: fuentes que vienen incluidas en la app. Tienen prioridad sobre las importadas con el mismo id.
    public static func make(
        settings: AppSettings,
        custom: [SourceDefinition] = [],
        builtIn: [SourceDefinition] = BuiltInSources.definitions,
        client: HTTPClient = URLSessionClient.sources
    ) -> SourceRegistry {
        var sources: [any Source] = [
            MangaDexSource(
                client: client,
                languages: settings.chapterLanguages,
                useDataSaver: settings.useDataSaver
            ),
        ]
        var seen: Set<String> = [MangaDexSource().id]
        for definition in builtIn + custom where seen.insert(definition.id).inserted {
            if definition.isHTML {
                sources.append(HTMLSource(definition: definition, client: client))
            } else {
                sources.append(JSONSource(definition: definition, client: client))
            }
        }
        return SourceRegistry(sources: sources)
    }

    public var defaultSource: any Source { sources[0] }

    /// Las fuentes que no están desactivadas (las que se ofrecen en Buscar).
    public func enabledSources(disabled: [String]) -> [any Source] {
        sources.filter { !disabled.contains($0.id) }
    }

    public func source(id: String) -> (any Source)? {
        sources.first { $0.id == id }
    }

    /// La fuente con ese ID, o la primera si ya no existe (por ejemplo, una importada que se borró).
    public func sourceOrDefault(id: String) -> any Source {
        source(id: id) ?? defaultSource
    }
}
