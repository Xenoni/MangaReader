import Foundation

/// Preferencias de la app. Se guardan en un archivo JSON (ver `SettingsStore`).
public struct AppSettings: Codable, Equatable, Sendable {
    /// Idioma preferido para los títulos de los mangas.
    public enum TitleLanguage: String, Codable, CaseIterable, Sendable {
        case auto, spanish, english, romaji

        /// Códigos de idioma de los títulos alternativos, por orden de preferencia.
        /// `romaji` no busca nada: se queda con el título principal de la fuente.
        public var codes: [String] {
            switch self {
            case .auto: return ["es", "es-la", "en"]
            case .spanish: return ["es", "es-la"]
            case .english: return ["en"]
            case .romaji: return []
            }
        }
    }

    /// Idiomas de capítulo que se pueden elegir: (código de MangaDex, nombre).
    public static let availableChapterLanguages: [(code: String, name: String)] = [
        ("es-la", "Español (Latinoamérica)"),
        ("es", "Español (España)"),
        ("en", "English"),
        ("pt-br", "Português (Brasil)"),
        ("fr", "Français"),
        ("it", "Italiano"),
        ("de", "Deutsch"),
        ("ru", "Русский"),
        ("id", "Bahasa Indonesia"),
    ]

    public static let maxParallelChaptersRange = 1...4

    /// Fuente que se usa al abrir Buscar.
    public var selectedSourceID: String
    /// Idiomas de capítulo de la versión anterior (ya no hay ajuste global; se conserva para no romper
    /// archivos guardados). El idioma ahora se elige dentro de cada manga: ver `mangaChapterLanguages`.
    public var chapterLanguages: [String]
    public var titleLanguage: TitleLanguage
    /// true = imágenes comprimidas (menos datos y menos espacio al descargar).
    public var useDataSaver: Bool
    /// Cuántos capítulos se descargan a la vez.
    public var parallelChapters: Int
    /// Fuentes que desactivaste en Ajustes: no aparecen en Buscar, pero lo que guardaste de ellas
    /// (biblioteca, descargas) sigue funcionando. Las fuentes nuevas empiezan activas.
    public var disabledSourceIDs: [String]
    /// Idioma de capítulos elegido en cada manga. Clave: ver `languageKey(sourceID:mangaID:)`.
    public var mangaChapterLanguages: [String: String]

    public static func languageKey(sourceID: String, mangaID: String) -> String {
        "\(sourceID)/\(mangaID)"
    }

    public init(
        selectedSourceID: String = "mangadex",
        chapterLanguages: [String] = ["es-la", "es", "en"],
        titleLanguage: TitleLanguage = .auto,
        useDataSaver: Bool = false,
        parallelChapters: Int = 2,
        mangaChapterLanguages: [String: String] = [:],
        disabledSourceIDs: [String] = []
    ) {
        self.selectedSourceID = selectedSourceID
        self.chapterLanguages = chapterLanguages
        self.titleLanguage = titleLanguage
        self.useDataSaver = useDataSaver
        self.parallelChapters = parallelChapters
        self.mangaChapterLanguages = mangaChapterLanguages
        self.disabledSourceIDs = disabledSourceIDs
    }

    public func isSourceEnabled(_ id: String) -> Bool {
        !disabledSourceIDs.contains(id)
    }

    // Cada campo es opcional al leer: un archivo de una versión anterior no debe romper nada.
    public init(from decoder: Decoder) throws {
        let defaults = AppSettings()
        let container = try decoder.container(keyedBy: CodingKeys.self)
        selectedSourceID = (try? container.decode(String.self, forKey: .selectedSourceID)) ?? defaults.selectedSourceID
        chapterLanguages = (try? container.decode([String].self, forKey: .chapterLanguages)) ?? defaults.chapterLanguages
        titleLanguage = (try? container.decode(TitleLanguage.self, forKey: .titleLanguage)) ?? defaults.titleLanguage
        useDataSaver = (try? container.decode(Bool.self, forKey: .useDataSaver)) ?? defaults.useDataSaver
        parallelChapters = (try? container.decode(Int.self, forKey: .parallelChapters)) ?? defaults.parallelChapters
        mangaChapterLanguages =
            (try? container.decode([String: String].self, forKey: .mangaChapterLanguages)) ?? defaults.mangaChapterLanguages
        disabledSourceIDs =
            (try? container.decode([String].self, forKey: .disabledSourceIDs)) ?? defaults.disabledSourceIDs
        self = sanitized()
    }

    /// Copia con los valores dentro de rango (por si el archivo se editó a mano).
    public func sanitized() -> AppSettings {
        var copy = self
        copy.parallelChapters = min(
            max(copy.parallelChapters, Self.maxParallelChaptersRange.lowerBound),
            Self.maxParallelChaptersRange.upperBound
        )
        if copy.chapterLanguages.isEmpty {
            copy.chapterLanguages = AppSettings().chapterLanguages
        }
        return copy
    }
}

/// Guarda y lee `AppSettings` en un archivo JSON.
public struct SettingsStore: Sendable {
    private let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// Ubicación por defecto: carpeta Documents de la app.
    public static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("settings.json")
    }

    /// Si el archivo no existe o está dañado, devuelve los valores por defecto.
    public func load() -> AppSettings {
        guard let data = try? Data(contentsOf: fileURL),
              let settings = try? JSONDecoder().decode(AppSettings.self, from: data)
        else { return AppSettings() }
        return settings.sanitized()
    }

    public func save(_ settings: AppSettings) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(settings.sanitized()) else { return }
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(to: fileURL, options: .atomic)
    }
}
