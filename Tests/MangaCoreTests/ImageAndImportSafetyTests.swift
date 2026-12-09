import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import MangaCore

// MARK: - Tamaño de las imágenes

final class ImageLimitsTests: XCTestCase {
    private func size(_ width: Int, _ height: Int, _ target: ImageLimits.Target = ImageLimits.page) -> ImageLimits.Size? {
        ImageLimits.decodedSize(width: width, height: height, target: target)
    }

    func testOrdinaryPagesAreDecodedAsTheyAre() {
        XCTAssertEqual(size(1_200, 1_800), .init(width: 1_200, height: 1_800))
    }

    func testLongVerticalStripsKeepTheirWidth() {
        // Tira de webtoon típica: 720 × 30 000 = 21,6 MP, por debajo del límite.
        XCTAssertEqual(size(720, 30_000), .init(width: 720, height: 30_000))
    }

    func testWidePagesAreScaledToTheMaximumWidth() {
        XCTAssertEqual(size(4_096, 6_000), .init(width: 2_048, height: 3_000))
    }

    func testVeryTallImagesAreReducedUntilTheyFit() throws {
        let result = try XCTUnwrap(size(2_000, 90_000))
        XCTAssertLessThanOrEqual(result.width * result.height, ImageLimits.page.maxPixels)
        // Mantiene la proporción (con un margen por el redondeo).
        XCTAssertEqual(Double(result.height) / Double(result.width), 45, accuracy: 0.1)
    }

    func testCoversAreSmaller() throws {
        XCTAssertEqual(size(1_200, 1_800, ImageLimits.cover), .init(width: 800, height: 1_200))
        let tall = try XCTUnwrap(size(800, 20_000, ImageLimits.cover))
        XCTAssertLessThanOrEqual(tall.width * tall.height, ImageLimits.cover.maxPixels)
    }

    func testDecompressionBombsAreRejected() {
        XCTAssertNil(size(30_000, 30_000))          // 900 MP
        XCTAssertNil(size(1, 100_001))              // lado demasiado largo
        XCTAssertNil(size(Int.max, Int.max))        // desbordaría al multiplicar
        XCTAssertNil(size(0, 100))
        XCTAssertNil(size(100, -1))
    }

    func testTheLimitsAreReachableButNotExceeded() throws {
        let edge = try XCTUnwrap(size(10_000, 20_000))  // exactamente 200 MP
        XCTAssertLessThanOrEqual(edge.width * edge.height, ImageLimits.page.maxPixels)
        XCTAssertNil(size(10_001, 20_000))
    }
}

// MARK: - Sin cookies

final class CookielessSessionTests: XCTestCase {
    func testTheConfigurationNeitherStoresNorSendsCookies() {
        let configuration = URLSessionConfiguration.cookieless()
        XCTAssertNil(configuration.httpCookieStorage)
        XCTAssertFalse(configuration.httpShouldSetCookies)
        XCTAssertEqual(configuration.httpCookieAcceptPolicy, .never)
    }

    func testEverySessionOfTheAppIsCookieless() {
        XCTAssertNil(URLSession.cookieless.configuration.httpCookieStorage)
        XCTAssertFalse(URLSession.cookieless.configuration.httpShouldSetCookies)
    }
}

// MARK: - Confirmación al reemplazar una fuente

final class SourceImportTests: XCTestCase {
    private var directory: URL!

    override func setUp() {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("import-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    private func source(
        id: String = "demo",
        name: String = "Demo",
        baseURL: String = "https://api.demo.org",
        pagesURL: String = "/chapters/{id}/pages",
        version: Int? = nil
    ) -> Data {
        var object: [String: Any] = [
            "id": id,
            "name": name,
            "baseURL": baseURL,
            "popular": ["url": "/popular?page={page}", "list": "items", "id": "id", "title": "name"],
            "chapters": ["url": "/manga/{id}/chapters", "list": "chapters", "id": "id"],
            "pages": ["url": pagesURL, "list": "images"],
        ]
        if let version { object["version"] = version }
        return (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
    }

    func testANewSourceNeedsNoConfirmationAndPreparingSavesNothing() throws {
        let store = SourceStore(directory: directory)

        let pending = try store.prepare(source())

        XCTAssertFalse(pending.needsConfirmation)
        XCTAssertNil(pending.replacing)
        XCTAssertTrue(store.list().isEmpty)

        try store.save(pending)
        XCTAssertEqual(store.list().map(\.id), ["demo"])
    }

    func testTheSameIDAsksForConfirmation() throws {
        let store = SourceStore(directory: directory)
        try store.add(source(name: "Demo", version: 1))

        let pending = try store.prepare(source(name: "Demo nueva", version: 2))

        XCTAssertTrue(pending.needsConfirmation)
        XCTAssertEqual(pending.replacing?.name, "Demo")
        XCTAssertFalse(pending.addsHosts)
        XCTAssertTrue(pending.replacementSummary.contains("«Demo»"))
        XCTAssertTrue(pending.replacementSummary.contains("«Demo nueva»"))
        XCTAssertTrue(pending.replacementSummary.contains("Versión: 1 → 2."))
        XCTAssertTrue(pending.replacementSummary.contains("Servidores: api.demo.org"))
        XCTAssertEqual(store.list().first?.name, "Demo")   // sin confirmar, no cambia nada
    }

    func testANewServerIsHighlighted() throws {
        let store = SourceStore(directory: directory)
        try store.add(source())

        let pending = try store.prepare(source(pagesURL: "https://otro-servidor.example/{id}"))

        XCTAssertTrue(pending.addsHosts)
        XCTAssertEqual(pending.hosts, ["api.demo.org", "otro-servidor.example"])
        XCTAssertTrue(pending.replacementSummary.contains("⚠️ Cambian los servidores."))
        XCTAssertTrue(pending.replacementSummary.contains("Antes: api.demo.org"))
        XCTAssertTrue(pending.replacementSummary.contains("Ahora: api.demo.org, otro-servidor.example"))
    }

    func testConfirmingReplacesTheSource() throws {
        let store = SourceStore(directory: directory)
        try store.add(source(name: "Demo"))

        try store.save(try store.prepare(source(name: "Demo nueva")))

        XCTAssertEqual(store.list().map(\.name), ["Demo nueva"])
    }

    func testMangaDexCannotBeImportedOver() {
        let store = SourceStore(directory: directory)
        XCTAssertThrowsError(try store.prepare(source(id: "mangadex"))) { error in
            XCTAssertEqual(error as? SourceDefinitionError, .reservedID("mangadex"))
        }
    }

    func testOnlyAbsoluteHTTPSHostsCount() {
        XCTAssertEqual(SourceDefinition.host(of: "https://API.Demo.org/x?y=1"), "api.demo.org")
        XCTAssertEqual(SourceDefinition.host(of: "https://cdn.demo.org"), "cdn.demo.org")
        XCTAssertEqual(SourceDefinition.host(of: "https://demo.org:8443/x"), "demo.org")
        XCTAssertNil(SourceDefinition.host(of: "/relativa/{id}"))
        XCTAssertNil(SourceDefinition.host(of: "https://{sub}.demo.org/x"))
        XCTAssertNil(SourceDefinition.host(of: "http://inseguro.org"))
    }
}
