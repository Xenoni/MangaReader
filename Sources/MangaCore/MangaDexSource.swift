import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Fuente basada en la API pública de MangaDex (https://api.mangadex.org).
public struct MangaDexSource: Source {
    public let id = "mangadex"
    public let name = "MangaDex"

    private let client: HTTPClient
    private let baseURL: URL
    private let languages: [String]
    private let contentRatings: [String]
    private let useDataSaver: Bool
    private let pageSize: Int

    /// - Parameters:
    ///   - languages: idiomas de traducción en orden de preferencia.
    ///   - contentRatings: "safe", "suggestive", "erotica", "pornographic".
    ///   - useDataSaver: true para imágenes comprimidas (menos datos).
    public init(
        client: HTTPClient = URLSessionClient(),
        baseURL: URL = URL(string: "https://api.mangadex.org")!,
        languages: [String] = ["es-la", "es", "en"],
        contentRatings: [String] = ["safe", "suggestive"],
        useDataSaver: Bool = false,
        pageSize: Int = 24
    ) {
        self.client = client
        self.baseURL = baseURL
        self.languages = languages
        self.contentRatings = contentRatings
        self.useDataSaver = useDataSaver
        self.pageSize = pageSize
    }

    // MARK: - Source

    public func popular(page: Int) async throws -> [Manga] {
        try await listManga(extra: [
            URLQueryItem(name: "order[followedCount]", value: "desc"),
            URLQueryItem(name: "hasAvailableChapters", value: "true"),
        ], page: page)
    }

    public func search(query: String, page: Int) async throws -> [Manga] {
        try await listManga(extra: [
            URLQueryItem(name: "title", value: query),
            URLQueryItem(name: "order[relevance]", value: "desc"),
        ], page: page)
    }

    public func chapters(for manga: Manga) async throws -> [Chapter] {
        try await chapters(for: manga, language: nil)
    }

    /// Códigos de idioma en los que el manga tiene capítulos, con los más habituales primero.
    public func availableLanguages(for manga: Manga) async throws -> [String] {
        let one: MDOne<MDEntity<MDMangaAttributes>> = try await get("manga/\(manga.id)", query: [])
        return ChapterLanguage.sorted(one.data.attributes.availableTranslatedLanguages)
    }

    /// - Parameter language: un solo idioma; con `nil` se usan los idiomas con los que se creó la fuente.
    public func chapters(for manga: Manga, language: String?) async throws -> [Chapter] {
        let wanted = language.map { [$0] } ?? languages
        var result: [Chapter] = []
        var offset = 0
        let limit = 100

        while true {
            var query: [URLQueryItem] = [
                URLQueryItem(name: "limit", value: String(limit)),
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "order[chapter]", value: "asc"),
                URLQueryItem(name: "includeExternalUrl", value: "0"),
            ]
            query += wanted.map { URLQueryItem(name: "translatedLanguage[]", value: $0) }
            query += contentRatings.map { URLQueryItem(name: "contentRating[]", value: $0) }

            let list: MDList<MDEntity<MDChapterAttributes>> =
                try await get("manga/\(manga.id)/feed", query: query)

            result += list.data.compactMap { entity in
                // Capítulos alojados en webs externas no tienen páginas propias.
                guard entity.attributes.externalUrl == nil else { return nil }
                return Self.mapChapter(entity, mangaID: manga.id)
            }

            offset += limit
            if list.data.isEmpty || offset >= (list.total ?? 0) { break }
        }
        return result
    }

    public func pages(for chapter: Chapter) async throws -> [Page] {
        let server: MDAtHome = try await get("at-home/server/\(chapter.id)", query: [])
        let folder = useDataSaver ? "data-saver" : "data"
        let files = useDataSaver ? server.chapter.dataSaver : server.chapter.data

        return files.enumerated().compactMap { index, file in
            guard let url = URL(string: "\(server.baseUrl)/\(folder)/\(server.chapter.hash)/\(file)") else {
                return nil
            }
            return Page(index: index, url: url)
        }
    }

    // MARK: - Helpers

    private func listManga(extra: [URLQueryItem], page: Int) async throws -> [Manga] {
        let offset = max(page - 1, 0) * pageSize
        var query: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: String(pageSize)),
            URLQueryItem(name: "offset", value: String(offset)),
            URLQueryItem(name: "includes[]", value: "cover_art"),
        ]
        query += extra
        query += contentRatings.map { URLQueryItem(name: "contentRating[]", value: $0) }
        // Sin filtro de idioma: muchos mangas solo existen en inglés u otros idiomas y también
        // deben aparecer. El idioma se elige dentro de cada manga.

        let list: MDList<MDEntity<MDMangaAttributes>> = try await get("manga", query: query)
        return list.data.map(mapManga)
    }

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem]) async throws -> T {
        var components = URLComponents(
            url: baseURL.appendingPathComponent(path),
            resolvingAgainstBaseURL: false
        )
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw SourceError.invalidURL }

        var request = URLRequest(url: url)
        // MangaDex pide un User-Agent propio y descriptivo.
        request.setValue("MangaReaderPersonal/1.0", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await client.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw SourceError.badStatus(http.statusCode)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw SourceError.decoding(String(describing: error))
        }
    }

    private func localized(_ values: [String: String]) -> String? {
        for language in languages {
            if let value = values[language], !value.isEmpty { return value }
        }
        if let english = values["en"], !english.isEmpty { return english }
        return values.values.first { !$0.isEmpty }
    }

    private func mapManga(_ entity: MDEntity<MDMangaAttributes>) -> Manga {
        let fileName = entity.relationships?
            .first { $0.type == "cover_art" }?
            .attributes?.fileName
        let cover = fileName.flatMap {
            URL(string: "https://uploads.mangadex.org/covers/\(entity.id)/\($0).512.jpg")
        }
        return Manga(
            id: entity.id,
            sourceID: id,
            title: Self.mainTitle(entity.attributes.title),
            coverURL: cover,
            summary: localized(entity.attributes.description),
            status: entity.attributes.status,
            altTitles: Self.altTitles(of: entity.attributes)
        )
    }

    /// Título principal: el inglés si existe, si no el romanizado, si no cualquiera.
    static func mainTitle(_ values: [String: String]) -> String {
        for key in ["en", "ja-ro"] {
            if let value = values[key], !value.isEmpty { return value }
        }
        return values.keys.sorted().compactMap { values[$0] }.first { !$0.isEmpty } ?? "Sin título"
    }

    /// Primer título alternativo de cada idioma. El título principal solo rellena
    /// los idiomas que no tengan alternativo (su clave "en" suele ser el romanizado).
    static func altTitles(of attributes: MDMangaAttributes) -> [String: String] {
        var result: [String: String] = [:]
        for map in attributes.altTitles {
            for (language, value) in map.sorted(by: { $0.key < $1.key })
            where result[language] == nil && !value.isEmpty {
                result[language] = value
            }
        }
        for (language, value) in attributes.title where result[language] == nil && !value.isEmpty {
            result[language] = value
        }
        return result
    }

    /// Vuelve a pedir los datos de mangas ya guardados (títulos en otros idiomas, portada...).
    public func details(for mangas: [Manga]) async throws -> [Manga] {
        let ids = mangas.filter { $0.sourceID == id }.map(\.id)
        var result: [Manga] = []
        var start = 0
        while start < ids.count {
            let chunk = Array(ids[start..<min(start + 50, ids.count)])
            start += 50

            var query: [URLQueryItem] = [
                URLQueryItem(name: "limit", value: String(chunk.count)),
                URLQueryItem(name: "includes[]", value: "cover_art"),
            ]
            query += chunk.map { URLQueryItem(name: "ids[]", value: $0) }
            // Todas las clasificaciones: lo ya guardado no debe desaparecer al refrescar.
            query += ["safe", "suggestive", "erotica", "pornographic"]
                .map { URLQueryItem(name: "contentRating[]", value: $0) }

            let list: MDList<MDEntity<MDMangaAttributes>> = try await get("manga", query: query)
            result += list.data.map(mapManga)
        }
        return result
    }

    static func mapChapter(_ entity: MDEntity<MDChapterAttributes>, mangaID: String) -> Chapter {
        let attributes = entity.attributes
        var published: Date?
        if let raw = attributes.publishAt {
            published = ISO8601DateFormatter().date(from: raw)
        }
        return Chapter(
            id: entity.id,
            mangaID: mangaID,
            number: attributes.chapter.flatMap { Double($0) },
            volume: attributes.volume,
            title: attributes.title,
            language: attributes.translatedLanguage,
            publishedAt: published
        )
    }
}

// MARK: - DTOs de la API (internos)

struct MDList<T: Decodable>: Decodable {
    let data: [T]
    let total: Int?
}

struct MDOne<T: Decodable>: Decodable {
    let data: T
}

struct MDEntity<A: Decodable>: Decodable {
    let id: String
    let attributes: A
    let relationships: [MDRelationship]?
}

struct MDRelationship: Decodable {
    let id: String
    let type: String
    let attributes: MDRelationshipAttributes?
}

struct MDRelationshipAttributes: Decodable {
    let fileName: String?

    // Otras relaciones (autor, etc.) traen atributos distintos: se ignoran.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        fileName = try? container.decode(String.self, forKey: .fileName)
    }

    enum CodingKeys: String, CodingKey { case fileName }
}

struct MDMangaAttributes: Decodable {
    let title: [String: String]
    let altTitles: [[String: String]]
    let description: [String: String]
    let status: String?
    let availableTranslatedLanguages: [String]

    enum CodingKeys: String, CodingKey { case title, altTitles, description, status, availableTranslatedLanguages }

    // MangaDex a veces devuelve [] en vez de {} en campos vacíos: se tolera.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = (try? container.decode([String: String].self, forKey: .title)) ?? [:]
        altTitles = (try? container.decode([[String: String]].self, forKey: .altTitles)) ?? []
        description = (try? container.decode([String: String].self, forKey: .description)) ?? [:]
        status = try? container.decode(String.self, forKey: .status)
        availableTranslatedLanguages =
            ((try? container.decode([String?].self, forKey: .availableTranslatedLanguages)) ?? []).compactMap { $0 }
    }
}

struct MDChapterAttributes: Decodable {
    let volume: String?
    let chapter: String?
    let title: String?
    let translatedLanguage: String?
    let publishAt: String?
    let externalUrl: String?
}

struct MDAtHome: Decodable {
    let baseUrl: String
    let chapter: MDAtHomeChapter
}

struct MDAtHomeChapter: Decodable {
    let hash: String
    let data: [String]
    let dataSaver: [String]
}
