import XCTest
@testable import MangaCore

final class CoverStoreTests: XCTestCase {
    private let manga = Manga(
        id: "m1",
        sourceID: "mangadex",
        title: "Test",
        coverURL: URL(string: "https://uploads.example.org/covers/m1/cover.jpg.256.jpg")
    )

    private func makeRoot() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("covers-\(UUID().uuidString)", isDirectory: true)
    }

    func testCacheSavesCoverAndLocalURLFindsIt() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = CoverStore(root: root, client: MockClient { _ in (Data("cover-bytes".utf8), 200) })

        XCTAssertNil(store.localURL(for: manga))

        let saved = await store.cache(manga)
        let url = try XCTUnwrap(saved)
        XCTAssertEqual(store.localURL(for: manga), url)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "cover-bytes")
        XCTAssertEqual(url.pathExtension, "jpg")
    }

    func testSecondCacheDoesNotUseTheNetwork() async {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let log = CallLog()
        let store = CoverStore(root: root, client: MockClient { _ in
            log.add(1)
            return (Data("x".utf8), 200)
        })

        await store.cache(manga)
        await store.cache(manga)

        XCTAssertEqual(log.values.count, 1)
    }

    func testConcurrentCallsDownloadOnce() async {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let log = CallLog()
        let store = CoverStore(root: root, client: MockClient { _ in
            log.add(1)
            return (Data("x".utf8), 200)
        })
        let manga = self.manga

        async let first = store.cache(manga)
        async let second = store.cache(manga)
        let results = await [first, second]

        XCTAssertNotNil(results[0])
        XCTAssertEqual(results[0], results[1])
        XCTAssertEqual(log.values.count, 1)
    }

    func testBadStatusSavesNothing() async {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = CoverStore(root: root, client: MockClient { _ in (Data("nope".utf8), 404) })

        let saved = await store.cache(manga)

        XCTAssertNil(saved)
        XCTAssertNil(store.localURL(for: manga))
    }

    func testMangaWithoutCoverReturnsNil() async {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let log = CallLog()
        let store = CoverStore(root: root, client: MockClient { _ in
            log.add(1)
            return (Data("x".utf8), 200)
        })
        let bare = Manga(id: "m2", sourceID: "mangadex", title: "Sin portada")

        let saved = await store.cache(bare)

        XCTAssertNil(saved)
        XCTAssertNil(store.localURL(for: bare))
        XCTAssertTrue(log.values.isEmpty)
    }

    func testPruneKeepsOnlyListedMangas() async {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = CoverStore(root: root, client: MockClient { _ in (Data("x".utf8), 200) })
        let other = Manga(
            id: "m2",
            sourceID: "mangadex",
            title: "Otro",
            coverURL: URL(string: "https://uploads.example.org/covers/m2/cover.png")
        )
        await store.cache(manga)
        await store.cache(other)

        await store.prune(keeping: [other])

        XCTAssertNil(store.localURL(for: manga))
        XCTAssertNotNil(store.localURL(for: other))
    }

    func testTotalSizeCountsSavedCovers() async {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = CoverStore(root: root, client: MockClient { _ in (Data(repeating: 7, count: 100), 200) })

        let empty = await store.totalSizeBytes()
        XCTAssertEqual(empty, 0)

        await store.cache(manga)
        let size = await store.totalSizeBytes()
        XCTAssertEqual(size, 100)
    }

    func testUnsafeIDsStayInsideTheFolder() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = CoverStore(root: root, client: MockClient { _ in (Data("x".utf8), 200) })
        let sneaky = Manga(
            id: "../../etc/passwd",
            sourceID: "mangadex",
            title: "x",
            coverURL: URL(string: "https://uploads.example.org/c.jpg")
        )

        let saved = await store.cache(sneaky)
        let url = try XCTUnwrap(saved)

        XCTAssertEqual(url.deletingLastPathComponent().standardizedFileURL.path, root.standardizedFileURL.path)
    }
}
