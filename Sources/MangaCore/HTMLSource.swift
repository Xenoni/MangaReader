import Foundation
import SwiftSoup
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Generic source for `html` websites: reads pages with CSS selectors following a `SourceDefinition`
/// imported by the user. Only uses https addresses.
public struct HTMLSource: Source {
    public let id: String
    public let name: String

    private let definition: SourceDefinition
    private let client: HTTPClient
    private let timeout: TimeInterval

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

    /// Chapter pages requested at the same time when the list is paged.
    static let chapterBatchSize = ChapterCrawler.batchSize
    /// Safety cap on chapter pages per manga (at 10 per page, about 2000 chapters).
    static let maxChapterPages = ChapterCrawler.maxPages
    /// Cap on chapters generated from a total read from the site.
    static let maxGeneratedChapters = 20_000

    public func chapters(for manga: Manga) async throws -> [Chapter] {
        let endpoint = definition.chapters

        // If the site says how many chapters there are and their addresses follow a pattern, one request is enough.
        if let generated = try await generatedChapters(of: manga) { return generated }

        var result: [Chapter]
        if endpoint.paged == true {
            result = try await pagedChapters(of: manga)
        } else {
            result = try await chapterPage(of: manga, page: 1)
        }
        if endpoint.order == "desc" { result.reverse() }
        return result
    }

    /// Walks `{page}` one by one (in batches) until a page brings nothing new.
    private func pagedChapters(of manga: Manga) async throws -> [Chapter] {
        try await ChapterCrawler.crawl { page in
            try await self.chapterPageRetrying(of: manga, page: page)
        }
    }

    /// Builds the chapter list without walking its pages: reads how many there are (`count`, on the first
    /// page) and builds each id with the `generate` template. Returns `nil` if the source doesn't use it
    /// or the total couldn't be read (then the pages are walked as usual).
    private func generatedChapters(of manga: Manga) async throws -> [Chapter]? {
        let endpoint = definition.chapters
        guard let generator = endpoint.generate, let countSpec = endpoint.count else { return nil }

        let document = try await withRetries { try await chapterDocument(of: manga, page: 1) }
        guard let total = HTMLField.first(countSpec, in: document).flatMap({ Int($0) }),
              total > 0, total <= Self.maxGeneratedChapters,
              let regex = try? NSRegularExpression(pattern: generator.match)
        else { return nil }

        let whole = NSRange(manga.id.startIndex..., in: manga.id)
        guard let match = regex.firstMatch(in: manga.id, options: [], range: whole), match.range == whole else {
            return nil
        }
        let template = regex.replacementString(for: match, in: manga.id, offset: 0, template: generator.id)

        return (1...total).map { number in
            Chapter(
                id: SourceHTTP.chapterID(
                    raw: template.replacingOccurrences(of: "{n}", with: String(number)),
                    mangaID: manga.id
                ),
                mangaID: manga.id,
                number: Double(number)
            )
        }
    }

    private func chapterPageRetrying(of manga: Manga, page: Int) async throws -> [Chapter] {
        try await ChapterCrawler.withRetries { try await chapterPage(of: manga, page: page) }
    }

    private func withRetries<T>(_ operation: () async throws -> T) async throws -> T {
        try await ChapterCrawler.withRetries(operation)
    }

    private func chapterDocument(of manga: Manga, page: Int) async throws -> Document {
        let endpoint = definition.chapters
        return try await fetchDocument(
            endpoint.url,
            variables: SourceHTTP.addingSegments(to: [
                "id": JSONSource.encodePath(manga.id),
                "idRaw": manga.id,
                "page": String(page),
            ]),
            scope: endpoint.scope
        )
    }

    private func chapterPage(of manga: Manga, page: Int) async throws -> [Chapter] {
        let endpoint = definition.chapters
        let document = try await chapterDocument(of: manga, page: page)
        let rows = try select(endpoint.list, in: document)

        return rows.compactMap { row in
            guard let chapterID = HTMLField.first(endpoint.id, in: row) else { return nil }
            func read(_ spec: FieldSpec?) -> String? {
                spec.flatMap { HTMLField.first($0, in: row) }
            }
            return Chapter(
                id: SourceHTTP.chapterID(raw: chapterID, mangaID: manga.id),
                mangaID: manga.id,
                number: read(endpoint.number).flatMap { Double($0) },
                volume: read(endpoint.volume),
                title: read(endpoint.title),
                language: read(endpoint.language),
                publishedAt: read(endpoint.date).flatMap { JSONSource.parseDate($0, format: endpoint.dateFormat) }
            )
        }
    }

    public func pages(for chapter: Chapter) async throws -> [Page] {
        let endpoint = definition.pages
        let rawID = SourceHTTP.rawChapterID(chapter.id, mangaID: chapter.mangaID)
        let variables = SourceHTTP.addingSegments(to: [
            "id": JSONSource.encodePath(rawID),
            "mangaID": JSONSource.encodePath(chapter.mangaID),
            "idRaw": rawID,
            "mangaIDRaw": chapter.mangaID,
        ])

        let addresses: [String]
        if let pattern = endpoint.regex, !pattern.isEmpty {
            // The images come inside the page's text (for example, in a script).
            let text = try await fetchText(endpoint.url, variables: variables)
            addresses = try HTMLField.extract(pattern: pattern, scope: endpoint.scope, from: text)
        } else {
            let document = try await fetchDocument(endpoint.url, variables: variables)
            let spec = endpoint.page ?? FieldSpec(["@src"])
            addresses = try select(endpoint.list, in: document).compactMap { HTMLField.first(spec, in: $0) }
        }

        // Only https images are accepted; numbering follows the order found.
        let urls = addresses.compactMap { SourceHTTP.absoluteURL($0, baseURL: definition.baseURL) }
        let headers = imageHeaders
        return urls.enumerated().map { Page(index: $0.offset, url: $0.element, headers: headers) }
    }

    // MARK: - Parsing

    private func mangaList(_ endpoint: ListEndpoint, page: Int, query: String) async throws -> [Manga] {
        let start = definition.pageStart ?? 1
        let size = definition.pageSize ?? 20
        let variables = [
            "page": String(start + max(page - 1, 0)),
            "offset": String(max(page - 1, 0) * size),
            "query": JSONSource.encodeQuery(query),
        ]
        let template = (page <= 1 ? endpoint.firstURL : nil) ?? endpoint.url
        let document = try await fetchDocument(template, variables: variables, scope: endpoint.scope)
        let items = try select(endpoint.list, in: document)

        // Many sites repeat the same series in several sections of a page: keep the first one.
        var seen = Set<String>()
        return items.compactMap { item in
            guard let mangaID = HTMLField.first(endpoint.id, in: item),
                  let title = HTMLField.first(endpoint.title, in: item),
                  seen.insert(mangaID).inserted
            else { return nil }
            func read(_ spec: FieldSpec?) -> String? {
                spec.flatMap { HTMLField.first($0, in: item) }
            }
            return Manga(
                id: mangaID,
                sourceID: id,
                title: title,
                coverURL: read(endpoint.cover).flatMap { SourceHTTP.absoluteURL($0, baseURL: definition.baseURL) },
                summary: read(endpoint.summary),
                status: read(endpoint.status)
            )
        }
    }

    private func select(_ selector: String?, in root: Element) throws -> [Element] {
        guard let selector, !selector.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw SourceError.decoding(L("“list” with the elements' selector is missing"))
        }
        do {
            return try root.select(selector).array()
        } catch {
            throw SourceError.decoding(L("The selector “%@” isn't valid", selector))
        }
    }

    // MARK: - Network

    private func fetchDocument(
        _ template: String,
        variables: [String: String],
        scope: String? = nil
    ) async throws -> Document {
        var text = try await fetchText(template, variables: variables)
        if let scope, !scope.isEmpty {
            // Reading only the part that matters is much faster than parsing the whole page.
            // If that part isn't there, an empty page (no elements) is parsed.
            text = HTMLField.captures(of: scope, in: text, all: false).first ?? ""
        }
        do {
            return try SwiftSoup.parse(text, definition.baseURL)
        } catch {
            throw SourceError.decoding(L("The page's HTML couldn't be read"))
        }
    }

    private func fetchText(_ template: String, variables: [String: String]) async throws -> String {
        let expanded = try JSONSource.expand(template, variables: variables)
        guard let url = SourceHTTP.absoluteURL(expanded, baseURL: definition.baseURL) else {
            throw SourceError.invalidURL
        }

        var request = URLRequest(url: url)
        request.setValue("MangaReaderPersonal/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
        for (field, value) in definition.headers ?? [:] {
            request.setValue(value, forHTTPHeaderField: field)
        }

        let (data, response) = try await SourceHTTP.send(request, client: client, timeout: timeout)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw SourceError.badStatus(http.statusCode)
        }
        return String(decoding: data, as: UTF8.self)
    }
}
