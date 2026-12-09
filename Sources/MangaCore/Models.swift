import Foundation

/// A manga as a source returns it.
public struct Manga: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var sourceID: String
    public var title: String
    public var coverURL: URL?
    public var summary: String?
    public var status: String?
    /// Titles in other languages (language code → title). `nil` = not fetched yet; empty = the source
    /// has none. Used to show the title in the chosen language.
    public var altTitles: [String: String]?

    public init(
        id: String,
        sourceID: String,
        title: String,
        coverURL: URL? = nil,
        summary: String? = nil,
        status: String? = nil,
        altTitles: [String: String]? = nil
    ) {
        self.id = id
        self.sourceID = sourceID
        self.title = title
        self.coverURL = coverURL
        self.summary = summary
        self.status = status
        self.altTitles = altTitles
    }

    /// Title to show for the chosen language. `title` is the source's main title (for Japanese manga,
    /// usually the romanized one) and is used when there is no better one.
    public func displayTitle(
        _ preference: AppSettings.TitleLanguage,
        systemLanguages: [String] = Locale.preferredLanguages
    ) -> String {
        guard let altTitles else { return title }
        for code in preference.codes(systemLanguages: systemLanguages) {
            if let found = altTitles[code], !found.isEmpty { return found }
        }
        return title
    }
}

/// A chapter of a manga.
public struct Chapter: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var mangaID: String
    public var number: Double?
    public var volume: String?
    public var title: String?
    public var language: String?
    public var publishedAt: Date?

    public init(
        id: String,
        mangaID: String,
        number: Double? = nil,
        volume: String? = nil,
        title: String? = nil,
        language: String? = nil,
        publishedAt: Date? = nil
    ) {
        self.id = id
        self.mangaID = mangaID
        self.number = number
        self.volume = volume
        self.title = title
        self.language = language
        self.publishedAt = publishedAt
    }

    /// Text for lists: "Ch. 12 – Title".
    public var displayName: String {
        var parts: [String] = []
        if let number {
            let formatted = number.truncatingRemainder(dividingBy: 1) == 0
                ? String(Int(number))
                : String(number)
            parts.append(L("Ch. %@", formatted))
        }
        if let title, !title.isEmpty {
            parts.append(title)
        }
        return parts.isEmpty ? L("Chapter") : parts.joined(separator: " – ")
    }
}

/// A page (image) of a chapter.
public struct Page: Hashable, Identifiable, Sendable {
    public var index: Int
    public var url: URL
    /// Headers to send when requesting the image (for example `Referer`). Almost always empty.
    public var headers: [String: String]
    public var id: Int { index }

    public init(index: Int, url: URL, headers: [String: String] = [:]) {
        self.index = index
        self.url = url
        self.headers = headers
    }
}
