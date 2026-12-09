import Foundation

/// What every manga source implements (MangaDex, imported sources...).
/// To add a source in code: write a type that conforms to this protocol and register it in `SourceRegistry`.
public protocol Source: Sendable {
    var id: String { get }
    var name: String { get }

    func popular(page: Int) async throws -> [Manga]
    func search(query: String, page: Int) async throws -> [Manga]
    func chapters(for manga: Manga) async throws -> [Chapter]
    func pages(for chapter: Chapter) async throws -> [Page]

    /// Fetches saved mangas again to refresh their data. Does nothing by default.
    func details(for mangas: [Manga]) async throws -> [Manga]

    /// Language codes the manga has chapters in. Empty = the source doesn't tell languages apart.
    func availableLanguages(for manga: Manga) async throws -> [String]

    /// Headers the source requires to serve its images (covers and pages). Usually empty.
    var imageHeaders: [String: String] { get }

    /// Chapters in one language. With `nil`, or for a source without languages, returns all of them.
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

/// The sources available in the app.
public struct SourceRegistry: Sendable {
    public let sources: [any Source]

    public init(sources: [any Source] = [MangaDexSource()]) {
        precondition(!sources.isEmpty, "There must be at least one source")
        self.sources = sources
    }

    /// Registry with the sources set up according to the user's settings.
    /// - Parameters:
    ///   - custom: sources imported by the user (see `SourceDefinition`).
    ///   - builtIn: sources included in the app. They win over imported ones with the same id.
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

    /// Sources that aren't turned off (the ones offered in Browse).
    public func enabledSources(disabled: [String]) -> [any Source] {
        sources.filter { !disabled.contains($0.id) }
    }

    public func source(id: String) -> (any Source)? {
        sources.first { $0.id == id }
    }

    /// The source with that ID, or the first one if it no longer exists (for example, a removed import).
    public func sourceOrDefault(id: String) -> any Source {
        source(id: id) ?? defaultSource
    }
}
