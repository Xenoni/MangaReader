import XCTest
@testable import MangaCore

final class ModelsTests: XCTestCase {
    func testChapterDisplayName() {
        XCTAssertEqual(Chapter(id: "a", mangaID: "m", number: 12, title: "Final").displayName, "Cap. 12 – Final")
        XCTAssertEqual(Chapter(id: "a", mangaID: "m", number: 1.5).displayName, "Cap. 1.5")
        XCTAssertEqual(Chapter(id: "a", mangaID: "m", title: "Extra").displayName, "Extra")
        XCTAssertEqual(Chapter(id: "a", mangaID: "m").displayName, "Capítulo")
    }

    func testMangaIsCodable() throws {
        let manga = Manga(
            id: "m1",
            sourceID: "mangadex",
            title: "Test",
            coverURL: URL(string: "https://example.org/c.jpg")
        )
        let data = try JSONEncoder().encode(manga)
        let decoded = try JSONDecoder().decode(Manga.self, from: data)
        XCTAssertEqual(decoded, manga)
    }
}
