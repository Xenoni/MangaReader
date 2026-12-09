import XCTest
@testable import MangaCore

final class ChapterLanguageTests: XCTestCase {
    func testKnownAndUnknownNames() {
        XCTAssertEqual(ChapterLanguage.name(for: "es-la"), "Español (Latinoamérica)")
        XCTAssertEqual(ChapterLanguage.name(for: "PT-BR"), "Português (Brasil)")
        XCTAssertFalse(ChapterLanguage.name(for: "xx-zz").isEmpty)
    }

    func testSortedPutsPreferredFirstAndRemovesDuplicates() {
        let sorted = ChapterLanguage.sorted(["ru", "en", "en", "fr", "es"])
        XCTAssertEqual(Array(sorted.prefix(2)), ["es", "en"])
        XCTAssertEqual(Set(sorted), ["ru", "en", "fr", "es"])
        XCTAssertEqual(sorted.count, 4)
    }

    func testPreferredCodesFollowTheSystemLanguageAndEndWithEnglish() {
        XCTAssertEqual(ChapterLanguage.preferredCodes(systemLanguages: ["es-CO", "en-US"]), ["es-la", "es", "en"])
        XCTAssertEqual(ChapterLanguage.preferredCodes(systemLanguages: ["pt-BR"]), ["pt-br", "pt", "en"])
        XCTAssertEqual(ChapterLanguage.preferredCodes(systemLanguages: ["fr_FR"]), ["fr", "en"])
        XCTAssertEqual(ChapterLanguage.preferredCodes(systemLanguages: []), ["en"])
    }

    func testDefaultChoice() {
        let preferred = ["es-la", "es", "en"]
        XCTAssertEqual(ChapterLanguage.defaultChoice(available: ["ru", "en", "es"], preferred: preferred), "es")
        XCTAssertEqual(ChapterLanguage.defaultChoice(available: ["ru", "en"], preferred: preferred), "en")
        // Solo existe en un idioma que no está entre los preferidos: se usa ese, no se queda vacío.
        XCTAssertEqual(ChapterLanguage.defaultChoice(available: ["ru", "fr"], preferred: preferred), "ru")
        XCTAssertNil(ChapterLanguage.defaultChoice(available: [], preferred: preferred))
    }

    func testSourcesWithoutLanguagesReturnEverything() async throws {
        let source = UnavailableSource(id: "x")
        let languages = try await source.availableLanguages(for: Manga(id: "m", sourceID: "x", title: "T"))
        XCTAssertEqual(languages, [])
    }
}
