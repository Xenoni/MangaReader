import XCTest
@testable import MangaCore

final class MangaDexSourceTests: XCTestCase {
    func testSearchParsesMangaAndCovers() async throws {
        let source = MangaDexSource(client: MockClient.returning(Fixtures.mangaList))

        let results = try await source.search(query: "hoshi", page: 1)

        XCTAssertEqual(results.count, 2)

        // Sin título en inglés: usa el primer título disponible.
        XCTAssertEqual(results[0].id, "m1")
        XCTAssertEqual(results[0].title, "Hoshi no Ko")
        XCTAssertEqual(results[0].summary, "A story.")
        XCTAssertEqual(
            results[0].coverURL?.absoluteString,
            "https://uploads.mangadex.org/covers/m1/cover1.jpg.512.jpg"
        )

        // `description: []` (vacío) no debe romper el parser.
        XCTAssertEqual(results[1].title, "Second")
        XCTAssertNil(results[1].summary)
        XCTAssertNil(results[1].coverURL)
    }

    func testChaptersSkipExternalAndParseNumbers() async throws {
        let source = MangaDexSource(client: MockClient.returning(Fixtures.chapterFeed))
        let manga = Manga(id: "m1", sourceID: "mangadex", title: "Test")

        let chapters = try await source.chapters(for: manga)

        // El capítulo con externalUrl se descarta.
        XCTAssertEqual(chapters.map(\.id), ["ch1", "ch2"])
        XCTAssertEqual(chapters[0].number, 1)
        XCTAssertEqual(chapters[1].number, 1.5)
        XCTAssertNotNil(chapters[0].publishedAt)
    }

    func testChaptersRequestsTheFeedPath() async throws {
        let source = MangaDexSource(client: MockClient { request in
            XCTAssertEqual(request.url?.path, "/manga/m1/feed")
            XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"), "MangaReaderPersonal/1.0")
            return (Data(Fixtures.chapterFeed.utf8), 200)
        })
        let manga = Manga(id: "m1", sourceID: "mangadex", title: "Test")

        _ = try await source.chapters(for: manga)
    }

    func testAvailableLanguagesComeSortedWithTheCommonOnesFirst() async throws {
        let source = MangaDexSource(client: MockClient { request in
            XCTAssertEqual(request.url?.path, "/manga/m1")
            return (Data(Fixtures.mangaOne.utf8), 200)
        })
        let manga = Manga(id: "m1", sourceID: "mangadex", title: "Test")

        let languages = try await source.availableLanguages(for: manga)

        // es-la y en primero; el resto por nombre (Português, Русский); el null se ignora.
        XCTAssertEqual(languages, ["es-la", "en", "pt-br", "ru"])
    }

    func testMangaWithoutLanguageListGivesAnEmptyList() async throws {
        let source = MangaDexSource(client: MockClient.returning(
            #"{ "data": { "id": "m1", "attributes": { "title": { "en": "T" } } } }"#
        ))
        let languages = try await source.availableLanguages(for: Manga(id: "m1", sourceID: "mangadex", title: "T"))
        XCTAssertEqual(languages, [])
    }

    func testChaptersInAChosenLanguageAskOnlyForThatLanguage() async throws {
        let seen = CallLog()
        let languagesSeen = LanguageBox()
        let source = MangaDexSource(client: MockClient { request in
            let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
            languagesSeen.set(items.filter { $0.name == "translatedLanguage[]" }.compactMap(\.value))
            seen.add(1)
            return (Data(Fixtures.chapterFeed.utf8), 200)
        })
        let manga = Manga(id: "m1", sourceID: "mangadex", title: "Test")

        _ = try await source.chapters(for: manga, language: "ru")

        XCTAssertEqual(languagesSeen.value, ["ru"])
        XCTAssertEqual(seen.values.count, 1)
    }

    func testChaptersWithoutALanguageUseTheSourceDefaults() async throws {
        let languagesSeen = LanguageBox()
        let source = MangaDexSource(client: MockClient { request in
            let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
            languagesSeen.set(items.filter { $0.name == "translatedLanguage[]" }.compactMap(\.value))
            return (Data(Fixtures.chapterFeed.utf8), 200)
        }, languages: ["es-la", "en"])

        _ = try await source.chapters(for: Manga(id: "m1", sourceID: "mangadex", title: "T"))

        XCTAssertEqual(languagesSeen.value, ["es-la", "en"])
    }

    func testPagesBuildImageURLs() async throws {
        let chapter = Chapter(id: "ch1", mangaID: "m1")

        let normal = MangaDexSource(client: MockClient.returning(Fixtures.atHome))
        let pages = try await normal.pages(for: chapter)
        XCTAssertEqual(pages.count, 2)
        XCTAssertEqual(pages[0].url.absoluteString, "https://cdn.example.org/data/abc/1.png")
        XCTAssertEqual(pages[1].index, 1)

        let saver = MangaDexSource(client: MockClient.returning(Fixtures.atHome), useDataSaver: true)
        let saverPages = try await saver.pages(for: chapter)
        XCTAssertEqual(saverPages[0].url.absoluteString, "https://cdn.example.org/data-saver/abc/1s.jpg")
    }

    func testBadStatusThrows() async {
        let source = MangaDexSource(client: MockClient.returning("{}", status: 500))
        do {
            _ = try await source.popular(page: 1)
            XCTFail("Debía lanzar error")
        } catch {
            XCTAssertEqual(error as? SourceError, .badStatus(500))
        }
    }

    func testInvalidJSONThrowsDecodingError() async {
        let source = MangaDexSource(client: MockClient.returning("no es json"))
        do {
            _ = try await source.popular(page: 1)
            XCTFail("Debía lanzar error")
        } catch let error as SourceError {
            if case .decoding = error { return }
            XCTFail("Error inesperado: \(error)")
        } catch {
            XCTFail("Error inesperado: \(error)")
        }
    }
}

private final class LanguageBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [String] = []
    func set(_ value: [String]) { lock.lock(); stored = value; lock.unlock() }
    var value: [String] { lock.lock(); defer { lock.unlock() }; return stored }
}
