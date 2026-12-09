import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Fuente genérica que se comporta según una `SourceDefinition` importada por el usuario.
/// Solo habla con APIs que responden JSON y solo usa direcciones https.
public struct JSONSource: Source {
    public let id: String
    public let name: String

    private let definition: SourceDefinition
    private let client: HTTPClient
    private let timeout: TimeInterval

    /// - Parameter timeout: segundos máximos de espera por petición (en total, no entre datos).
    public init(definition: SourceDefinition, client: HTTPClient = URLSessionClient.sources, timeout: TimeInterval = 25) {
        self.id = definition.id
        self.name = definition.name
        self.definition = definition
        self.client = client
        self.timeout = timeout
    }

    // MARK: - Source

    public var imageHeaders: [String: String] { definition.imageHeaders ?? [:] }

    public func popular(page: Int) async throws -> [Manga] {
        try await mangaList(definition.popular, page: page, query: "")
    }

    public func search(query: String, page: Int) async throws -> [Manga] {
        guard let endpoint = definition.search else { return [] }
        return try await mangaList(endpoint, page: page, query: query)
    }

    public func chapters(for manga: Manga) async throws -> [Chapter] {
        let endpoint = definition.chapters
        var result: [Chapter]
        if endpoint.paged == true {
            result = try await pagedChapters(of: manga)
        } else {
            result = try await chapterPage(of: manga, page: 1).chapters
        }
        if endpoint.order == "desc" { result.reverse() }
        return result
    }

    /// La API reparte los capítulos en páginas (con un tope por petición). Se pide la primera y, con el
    /// número de páginas que ella misma indica (`totalPages`), solo las que faltan; sin ese dato se
    /// recorren hasta que una venga vacía.
    private func pagedChapters(of manga: Manga) async throws -> [Chapter] {
        let first = try await ChapterCrawler.withRetries { try await self.chapterPage(of: manga, page: 1) }
        let last = min(first.pageCount ?? ChapterCrawler.maxPages, ChapterCrawler.maxPages)
        guard last > 1 else { return first.chapters }

        let rest = try await ChapterCrawler.crawl(from: 2, through: last) { page in
            try await ChapterCrawler.withRetries { try await self.chapterPage(of: manga, page: page) }.chapters
        }
        var seen = Set(first.chapters.map(\.id))
        return first.chapters + rest.filter { seen.insert($0.id).inserted }
    }

    private struct ChapterPage {
        var chapters: [Chapter]
        /// Número total de páginas, si la respuesta lo dice.
        var pageCount: Int?
    }

    private func chapterPage(of manga: Manga, page: Int) async throws -> ChapterPage {
        let endpoint = definition.chapters
        let root = try await fetch(
            endpoint.url,
            variables: SourceHTTP.addingSegments(to: [
                "id": Self.encodePath(manga.id),
                "idRaw": manga.id,
                "page": String(page),
            ])
        )
        let items = try listItems(in: root, path: endpoint.list)

        let chapters: [Chapter] = items.compactMap { item in
            guard let chapterID = JSONPath.first(endpoint.id, item: item, root: root) else { return nil }
            func read(_ spec: FieldSpec?) -> String? {
                spec.flatMap { JSONPath.first($0, item: item, root: root) }
            }
            return Chapter(
                id: SourceHTTP.chapterID(raw: chapterID, mangaID: manga.id),
                mangaID: manga.id,
                number: read(endpoint.number).flatMap { Double($0) },
                volume: read(endpoint.volume),
                title: read(endpoint.title),
                language: read(endpoint.language),
                publishedAt: read(endpoint.date).flatMap { Self.parseDate($0, format: endpoint.dateFormat) }
            )
        }
        let pageCount = endpoint.totalPages
            .flatMap { JSONPath.first($0, item: root, root: root) }
            .flatMap { Int($0) }
        return ChapterPage(chapters: chapters, pageCount: pageCount)
    }

    public func pages(for chapter: Chapter) async throws -> [Page] {
        let endpoint = definition.pages
        let rawID = SourceHTTP.rawChapterID(chapter.id, mangaID: chapter.mangaID)
        let root = try await fetch(
            endpoint.url,
            variables: SourceHTTP.addingSegments(to: [
                "id": Self.encodePath(rawID),
                "mangaID": Self.encodePath(chapter.mangaID),
                "idRaw": rawID,
                "mangaIDRaw": chapter.mangaID,
            ])
        )
        let items = try listItems(in: root, path: endpoint.list)
        let spec = endpoint.page ?? FieldSpec(["."])

        // Solo se aceptan imágenes por https; la numeración sigue el orden de la lista.
        let urls = items.compactMap { item in
            JSONPath.first(spec, item: item, root: root).flatMap { absoluteURL($0) }
        }
        let headers = imageHeaders
        return urls.enumerated().map { Page(index: $0.offset, url: $0.element, headers: headers) }
    }

    // MARK: - Lectura

    private func mangaList(_ endpoint: ListEndpoint, page: Int, query: String) async throws -> [Manga] {
        let start = definition.pageStart ?? 1
        let size = definition.pageSize ?? 20
        let variables = [
            "page": String(start + max(page - 1, 0)),
            "offset": String(max(page - 1, 0) * size),
            "query": Self.encodeQuery(query),
        ]
        let template = (page <= 1 ? endpoint.firstURL : nil) ?? endpoint.url
        let root = try await fetch(template, variables: variables)
        let items = try listItems(in: root, path: endpoint.list)

        var seen = Set<String>()
        return items.compactMap { item in
            guard let mangaID = JSONPath.first(endpoint.id, item: item, root: root),
                  let title = JSONPath.first(endpoint.title, item: item, root: root),
                  seen.insert(mangaID).inserted
            else { return nil }
            func read(_ spec: FieldSpec?) -> String? {
                spec.flatMap { JSONPath.first($0, item: item, root: root) }
            }
            return Manga(
                id: mangaID,
                sourceID: id,
                title: title,
                coverURL: read(endpoint.cover).flatMap { absoluteURL($0) },
                summary: read(endpoint.summary),
                status: read(endpoint.status)
            )
        }
    }

    private func listItems(in root: Any, path: String?) throws -> [Any] {
        guard let path, !path.trimmingCharacters(in: .whitespaces).isEmpty else {
            if let array = root as? [Any] { return array }
            throw SourceError.decoding("La respuesta no es una lista; indica «list» con la ruta a la lista")
        }
        guard let array = JSONPath.resolve(path, item: root, root: root) as? [Any] else {
            throw SourceError.decoding("No se encontró la lista «\(path)» en la respuesta")
        }
        return array
    }

    // MARK: - Red

    private func fetch(_ template: String, variables: [String: String]) async throws -> Any {
        let expanded = try Self.expand(template, variables: variables)
        guard let url = absoluteURL(expanded) else { throw SourceError.invalidURL }

        var request = URLRequest(url: url)
        request.setValue("MangaReaderPersonal/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        for (field, value) in definition.headers ?? [:] {
            request.setValue(value, forHTTPHeaderField: field)
        }

        let (data, response) = try await send(request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw SourceError.badStatus(http.statusCode)
        }
        do {
            return try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        } catch {
            throw SourceError.decoding("La respuesta no es un JSON válido")
        }
    }

    /// Envía la petición y falla con `.timeout` si no termina a tiempo.
    private func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try await SourceHTTP.send(request, client: client, timeout: timeout)
    }

    /// Une con `baseURL` si es relativa y acepta solo https.
    private func absoluteURL(_ text: String) -> URL? {
        SourceHTTP.absoluteURL(text, baseURL: definition.baseURL)
    }

    // MARK: - Plantillas de dirección

    /// Sustituye `{variable}` por su valor. Una variable desconocida es un error.
    static func expand(_ template: String, variables: [String: String]) throws -> String {
        var output = ""
        var rest = Substring(template)
        while let open = rest.firstIndex(of: "{") {
            output += rest[..<open]
            guard let close = rest[open...].firstIndex(of: "}") else { throw SourceError.invalidURL }
            let name = String(rest[rest.index(after: open)..<close])
            guard let value = variables[name] else { throw SourceError.invalidURL }
            output += value
            rest = rest[rest.index(after: close)...]
        }
        output += rest
        return output
    }

    /// Para texto dentro de una consulta (`?q=...`): codifica todo salvo letras, números y `-._~`.
    static func encodeQuery(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
    }

    /// Para identificadores dentro de la ruta: igual, pero deja pasar `/`.
    static func encodePath(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: unreserved.union(CharacterSet(charactersIn: "/"))) ?? ""
    }

    private static let unreserved = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"
    )

    static func parseDate(_ raw: String, format: String?) -> Date? {
        switch format ?? "iso8601" {
        case "unix":
            return Double(raw).map { Date(timeIntervalSince1970: $0) }
        case "unixMillis":
            return Double(raw).map { Date(timeIntervalSince1970: $0 / 1000) }
        case let pattern where pattern != "iso8601":
            // Patrón propio, por ejemplo «MMM-dd-yyyy» para «Aug-10-2018».
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(identifier: "UTC")
            formatter.dateFormat = pattern
            return formatter.date(from: raw)
        default:
            let plain = ISO8601DateFormatter()
            if let date = plain.date(from: raw) { return date }
            let fractional = ISO8601DateFormatter()
            fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return fractional.date(from: raw)
        }
    }
}

/// Fuente que ya no existe (por ejemplo, una importada que se borró). Cualquier petición falla
/// con un error claro, en lugar de preguntarle a otra fuente con identificadores que no son suyos.
public struct UnavailableSource: Source {
    public let id: String
    public var name: String { "Fuente no disponible" }

    public init(id: String) {
        self.id = id
    }

    public func popular(page: Int) async throws -> [Manga] { throw SourceError.notFound }
    public func search(query: String, page: Int) async throws -> [Manga] { throw SourceError.notFound }
    public func chapters(for manga: Manga) async throws -> [Chapter] { throw SourceError.notFound }
    public func pages(for chapter: Chapter) async throws -> [Page] { throw SourceError.notFound }
}
