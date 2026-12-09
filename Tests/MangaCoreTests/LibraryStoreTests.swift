import XCTest
@testable import MangaCore

final class LibraryStoreTests: XCTestCase {
    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("library-\(UUID().uuidString).json")
    }

    func testAddRemoveAndPersistence() async {
        let file = temporaryFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let manga = Manga(id: "m1", sourceID: "mangadex", title: "Test")
        let chapter = Chapter(id: "ch1", mangaID: "m1", number: 1)

        let store = LibraryStore(fileURL: file)
        await store.add(manga)
        await store.markRead(chapter, in: manga)

        // Un store nuevo sobre el mismo archivo debe recuperar los datos.
        let reloaded = LibraryStore(fileURL: file)
        let entries = await reloaded.all()
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries[0].manga.title, "Test")
        XCTAssertTrue(entries[0].readChapterIDs.contains("ch1"))
        XCTAssertEqual(entries[0].lastReadChapterID, "ch1")

        await reloaded.remove(manga)
        let isStillThere = await reloaded.contains(manga)
        XCTAssertFalse(isStillThere)
    }

    func testAddingTwiceKeepsProgress() async {
        let file = temporaryFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let manga = Manga(id: "m1", sourceID: "mangadex", title: "Test")
        let chapter = Chapter(id: "ch1", mangaID: "m1")

        let store = LibraryStore(fileURL: file)
        await store.add(manga)
        await store.markRead(chapter, in: manga)
        await store.add(manga)

        let entry = await store.entry(for: manga)
        XCTAssertEqual(entry?.readChapterIDs, ["ch1"])
    }

    func testMarkReadIgnoresMangaNotInLibrary() async {
        let file = temporaryFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let store = LibraryStore(fileURL: file)

        await store.markRead(
            Chapter(id: "ch1", mangaID: "x"),
            in: Manga(id: "x", sourceID: "mangadex", title: "No guardado")
        )

        let entries = await store.all()
        XCTAssertTrue(entries.isEmpty)
    }
}
