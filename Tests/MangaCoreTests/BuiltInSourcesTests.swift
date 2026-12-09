import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import MangaCore

final class BuiltInSourcesTests: XCTestCase {
    private func example(_ name: String) throws -> Data {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard let data = try? Data(contentsOf: root.appendingPathComponent("docs/\(name)")) else {
            throw XCTSkip("No se encontró docs/\(name)")
        }
        return data
    }

    private func makeDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("builtin-\(UUID().uuidString)", isDirectory: true)
    }

    /// Fuentes incluidas de prueba: la app pública no trae ninguna, pero el mecanismo se mantiene.
    private func included() throws -> [SourceDefinition] {
        [
            try SourceDefinition.decode(try example("ejemplo-html.json")),
            try SourceDefinition.decode(try example("ejemplo-html-cabeceras.json")),
        ]
    }

    func testThePublicAppOnlyIncludesMangaDex() {
        XCTAssertEqual(BuiltInSources.definitions, [])
        XCTAssertEqual(BuiltInSources.ids, ["mangadex"])
        XCTAssertEqual(SourceRegistry.make(settings: AppSettings()).sources.map { $0.id }, ["mangadex"])
    }

    func testEveryExampleFileIsAValidSource() throws {
        let names = try FileManager.default.contentsOfDirectory(
            atPath: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("docs").path
        ).filter { $0.hasPrefix("ejemplo-") && $0.hasSuffix(".json") }
        XCTAssertEqual(names.count, 5)
        for name in names {
            let definition = try SourceDefinition.decode(try example(name))
            // Los ejemplos de terceros no van en el repositorio: solo MangaDex y dominios de ejemplo.
            let host = URL(string: definition.baseURL)?.host ?? ""
            XCTAssertTrue(host.hasSuffix("example.org") || host == "api.mangadex.org", "\(name): \(host)")
        }
    }

    func testRegistryHasMangaDexThenTheIncludedThenTheImported() throws {
        var custom = try included()[0]
        custom.id = "otra"
        custom.name = "Otra"

        let registry = SourceRegistry.make(settings: AppSettings(), custom: [custom], builtIn: try included())

        XCTAssertEqual(registry.sources.map { $0.id }, ["mangadex", "ejemplo-html", "ejemplo-cabeceras", "otra"])
        XCTAssertTrue(registry.source(id: "ejemplo-cabeceras") is HTMLSource)
    }

    func testAnImportedSourceCannotReplaceAnIncludedOne() throws {
        var impostor = try included()[1]
        impostor.name = "Otra cosa"

        let registry = SourceRegistry.make(settings: AppSettings(), custom: [impostor], builtIn: try included())

        XCTAssertEqual(registry.source(id: "ejemplo-cabeceras")?.name, "Ejemplo con cabeceras")
        XCTAssertEqual(registry.sources.count, 3)
    }

    func testDisabledSourcesAreHiddenFromBrowsingButStillResolvable() throws {
        let registry = SourceRegistry.make(settings: AppSettings(), builtIn: try included())

        let enabled = registry.enabledSources(disabled: ["ejemplo-cabeceras", "no-existe"])

        XCTAssertEqual(enabled.map { $0.id }, ["mangadex", "ejemplo-html"])
        XCTAssertNotNil(registry.source(id: "ejemplo-cabeceras"))   // para abrir lo que ya tenías guardado
        XCTAssertTrue(registry.enabledSources(disabled: ["mangadex", "ejemplo-html", "ejemplo-cabeceras"]).isEmpty)
    }

    func testImportingMangaDexIsRejected() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SourceStore(directory: directory)
        var object = try JSONSerialization.jsonObject(with: try example("ejemplo-html.json")) as? [String: Any] ?? [:]
        object["id"] = "mangadex"

        XCTAssertThrowsError(try store.add(try JSONSerialization.data(withJSONObject: object))) { error in
            XCTAssertEqual(error as? SourceDefinitionError, .reservedID("mangadex"))
        }
        XCTAssertTrue(store.list().isEmpty)
    }

    /// Las fuentes que dejaron de venir incluidas se pueden importar con su mismo id, así que lo que
    /// guardaste de ellas (biblioteca, descargas) vuelve a abrirse.
    func testFormerlyIncludedSourcesCanBeImportedAgain() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SourceStore(directory: directory)

        let definition = try store.add(try example("ejemplo-html-cabeceras.json"))
        store.purgeBuiltIns()

        XCTAssertEqual(store.list().map(\.id), [definition.id])
    }
}
