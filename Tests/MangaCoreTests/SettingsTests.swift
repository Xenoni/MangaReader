import XCTest
@testable import MangaCore

final class SettingsTests: XCTestCase {
    private func tempFile() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("settings-\(UUID().uuidString).json")
    }

    func testDefaults() {
        let settings = AppSettings()
        XCTAssertEqual(settings.selectedSourceID, "mangadex")
        XCTAssertEqual(settings.chapterLanguages, ["es-la", "es", "en"])
        XCTAssertEqual(settings.titleLanguage, .auto)
        XCTAssertFalse(settings.useDataSaver)
        XCTAssertEqual(settings.parallelChapters, 2)
    }

    func testSaveAndLoadRoundTrip() {
        let file = tempFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let store = SettingsStore(fileURL: file)
        let custom = AppSettings(
            chapterLanguages: ["en"],
            titleLanguage: .romaji,
            useDataSaver: true,
            parallelChapters: 3
        )

        store.save(custom)

        XCTAssertEqual(store.load(), custom)
    }

    func testMissingFileGivesDefaults() {
        XCTAssertEqual(SettingsStore(fileURL: tempFile()).load(), AppSettings())
    }

    func testCorruptFileGivesDefaults() throws {
        let file = tempFile()
        defer { try? FileManager.default.removeItem(at: file) }
        try Data("esto no es json".utf8).write(to: file)

        XCTAssertEqual(SettingsStore(fileURL: file).load(), AppSettings())
    }

    func testOldFileWithMissingKeysKeepsWhatItHas() throws {
        let file = tempFile()
        defer { try? FileManager.default.removeItem(at: file) }
        try Data(#"{ "useDataSaver": true }"#.utf8).write(to: file)

        let loaded = SettingsStore(fileURL: file).load()

        XCTAssertTrue(loaded.useDataSaver)
        XCTAssertEqual(loaded.chapterLanguages, ["es-la", "es", "en"])
        XCTAssertEqual(loaded.parallelChapters, 2)
    }

    func testSanitizedClampsValues() {
        XCTAssertEqual(AppSettings(parallelChapters: 99).sanitized().parallelChapters, 4)
        XCTAssertEqual(AppSettings(parallelChapters: 0).sanitized().parallelChapters, 1)
        XCTAssertEqual(
            AppSettings(chapterLanguages: []).sanitized().chapterLanguages,
            ["es-la", "es", "en"]
        )
    }

    func testOutOfRangeValuesInFileAreClamped() throws {
        let file = tempFile()
        defer { try? FileManager.default.removeItem(at: file) }
        try Data(#"{ "parallelChapters": 50, "chapterLanguages": [] }"#.utf8).write(to: file)

        let loaded = SettingsStore(fileURL: file).load()

        XCTAssertEqual(loaded.parallelChapters, 4)
        XCTAssertFalse(loaded.chapterLanguages.isEmpty)
    }

    // MARK: - Efecto en MangaDex

    func testDisabledSourcesSurviveSavingAndDefaultToNone() throws {
        XCTAssertEqual(AppSettings().disabledSourceIDs, [])
        XCTAssertTrue(AppSettings().isSourceEnabled("ejemplo-cabeceras"))

        let file = tempFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let store = SettingsStore(fileURL: file)
        store.save(AppSettings(disabledSourceIDs: ["ejemplo-cabeceras"]))

        let loaded = store.load()
        XCTAssertEqual(loaded.disabledSourceIDs, ["ejemplo-cabeceras"])
        XCTAssertFalse(loaded.isSourceEnabled("ejemplo-cabeceras"))
        XCTAssertTrue(loaded.isSourceEnabled("mangadex"))
    }

    func testOldFileWithoutDisabledSourcesKeepsEverythingEnabled() throws {
        let file = tempFile()
        defer { try? FileManager.default.removeItem(at: file) }
        try Data(#"{ "selectedSourceID": "ejemplo-html" }"#.utf8).write(to: file)

        let loaded = SettingsStore(fileURL: file).load()

        XCTAssertEqual(loaded.selectedSourceID, "ejemplo-html")
        XCTAssertEqual(loaded.disabledSourceIDs, [])
    }

    func testBrowsingDoesNotFilterByLanguage() async throws {
        let seen = CallLog()
        let client = MockClient { request in
            let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
            seen.add(items.contains { $0.name == "availableTranslatedLanguage[]" } ? 1 : 0)
            return (Data(#"{ "data": [] }"#.utf8), 200)
        }
        let registry = SourceRegistry.make(settings: AppSettings(), client: client)

        _ = try await registry.defaultSource.popular(page: 1)
        _ = try await registry.defaultSource.search(query: "x", page: 1)

        XCTAssertEqual(seen.values, [0, 0])
    }

    func testChapterLanguagePerMangaSurvivesSaving() {
        let file = tempFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let store = SettingsStore(fileURL: file)
        var settings = AppSettings()
        settings.mangaChapterLanguages[AppSettings.languageKey(sourceID: "mangadex", mangaID: "m1")] = "pt-br"

        store.save(settings)

        XCTAssertEqual(store.load().mangaChapterLanguages, ["mangadex/m1": "pt-br"])
    }

    func testOldFileWithoutPerMangaLanguagesStillLoads() throws {
        let file = tempFile()
        defer { try? FileManager.default.removeItem(at: file) }
        try Data(#"{ "titleLanguage": "english", "chapterLanguages": ["en"] }"#.utf8).write(to: file)

        let loaded = SettingsStore(fileURL: file).load()

        XCTAssertTrue(loaded.mangaChapterLanguages.isEmpty)
        XCTAssertEqual(loaded.chapterLanguages, ["en"])
    }

    func testDataSaverSettingReachesThePageURLs() async throws {
        let registry = SourceRegistry.make(
            settings: AppSettings(useDataSaver: true),
            client: MockClient.returning(Fixtures.atHome)
        )
        let pages = try await registry.defaultSource.pages(for: Chapter(id: "c1", mangaID: "m1"))
        XCTAssertTrue(pages.first?.url.absoluteString.contains("/data-saver/") == true)
    }

    func testSourceOrDefaultFallsBack() {
        let registry = SourceRegistry.make(settings: AppSettings())
        XCTAssertEqual(registry.sourceOrDefault(id: "ya-no-existe").id, "mangadex")
    }
}
