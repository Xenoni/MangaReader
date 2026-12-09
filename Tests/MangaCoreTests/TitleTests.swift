import XCTest
@testable import MangaCore

final class TitleTests: XCTestCase {
    private let frieren = Manga(
        id: "m1",
        sourceID: "mangadex",
        title: "Sousou no Frieren",
        altTitles: ["en": "Frieren: Beyond Journey's End", "es": "Frieren y el viaje al más allá"]
    )

    func testWithoutAltTitlesTheMainTitleIsUsed() {
        let bare = Manga(id: "m", sourceID: "mangadex", title: "Principal")
        for language in AppSettings.TitleLanguage.allCases {
            XCTAssertEqual(bare.displayTitle(language), "Principal")
        }
    }

    func testEachLanguagePicksItsTitle() {
        XCTAssertEqual(frieren.displayTitle(.english), "Frieren: Beyond Journey's End")
        XCTAssertEqual(frieren.displayTitle(.spanish), "Frieren y el viaje al más allá")
        XCTAssertEqual(frieren.displayTitle(.romaji), "Sousou no Frieren")
    }

    func testAutomaticFollowsTheDeviceLanguage() {
        XCTAssertEqual(frieren.displayTitle(.auto, systemLanguages: ["en-US"]), "Frieren: Beyond Journey's End")
        XCTAssertEqual(frieren.displayTitle(.auto, systemLanguages: ["es-CO", "en-US"]), "Frieren y el viaje al más allá")
        XCTAssertEqual(frieren.displayTitle(.auto, systemLanguages: ["en-US", "es-CO"]), "Frieren: Beyond Journey's End")
        // A language with no title of its own falls back to English.
        XCTAssertEqual(frieren.displayTitle(.auto, systemLanguages: ["fr-FR"]), "Frieren: Beyond Journey's End")
        // Spanish device: Spain's title before the Latin American one, as before.
        let both = Manga(id: "m", sourceID: "mangadex", title: "T", altTitles: ["es-la": "LA", "es": "ES"])
        XCTAssertEqual(both.displayTitle(.auto, systemLanguages: ["es-MX"]), "ES")
    }

    func testMissingLanguageFallsBackToTheNextOneAndThenToTheMainTitle() {
        let onlyEnglish = Manga(id: "m", sourceID: "mangadex", title: "Romaji", altTitles: ["en": "English"])
        XCTAssertEqual(onlyEnglish.displayTitle(.auto, systemLanguages: ["es-CO"]), "English")   // no Spanish, uses English
        XCTAssertEqual(onlyEnglish.displayTitle(.spanish), "Romaji")    // spanish doesn't fall back to English

        let none = Manga(id: "m", sourceID: "mangadex", title: "Romaji", altTitles: [:])
        XCTAssertEqual(none.displayTitle(.english), "Romaji")
    }

    func testLatinAmericanSpanishIsAcceptedForSpanish() {
        let manga = Manga(id: "m", sourceID: "mangadex", title: "T", altTitles: ["es-la": "Título LA"])
        XCTAssertEqual(manga.displayTitle(.spanish), "Título LA")
    }

    func testOldSavedMangaWithoutTheFieldStillDecodes() throws {
        let json = #"{ "id": "m1", "sourceID": "mangadex", "title": "Viejo" }"#
        let manga = try JSONDecoder().decode(Manga.self, from: Data(json.utf8))
        XCTAssertNil(manga.altTitles)
        XCTAssertEqual(manga.displayTitle(.english), "Viejo")
    }

    // MARK: - MangaDex

    private let listWithAlts = #"""
    { "data": [
      { "id": "m1", "attributes": {
          "title": { "en": "Sousou no Frieren" },
          "altTitles": [ { "es": "Frieren y el viaje al más allá" },
                         { "en": "Frieren: Beyond Journey's End" },
                         { "en": "Another alias" } ],
          "description": {}, "status": "ongoing" }, "relationships": [] },
      { "id": "m2", "attributes": {
          "title": { "es": "Hola" }, "description": {}, "status": "ongoing" }, "relationships": [] }
    ] }
    """#

    func testMangaDexKeepsAlternativeTitles() async throws {
        let source = MangaDexSource(client: MockClient.returning(listWithAlts))

        let results = try await source.popular(page: 1)

        XCTAssertEqual(results[0].title, "Sousou no Frieren")
        XCTAssertEqual(results[0].altTitles?["en"], "Frieren: Beyond Journey's End")
        XCTAssertEqual(results[0].altTitles?["es"], "Frieren y el viaje al más allá")
        // No altTitles in the response: it stays empty (not nil), so it isn't requested again.
        XCTAssertEqual(results[1].title, "Hola")
        XCTAssertEqual(results[1].altTitles, ["es": "Hola"])
    }

    func testMainTitleKeyDoesNotOverrideAnAlternativeInTheSameLanguage() async throws {
        let source = MangaDexSource(client: MockClient.returning(listWithAlts))
        let first = try await source.popular(page: 1).first
        // The main title's "en" key is the romanization; the alternative title wins.
        XCTAssertEqual(first?.altTitles?["en"], "Frieren: Beyond Journey's End")
    }

    func testDetailsRequestsTheIdsAndKeepsEveryContentRating() async throws {
        let seen = CallLog()
        let body = listWithAlts
        let client = MockClient { request in
            let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let ids = items.filter { $0.name == "ids[]" }.compactMap(\.value)
            let ratings = items.filter { $0.name == "contentRating[]" }.count
            seen.add(ids == ["m1", "m2"] && ratings == 4 ? 1 : 0)
            return (Data(body.utf8), 200)
        }
        let source = MangaDexSource(client: client)
        let saved = [
            Manga(id: "m1", sourceID: "mangadex", title: "a"),
            Manga(id: "m2", sourceID: "mangadex", title: "b"),
            Manga(id: "x", sourceID: "other", title: "c"),   // from another source: ignored
        ]

        let updated = try await source.details(for: saved)

        XCTAssertEqual(seen.values, [1])
        XCTAssertEqual(updated.map(\.id), ["m1", "m2"])
        XCTAssertNotNil(updated[0].altTitles)
    }

    func testDetailsSplitsLongListsIntoChunks() async throws {
        let calls = CallLog()
        let client = MockClient { _ in
            calls.add(1)
            return (Data(#"{ "data": [] }"#.utf8), 200)
        }
        let many = (0..<120).map { Manga(id: "m\($0)", sourceID: "mangadex", title: "t") }

        _ = try await MangaDexSource(client: client).details(for: many)

        XCTAssertEqual(calls.values.count, 3)   // 50 + 50 + 20
    }

    // MARK: - Biblioteca

    func testUpdateMetadataKeepsReadingProgress() async {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("lib-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let store = LibraryStore(fileURL: file)
        let old = Manga(id: "m1", sourceID: "mangadex", title: "Viejo")
        await store.add(old)
        await store.markRead(Chapter(id: "c1", mangaID: "m1"), in: old)

        var fresh = old
        fresh.altTitles = ["en": "New"]
        await store.updateMetadata(fresh)

        let entry = await store.entry(for: old)
        XCTAssertEqual(entry?.manga.altTitles?["en"], "New")
        XCTAssertEqual(entry?.readChapterIDs, ["c1"])
    }

    func testUpdateMetadataIgnoresMangaNotInLibrary() async {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("lib-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let store = LibraryStore(fileURL: file)

        await store.updateMetadata(Manga(id: "zzz", sourceID: "mangadex", title: "x"))

        let all = await store.all()
        XCTAssertTrue(all.isEmpty)
    }
}
