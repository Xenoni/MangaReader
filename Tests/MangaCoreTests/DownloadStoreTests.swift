import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import MangaCore

/// Contador seguro entre hilos para comprobar cuántas veces se llama a algo.
final class CallLog: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Int] = []

    func add(_ value: Int) {
        lock.lock()
        storage.append(value)
        lock.unlock()
    }

    var values: [Int] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

final class DownloadStoreTests: XCTestCase {
    private let manga = Manga(id: "m1", sourceID: "mangadex", title: "Test")
    private let chapter = Chapter(id: "ch1", mangaID: "m1", number: 1, title: "Inicio")

    private func makeRoot() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("dl-\(UUID().uuidString)", isDirectory: true)
    }

    private func pages(_ count: Int) -> [Page] {
        (0..<count).map { index in
            Page(index: index, url: URL(string: "https://cdn.example.org/data/abc/\(index + 1).png")!)
        }
    }

    private var echoClient: MockClient {
        MockClient { request in
            (Data("img-\(request.url?.lastPathComponent ?? "")".utf8), 200)
        }
    }

    func testDownloadStoresPagesOnDisk() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = DownloadStore(root: root, client: echoClient)

        try await store.download(chapter: chapter, manga: manga, pages: pages(3))

        let isDownloaded = await store.isDownloaded(chapter, of: manga)
        XCTAssertTrue(isDownloaded)

        let local = await store.localPages(for: chapter, of: manga)
        XCTAssertEqual(local?.count, 3)

        let first = try XCTUnwrap(local?.first)
        XCTAssertTrue(first.url.isFileURL)
        XCTAssertEqual(first.url.lastPathComponent, "0001.png")
        let text = try String(contentsOf: first.url, encoding: .utf8)
        XCTAssertEqual(text, "img-1.png")

        let total = await store.totalSizeBytes()
        XCTAssertGreaterThan(total, 0)
    }

    func testFailedDownloadLeavesNothingBehind() async {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let client = MockClient { request in
            if request.url?.lastPathComponent == "2.png" { return (Data(), 500) }
            return (Data("ok".utf8), 200)
        }
        let store = DownloadStore(root: root, client: client)

        do {
            try await store.download(chapter: chapter, manga: manga, pages: pages(3))
            XCTFail("Debía lanzar error")
        } catch {
            XCTAssertEqual(error as? SourceError, .badStatus(500))
        }

        let isDownloaded = await store.isDownloaded(chapter, of: manga)
        XCTAssertFalse(isDownloaded)
        let items = await store.all()
        XCTAssertTrue(items.isEmpty)
        // Ni siquiera debe quedar la carpeta temporal.
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        XCTAssertTrue(leftovers.isEmpty, "Quedaron archivos: \(leftovers)")
    }

    func testDownloadsSurviveRestart() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = DownloadStore(root: root, client: echoClient)
        try await first.download(chapter: chapter, manga: manga, pages: pages(2))

        // Una instancia nueva (como al reabrir la app) sin red debe ver el capítulo.
        let offline = MockClient { _ in throw SourceError.invalidURL }
        let second = DownloadStore(root: root, client: offline)

        let items = await second.all()
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.manga.title, "Test")
        XCTAssertEqual(items.first?.chapter.id, "ch1")
        let local = await second.localPages(for: chapter, of: manga)
        XCTAssertEqual(local?.count, 2)
    }

    func testDeleteRemovesFilesAndIndex() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = DownloadStore(root: root, client: echoClient)
        try await store.download(chapter: chapter, manga: manga, pages: pages(2))

        await store.delete(chapter, of: manga)

        let isDownloaded = await store.isDownloaded(chapter, of: manga)
        XCTAssertFalse(isDownloaded)
        let local = await store.localPages(for: chapter, of: manga)
        XCTAssertNil(local)
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        XCTAssertTrue(leftovers.isEmpty, "Quedaron archivos: \(leftovers)")
    }

    func testDeleteAll() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = DownloadStore(root: root, client: echoClient)
        let other = Chapter(id: "ch2", mangaID: "m1", number: 2)
        try await store.download(chapter: chapter, manga: manga, pages: pages(1))
        try await store.download(chapter: other, manga: manga, pages: pages(1))
        let before = await store.all()
        XCTAssertEqual(before.count, 2)

        await store.deleteAll()

        let after = await store.all()
        XCTAssertTrue(after.isEmpty)
        let total = await store.totalSizeBytes()
        XCTAssertEqual(total, 0)
    }

    func testProgressIsReportedPerPage() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = DownloadStore(root: root, client: echoClient, maxConcurrent: 3)
        let log = CallLog()

        try await store.download(chapter: chapter, manga: manga, pages: pages(5)) { done, _ in
            log.add(done)
        }

        XCTAssertEqual(log.values, [1, 2, 3, 4, 5])
    }

    func testDownloadingTwiceDoesNotHitTheNetworkAgain() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let calls = CallLog()
        let client = MockClient { _ in
            calls.add(1)
            return (Data("ok".utf8), 200)
        }
        let store = DownloadStore(root: root, client: client)

        try await store.download(chapter: chapter, manga: manga, pages: pages(3))
        try await store.download(chapter: chapter, manga: manga, pages: pages(3))

        XCTAssertEqual(calls.values.count, 3)
    }

    func testEmptyPageListThrows() async {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = DownloadStore(root: root, client: echoClient)

        do {
            try await store.download(chapter: chapter, manga: manga, pages: [])
            XCTFail("Debía lanzar error")
        } catch {
            XCTAssertEqual(error as? SourceError, .notFound)
        }
    }

    func testNeverMoreThanTheLimitInFlightAndAllPagesArrive() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let gauge = Gauge()
        let client = SlowClient(gauge: gauge)
        let store = DownloadStore(root: root, client: client, maxConcurrent: 2)

        try await store.download(chapter: chapter, manga: manga, pages: pages(7))

        let local = await store.localPages(for: chapter, of: manga)
        XCTAssertEqual(local?.count, 7)
        XCTAssertLessThanOrEqual(gauge.peak, 2)
        XCTAssertEqual(gauge.peak, 2)   // y sí llegó a usar las dos
    }

    func testTemporaryErrorsAreRetried() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let calls = CallLog()
        let client = MockClient { _ in
            calls.add(1)
            // Falla las dos primeras veces y a la tercera responde bien.
            return calls.values.count < 3 ? (Data(), 503) : (Data("ok".utf8), 200)
        }
        let store = DownloadStore(root: root, client: client, maxConcurrent: 1, retryDelay: 0)

        try await store.download(chapter: chapter, manga: manga, pages: pages(1))

        XCTAssertEqual(calls.values.count, 3)
        let isDownloaded = await store.isDownloaded(chapter, of: manga)
        XCTAssertTrue(isDownloaded)
    }

    func testPermanentErrorsAreNotRetried() async {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let calls = CallLog()
        let client = MockClient { _ in
            calls.add(1)
            return (Data(), 404)
        }
        let store = DownloadStore(root: root, client: client, maxConcurrent: 1, retryDelay: 0)

        do {
            try await store.download(chapter: chapter, manga: manga, pages: pages(1))
            XCTFail("Debía lanzar error")
        } catch {
            XCTAssertEqual(error as? SourceError, .badStatus(404))
        }
        XCTAssertEqual(calls.values.count, 1)
    }

    func testTwoMangasWithTheSameChapterIDKeepSeparateDownloads() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = DownloadStore(root: root, client: echoClient)
        let other = Manga(id: "m2", sourceID: "mangadex", title: "Otro")
        // Con los ids nuevos de las fuentes importadas el capítulo lleva el manga delante.
        let mine = Chapter(id: "m1::c3", mangaID: "m1", number: 3)
        let theirs = Chapter(id: "m2::c3", mangaID: "m2", number: 3)

        try await store.download(chapter: mine, manga: manga, pages: pages(2))

        let hasMine = await store.isDownloaded(mine, of: manga)
        let hasTheirs = await store.isDownloaded(theirs, of: other)
        XCTAssertTrue(hasMine)
        XCTAssertFalse(hasTheirs)
    }
}

/// Cuenta cuántas peticiones hay a la vez y cuál fue el máximo.
final class Gauge: @unchecked Sendable {
    private let lock = NSLock()
    private var current = 0
    private var highest = 0

    func enter() {
        lock.lock()
        current += 1
        highest = max(highest, current)
        lock.unlock()
    }

    func leave() {
        lock.lock()
        current -= 1
        lock.unlock()
    }

    var peak: Int {
        lock.lock()
        defer { lock.unlock() }
        return highest
    }
}

/// Cliente que tarda un poco en responder, para poder medir cuántas peticiones hay a la vez.
struct SlowClient: HTTPClient {
    let gauge: Gauge

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        gauge.enter()
        defer { gauge.leave() }
        try await Task.sleep(nanoseconds: 30_000_000)
        let url = request.url ?? URL(string: "https://example.org")!
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
        return (Data("img-\(url.lastPathComponent)".utf8), response)
    }
}
