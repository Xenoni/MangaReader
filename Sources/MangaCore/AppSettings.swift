import Foundation

/// App preferences, saved to a JSON file (see `SettingsStore`).
public struct AppSettings: Codable, Equatable, Sendable {
    /// Preferred language for manga titles.
    public enum TitleLanguage: String, Codable, CaseIterable, Sendable {
        case auto, spanish, english, romaji

        /// Language codes of the alternative titles, in order of preference.
        /// `auto` follows the device's languages and then English; `romaji` looks for none: it keeps the
        /// source's main title.
        /// - Parameter systemLanguages: for example `Locale.preferredLanguages` ("es-CO", "en-US").
        public func codes(systemLanguages: [String] = Locale.preferredLanguages) -> [String] {
            switch self {
            case .auto:
                // Same codes as for chapters, but Spain's Spanish titles before Latin American ones.
                return ChapterLanguage.preferredCodes(systemLanguages: systemLanguages).flatMap { code -> [String] in
                    switch code {
                    case "es-la": return []
                    case "es": return ["es", "es-la"]
                    default: return [code]
                    }
                }
            case .spanish: return ["es", "es-la"]
            case .english: return ["en"]
            case .romaji: return []
            }
        }
    }

    /// Chapter languages that can be chosen: (MangaDex code, name in that language).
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

    /// Source used when Browse opens.
    public var selectedSourceID: String
    /// Chapter languages from earlier versions (there is no global setting anymore; kept so saved files
    /// keep working). The language is now chosen per manga: see `mangaChapterLanguages`.
    public var chapterLanguages: [String]
    public var titleLanguage: TitleLanguage
    /// true = compressed images (less data, and less space when downloading).
    public var useDataSaver: Bool
    /// How many chapters download at the same time.
    public var parallelChapters: Int
    /// Sources turned off in Settings: they don't show in Browse, but what you saved from them
    /// (library, downloads) keeps working. New sources start turned on.
    public var disabledSourceIDs: [String]
    /// Chapter language chosen for each manga. Key: see `languageKey(sourceID:mangaID:)`.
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

    // Every field is optional when reading: a file from an earlier version must not break anything.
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

    /// A copy with every value in range (in case the file was edited by hand).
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

/// Saves and loads `AppSettings` as a JSON file.
public struct SettingsStore: Sendable {
    private let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// Default location: the app's Documents folder.
    public static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("settings.json")
    }

    /// If the file is missing or damaged, returns the defaults.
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
