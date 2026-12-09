import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import MangaCore

/// Sample responses from a paged JSON API.
private enum PagedPages {
    static let search = #"""
    {"success":true,"data":[
      {"id":"49","title":"Paged series","slug":"paged-series","synopsis":"Sinopsis inventada.","cover_url":"/uploads/covers/paged-series/paged-series_cover.webp","cover_thumb_url":"/uploads/covers/paged-series/paged-series_cover_thumb.webp","chapter_count":182},
      {"id":"45","title":"Another paged series","slug":"another-paged-series","synopsis":null,"cover_thumb_url":"/uploads/covers/another-paged-series/another-paged-series_cover_thumb.webp","chapter_count":107}
    ],"meta":{"page":1,"perPage":24,"total":2,"totalPages":1}}
    """#

    static let emptySearch = #"{"success":true,"data":[],"meta":{"page":2,"perPage":24,"total":2,"totalPages":1}}"#

    /// One page of the chapter list: 100 at a time, from 1 onwards (`sort=asc`).
    static func chapters(page: Int, total: Int, perPage: Int = 100) -> String {
        let first = (page - 1) * perPage + 1
        let last = min(page * perPage, total)
        let rows: [String] = first <= last
            ? (first...last).map { number in
                #"{"id":\#(3000 + number),"manhuaId":49,"chapterNumber":\#(number),"volume":null,"title":null,"slug":"cap-\#(number)","pageCount":10,"publishedAt":"2026-04-01T16:49:49.000Z"}"#
            }
            : []
        let pages = (total + perPage - 1) / perPage
        return #"{"success":true,"data":[\#(rows.joined(separator: ","))],"meta":{"page":\#(page),"perPage":\#(perPage),"total":\#(total),"totalPages":\#(pages)}}"#
    }

    static let detail = #"""
    {"success":true,"data":{"chapter":{"id":"3505","manhuaId":"49","chapterNumber":182,"slug":"cap-182","manhuaSlug":"paged-series"},
    "pages":[
      {"id":"40879","releaseId":"3532","pageNumber":1,"imageUrl":"/api/v1/images/release-page?token=abc&release=3532&page=1&format=original","imageWebp":"/api/v1/images/release-page?token=abc&release=3532&page=1&format=webp","width":1280,"height":976},
      {"id":"40880","releaseId":"3532","pageNumber":2,"imageUrl":null,"imageWebp":"/api/v1/images/release-page?token=abc&release=3532&page=2&format=webp","width":1280,"height":1500}
    ]}}
    """#
}

private final class PagedLog: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [URL] = []
    func add(_ url: URL) { lock.lock(); storage.append(url); lock.unlock() }
    var urls: [URL] { lock.lock(); defer { lock.unlock() }; return storage }
}

private final class PagedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var raised = false
    /// `true` only the first time it's called.
    func raiseOnce() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if raised { return false }
        raised = true
        return true
    }
}

private func queryValue(_ url: URL, _ name: String) -> String? {
    URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
}

private func pagedDefinition() throws -> SourceDefinition {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    guard let data = try? Data(contentsOf: root.appendingPathComponent("docs/example-json-paged.json")) else {
        throw XCTSkip("docs/example-json-paged.json wasn't found")
    }
    return try SourceDefinition.decode(data)
}

/// A site with `total` chapters (100 at a time). `failingPage` fails once with 503.
private func pagedSite(total: Int, log: PagedLog = PagedLog(), failingPage: Int? = nil) -> MockClient {
    let flag = PagedFlag()
    return MockClient { request in
        let url = request.url!
        log.add(url)
        let page = queryValue(url, "page").flatMap(Int.init) ?? 1
        switch url.path {
        case "/api/v1/manhuas/search":
            return (Data((page == 1 ? PagedPages.search : PagedPages.emptySearch).utf8), 200)
        case "/api/v1/chapters/manhua/49":
            if page == failingPage, flag.raiseOnce() { return (Data("{}".utf8), 503) }
            return (Data(PagedPages.chapters(page: page, total: total).utf8), 200)
        case let path where path.hasPrefix("/api/v1/chapters/paged-series/"):
            return (Data(PagedPages.detail.utf8), 200)
        default:
            return (Data("{}".utf8), 404)
        }
    }
}

private let pagedManga = Manga(id: "49/paged-series", sourceID: "example-json-paged", title: "Paged series")

final class PagedJSONSourceTests: XCTestCase {
    func testTheExampleIsValidJSON() throws {
        let definition = try pagedDefinition()
        XCTAssertFalse(definition.isHTML)
        XCTAssertEqual(definition.chapters.paged, true)
        XCTAssertNotNil(definition.chapters.totalPages)
        XCTAssertNil(definition.imageHeaders)    // the images don't need a Referer
    }

    func testPopularAsksForTheCatalogueAndKeepsTheNumericIDAndTheSlug() async throws {
        let log = PagedLog()
        let source = JSONSource(definition: try pagedDefinition(), client: pagedSite(total: 5, log: log))

        let list = try await source.popular(page: 1)

        XCTAssertEqual(list.map(\.id), [
            "49/paged-series",
            "45/another-paged-series",
        ])
        XCTAssertEqual(list[0].title, "Paged series")
        XCTAssertEqual(list[0].summary, "Sinopsis inventada.")
        XCTAssertNil(list[1].summary)
        XCTAssertEqual(
            list[0].coverURL?.absoluteString,
            "https://api.paged.example.org/uploads/covers/paged-series/paged-series_cover_thumb.webp"
        )
        let url = try XCTUnwrap(log.urls.first)
        XCTAssertEqual(url.path, "/api/v1/manhuas/search")
        XCTAssertEqual(queryValue(url, "page"), "1")
        XCTAssertEqual(queryValue(url, "perPage"), "24")
        XCTAssertEqual(queryValue(url, "sort"), "popular")
    }

    func testAPageBeyondTheEndIsEmptyAndTheNextPageNumberIsSent() async throws {
        let log = PagedLog()
        let source = JSONSource(definition: try pagedDefinition(), client: pagedSite(total: 5, log: log))

        let list = try await source.popular(page: 2)

        XCTAssertTrue(list.isEmpty)
        XCTAssertEqual(log.urls.first.flatMap { queryValue($0, "page") }, "2")
    }

    func testSearchSendsTheEncodedQuery() async throws {
        let log = PagedLog()
        let source = JSONSource(definition: try pagedDefinition(), client: pagedSite(total: 5, log: log))

        let list = try await source.search(query: "héroe x", page: 1)

        XCTAssertEqual(list.count, 2)
        let url = try XCTUnwrap(log.urls.first)
        XCTAssertEqual(queryValue(url, "q"), "héroe x")
        XCTAssertTrue(url.absoluteString.contains("q=h%C3%A9roe%20x"))
    }

    func testChaptersComeFromEveryPageOldestFirstAskingForTheNumericID() async throws {
        let log = PagedLog()
        // 182 chapters: the API gives 100 per request, so it is two pages.
        let source = JSONSource(definition: try pagedDefinition(), client: pagedSite(total: 182, log: log))

        let chapters = try await source.chapters(for: pagedManga)

        XCTAssertEqual(chapters.count, 182)
        XCTAssertEqual(chapters.first?.number, 1)
        XCTAssertEqual(chapters.last?.number, 182)
        XCTAssertEqual(chapters.map { $0.number ?? 0 }, (1...182).map { Double($0) })
        XCTAssertEqual(chapters[0].id, "49/paged-series::1")
        XCTAssertEqual(chapters[0].mangaID, "49/paged-series")
        XCTAssertNotNil(chapters[0].publishedAt)
        XCTAssertNil(chapters[0].title)
        XCTAssertTrue(log.urls.allSatisfy { $0.path == "/api/v1/chapters/manhua/49" })
        XCTAssertTrue(log.urls.allSatisfy { queryValue($0, "perPage") == "100" && queryValue($0, "sort") == "asc" })
        // The first response says there are 2 pages: exactly those two are requested, no guessing.
        XCTAssertEqual(log.urls.compactMap { queryValue($0, "page") }.sorted(), ["1", "2"])
    }

    func testAShortSeriesNeedsASingleRequest() async throws {
        let log = PagedLog()
        let source = JSONSource(definition: try pagedDefinition(), client: pagedSite(total: 30, log: log))

        let chapters = try await source.chapters(for: pagedManga)

        XCTAssertEqual(chapters.count, 30)
        XCTAssertEqual(log.urls.count, 1)
    }

    func testASeriesWithManyPagesAsksForAllOfThem() async throws {
        let log = PagedLog()
        let source = JSONSource(definition: try pagedDefinition(), client: pagedSite(total: 450, log: log))

        let chapters = try await source.chapters(for: pagedManga)

        XCTAssertEqual(chapters.count, 450)
        XCTAssertEqual(chapters.last?.number, 450)
        XCTAssertEqual(log.urls.compactMap { queryValue($0, "page") }.sorted(), ["1", "2", "3", "4", "5"])
    }

    func testWithoutAPageTotalItKeepsAskingUntilAPageComesEmpty() async throws {
        var definition = try pagedDefinition()
        definition.chapters.totalPages = nil
        let log = PagedLog()
        let source = JSONSource(definition: definition, client: pagedSite(total: 182, log: log))

        let chapters = try await source.chapters(for: pagedManga)

        XCTAssertEqual(chapters.count, 182)
        // Page 1, then the batch 2-5: page 3 comes back empty and ends it.
        XCTAssertEqual(log.urls.count, 1 + ChapterCrawler.batchSize)
    }

    func testDecimalChapterNumbersKeepTheirDecimalInTheID() async throws {
        let body = #"{"success":true,"data":[{"id":1,"chapterNumber":12.5,"title":"Extra"},{"id":2,"chapterNumber":13,"title":null}]}"#
        let calls = PagedLog()
        let client = MockClient { request in
            calls.add(request.url!)
            let page = queryValue(request.url!, "page")
            return (Data((page == "1" ? body : #"{"success":true,"data":[]}"#).utf8), 200)
        }
        let source = JSONSource(definition: try pagedDefinition(), client: client)

        let chapters = try await source.chapters(for: pagedManga)

        XCTAssertEqual(chapters.map(\.id), ["49/paged-series::12.5", "49/paged-series::13"])
        XCTAssertEqual(chapters.map(\.number), [12.5, 13])
        XCTAssertEqual(chapters[0].title, "Extra")
    }

    func testPagesUseTheSlugAndTheChapterNumberAndPreferTheOriginalImage() async throws {
        let log = PagedLog()
        let source = JSONSource(definition: try pagedDefinition(), client: pagedSite(total: 182, log: log))
        let chapter = Chapter(id: SourceHTTP.chapterID(raw: "182", mangaID: pagedManga.id), mangaID: pagedManga.id)

        let pages = try await source.pages(for: chapter)

        XCTAssertEqual(log.urls.map(\.path), ["/api/v1/chapters/paged-series/182"])
        XCTAssertEqual(pages.map(\.index), [0, 1])
        XCTAssertEqual(
            pages[0].url.absoluteString,
            "https://api.paged.example.org/api/v1/images/release-page?token=abc&release=3532&page=1&format=original"
        )
        // Without an original image, the webp is used.
        XCTAssertTrue(pages[1].url.absoluteString.hasSuffix("page=2&format=webp"))
        XCTAssertTrue(pages[0].headers.isEmpty)
    }

    func testADecimalChapterNumberReachesTheAddressAsIs() async throws {
        let log = PagedLog()
        let source = JSONSource(definition: try pagedDefinition(), client: pagedSite(total: 182, log: log))
        let chapter = Chapter(id: SourceHTTP.chapterID(raw: "12.5", mangaID: pagedManga.id), mangaID: pagedManga.id)

        _ = try await source.pages(for: chapter)

        XCTAssertEqual(log.urls.map(\.path), ["/api/v1/chapters/paged-series/12.5"])
    }

    func testAMangaIDWithoutASlugFailsInsteadOfAskingAWrongAddress() async throws {
        let log = PagedLog()
        let source = JSONSource(definition: try pagedDefinition(), client: pagedSite(total: 5, log: log))
        let chapter = Chapter(id: "49::182", mangaID: "49")

        do {
            _ = try await source.pages(for: chapter)
            XCTFail("Should have failed")
        } catch {
            XCTAssertEqual(error as? SourceError, .invalidURL)
        }
        XCTAssertTrue(log.urls.isEmpty)
    }

    func testATemporaryFailureOnOnePageIsRetried() async throws {
        let source = JSONSource(definition: try pagedDefinition(), client: pagedSite(total: 182, failingPage: 2))

        let chapters = try await source.chapters(for: pagedManga)

        XCTAssertEqual(chapters.count, 182)
    }

    func testIDsAreSplitIntoSegmentsForTheAddresses() {
        let variables = SourceHTTP.addingSegments(to: [
            "idRaw": "49/heroe-x", "id": "49/heroe-x", "page": "1/2", "mangaID": "solo",
        ])

        XCTAssertEqual(variables["idRaw.1"], "49")
        XCTAssertEqual(variables["idRaw.2"], "heroe-x")
        XCTAssertNil(variables["idRaw.3"])
        XCTAssertEqual(variables["id.2"], "heroe-x")
        XCTAssertEqual(variables["mangaID.1"], "solo")
        XCTAssertNil(variables["mangaID.2"])
        XCTAssertNil(variables["page.1"])           // only ids are split
        XCTAssertEqual(variables["idRaw"], "49/heroe-x")
    }

    func testAPageTotalNeedsPagedChapters() throws {
        var definition = try pagedDefinition()
        definition.chapters.paged = nil
        XCTAssertThrowsError(try definition.validate())
    }

    func testTooManyRequestsAreRetriedAfterAPause() async throws {
        let calls = PagedLog()
        let client = MockClient { request in
            calls.add(request.url!)
            // The first request gets a 429; the second one works.
            return calls.urls.count == 1 ? (Data("{}".utf8), 429) : (Data(PagedPages.search.utf8), 200)
        }
        let source = JSONSource(definition: try pagedDefinition(), client: client)

        let list = try await source.popular(page: 1)

        XCTAssertEqual(list.count, 2)
        XCTAssertEqual(calls.urls.count, 2)
    }

    func testTooManyRequestsGiveUpAfterThreeAttempts() async throws {
        let calls = PagedLog()
        let client = MockClient { request in
            calls.add(request.url!)
            return (Data("{}".utf8), 429)
        }
        let source = JSONSource(definition: try pagedDefinition(), client: client)

        do {
            _ = try await source.popular(page: 1)
            XCTFail("Should have failed")
        } catch {
            XCTAssertEqual(error as? SourceError, .badStatus(429))
        }
        XCTAssertEqual(calls.urls.count, SourceHTTP.maxRateLimitAttempts)
    }

    func testTheRetryDelayFollowsRetryAfterWithinLimits() throws {
        func response(_ retryAfter: String?) throws -> HTTPURLResponse {
            let fields = retryAfter.map { ["Retry-After": $0] }
            return try XCTUnwrap(HTTPURLResponse(
                url: URL(string: "https://api.paged.example.org/")!,
                statusCode: 429,
                httpVersion: nil,
                headerFields: fields
            ))
        }

        XCTAssertEqual(SourceHTTP.retryDelay(after: try response("3"), attempt: 1), 3)
        XCTAssertEqual(SourceHTTP.retryDelay(after: try response("0"), attempt: 1), 1)
        XCTAssertEqual(SourceHTTP.retryDelay(after: try response("600"), attempt: 1), 10)
        XCTAssertEqual(SourceHTTP.retryDelay(after: try response(nil), attempt: 1), 2)
        XCTAssertEqual(SourceHTTP.retryDelay(after: try response(nil), attempt: 2), 4)
        XCTAssertEqual(SourceHTTP.retryDelay(after: try response("soon"), attempt: 1), 2)
    }

    func testThe429MessageExplainsWhatToDo() {
        let message = SourceError.badStatus(429).errorDescription ?? ""
        XCTAssertTrue(message.contains("429"))
        XCTAssertTrue(message.contains("too many requests"))
    }

    func testPagedJSONChaptersNeedAPagePlaceholder() throws {
        var definition = try pagedDefinition()
        XCTAssertNoThrow(try definition.validate())

        definition.chapters.url = "/api/v1/chapters/manhua/{idRaw.1}"
        XCTAssertThrowsError(try definition.validate())
    }
}
