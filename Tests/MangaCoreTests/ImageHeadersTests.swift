import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import MangaCore

/// Sample pages from a site that requires a `Referer` on its images.
private enum HeaderPages {
    static let search = #"""
    <html><body>
    <div class="grid gap-1 grid-cols-2 md:grid-cols-5 lg:grid-cols-8">
      <div><a href="/manga/9999/not-a-result">filter</a></div>
    </div>
    <div class="my-3 grid justify-end gap-3 grid-cols-2 md:grid-cols-3 lg:grid-cols-5">
      <div>
        <a href="/manga/2/great-adventure" class="relative block">
          <figure><img data-src="https://cdn.reader.example.org/file/ejemplo-cabeceras/i/2.webp?h=abc" alt="Great adventure Great adventure" class="lazy"/></figure>
        </a>
        <div class="flex flex-col justify-end">
          <a href="/manga/2/great-adventure" class="mb-2"><div class="mt-3 font-black leading-tight line-clamp-2">Great adventure</div></a>
        </div>
      </div>
      <div>
        <a href="/manga/3258/great-adventure-color-edition" class="relative block">
          <figure><img data-src="https://cdn.reader.example.org/file/ejemplo-cabeceras/i/3258.webp" class="lazy"/></figure>
        </a>
        <div><a href="/manga/3258/great-adventure-color-edition"><div class="font-black">Great adventure (color edition)</div></a></div>
      </div>
    </div>
    </body></html>
    """#

    static let manga = #"""
    <html><body>
      <a href="/chapters/1-1/outside-the-list">Chapter 999</a>
      <div id="chapters" class="p-3">
        <div data-filter-list class="my-3 grid">
          <a class="border" href="/chapters/2-11197000/great-adventure-chapter-1197" title=" Chapter 1197">Chapter 1197</a>
          <a class="border" href="/chapters/2-11196500/great-adventure-chapter-1196-5" title=" Chapter 1196.5">Chapter 1196.5</a>
          <a class="border" href="/chapters/2-11196000/great-adventure-chapter-1196" title=" Chapter 1196">Chapter 1196</a>
        </div>
      </div>
    </body></html>
    """#

    static let chapter = #"""
    <html><body>
      <img src="/static/logo.png">
      <chapter-page><picture><img class="js-page" data-src="https://cdn.reader.example.org/file/mangap/2026/45/2/11197000/aaa/1.jpeg" alt="p1" loading="lazy"/></picture></chapter-page>
      <chapter-page><picture><img class="js-page" data-src="https://cdn.reader.example.org/file/mangap/2026/45/2/11197000/aaa/2.jpeg" alt="p2" loading="lazy"/></picture></chapter-page>
    </body></html>
    """#
}

private final class HeaderLog: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []
    func add(_ value: String) { lock.lock(); storage.append(value); lock.unlock() }
    var values: [String] { lock.lock(); defer { lock.unlock() }; return storage }
}

private func headerDefinition() throws -> SourceDefinition {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    guard let data = try? Data(contentsOf: root.appendingPathComponent("docs/example-html-headers.json")) else {
        throw XCTSkip("docs/example-html-headers.json wasn't found")
    }
    return try SourceDefinition.decode(data)
}

private func headerSite(log: HeaderLog = HeaderLog()) -> MockClient {
    MockClient { request in
        let url = request.url!
        log.add(url.absoluteString)
        switch url.path {
        case "/search", "/mangas/new": return (Data(HeaderPages.search.utf8), 200)
        case "/manga/2/great-adventure": return (Data(HeaderPages.manga.utf8), 200)
        case "/chapters/2-11197000/great-adventure-chapter-1197": return (Data(HeaderPages.chapter.utf8), 200)
        default: return (Data("<html></html>".utf8), 404)
        }
    }
}

final class HeaderSiteTests: XCTestCase {
    func testTheExampleIsValid() throws {
        let definition = try headerDefinition()
        XCTAssertTrue(definition.isHTML)
        XCTAssertEqual(definition.imageHeaders, ["Referer": "https://reader.example.org/"])
    }

    func testSearchReadsOnlyTheResultsGrid() async throws {
        let log = HeaderLog()
        let source = HTMLSource(definition: try headerDefinition(), client: headerSite(log: log))

        let list = try await source.search(query: "gran aventura", page: 1)

        XCTAssertEqual(list.map(\.id), ["2/great-adventure", "3258/great-adventure-color-edition"])
        XCTAssertEqual(list.map(\.title), ["Great adventure", "Great adventure (color edition)"])
        XCTAssertEqual(list[0].coverURL?.absoluteString, "https://cdn.reader.example.org/file/ejemplo-cabeceras/i/2.webp?h=abc")
        XCTAssertEqual(log.values, ["https://reader.example.org/search?q=gran%20aventura&type=&status=&page=1"])
    }

    func testPopularUsesTheNewMangasListing() async throws {
        let log = HeaderLog()
        let source = HTMLSource(definition: try headerDefinition(), client: headerSite(log: log))

        _ = try await source.popular(page: 3)

        XCTAssertEqual(log.values, ["https://reader.example.org/mangas/new?page=3"])
    }

    func testChaptersComeOldestFirstWithDecimalNumbers() async throws {
        let source = HTMLSource(definition: try headerDefinition(), client: headerSite())
        let manga = Manga(id: "2/great-adventure", sourceID: "example-headers", title: "Great adventure")

        let chapters = try await source.chapters(for: manga)

        XCTAssertEqual(chapters.map(\.number), [1196, 1196.5, 1197])    // the link outside #chapters doesn't count
        XCTAssertEqual(chapters.last?.id, "2/great-adventure::2-11197000/great-adventure-chapter-1197")
    }

    func testPagesAreRequestedWithTheSitesOwnChapterIDAndCarryTheReferer() async throws {
        let log = HeaderLog()
        let source = HTMLSource(definition: try headerDefinition(), client: headerSite(log: log))
        let chapters = try await source.chapters(
            for: Manga(id: "2/great-adventure", sourceID: "example-headers", title: "Great adventure")
        )

        let pages = try await source.pages(for: chapters.last!)

        XCTAssertEqual(pages.count, 2)
        XCTAssertEqual(pages[0].url.absoluteString, "https://cdn.reader.example.org/file/mangap/2026/45/2/11197000/aaa/1.jpeg")
        XCTAssertEqual(pages[1].headers, ["Referer": "https://reader.example.org/"])
        XCTAssertEqual(log.values.last, "https://reader.example.org/chapters/2-11197000/great-adventure-chapter-1197")
    }
}

final class ImageHeadersTests: XCTestCase {
    private let manga = Manga(id: "m1", sourceID: "example-headers", title: "T", coverURL: URL(string: "https://cdn.example.org/c.jpg"))

    private func headerRecorder() -> (MockClient, HeaderLog) {
        let log = HeaderLog()
        let client = MockClient { request in
            log.add(request.value(forHTTPHeaderField: "Referer") ?? "no referer")
            return (Data("ok".utf8), 200)
        }
        return (client, log)
    }

    private func tempRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("hdr-\(UUID().uuidString)", isDirectory: true)
    }

    func testDownloadsSendThePagesHeaders() async throws {
        let root = tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let (client, log) = headerRecorder()
        let store = DownloadStore(root: root, client: client, maxConcurrent: 1)
        let page = Page(index: 0, url: URL(string: "https://cdn.example.org/1.jpg")!, headers: ["Referer": "https://site.org/"])

        try await store.download(chapter: Chapter(id: "c", mangaID: "m1"), manga: manga, pages: [page])

        XCTAssertEqual(log.values, ["https://site.org/"])
    }

    func testPagesWithoutHeadersSendNone() async throws {
        let root = tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let (client, log) = headerRecorder()
        let store = DownloadStore(root: root, client: client, maxConcurrent: 1)

        try await store.download(
            chapter: Chapter(id: "c", mangaID: "m1"),
            manga: manga,
            pages: [Page(index: 0, url: URL(string: "https://cdn.example.org/1.jpg")!)]
        )

        XCTAssertEqual(log.values, ["no referer"])
    }

    func testCoversAreRequestedWithTheSourceHeaders() async throws {
        let root = tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let (client, log) = headerRecorder()
        let covers = CoverStore(root: root, client: client)

        _ = await covers.cache(manga, headers: ["Referer": "https://site.org/"])

        XCTAssertEqual(log.values, ["https://site.org/"])
    }

    func testImageHeadersAreValidated() throws {
        func make(_ headers: [String: String]) throws -> SourceDefinition {
            var definition = try headerDefinition()
            definition.imageHeaders = headers
            try definition.validate()
            return definition
        }
        XCTAssertNoThrow(try make(["Referer": "https://a.org/"]))
        XCTAssertThrowsError(try make(["Bad:Name": "x"]))
        XCTAssertThrowsError(try make(["Referer": "a\nX-Evil: 1"]))
        XCTAssertThrowsError(try make([" ": "x"]))
        XCTAssertThrowsError(try make(Dictionary(uniqueKeysWithValues: (0..<11).map { ("H\($0)", "v") })))
    }

    func testSourcesWithoutImageHeadersReportNone() {
        XCTAssertEqual(MangaDexSource().imageHeaders, [:])
        XCTAssertEqual(UnavailableSource(id: "x").imageHeaders, [:])
    }
}
