import Foundation

/// Un manga tal como lo devuelve una fuente.
public struct Manga: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var sourceID: String
    public var title: String
    public var coverURL: URL?
    public var summary: String?
    public var status: String?
    /// Títulos en otros idiomas (código de idioma → título). `nil` = todavía no se han pedido;
    /// vacío = la fuente no tiene ninguno. Sirven para mostrar el título en el idioma elegido.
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

    /// Título a mostrar según el idioma elegido. `title` es el título principal de la fuente
    /// (en los mangas japoneses suele ser el romanizado) y se usa si no hay uno mejor.
    public func displayTitle(_ preference: AppSettings.TitleLanguage) -> String {
        guard let altTitles else { return title }
        for code in preference.codes {
            if let found = altTitles[code], !found.isEmpty { return found }
        }
        return title
    }
}

/// Un capítulo de un manga.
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

    /// Texto para mostrar en listas: "Cap. 12 – Título".
    public var displayName: String {
        var parts: [String] = []
        if let number {
            let formatted = number.truncatingRemainder(dividingBy: 1) == 0
                ? String(Int(number))
                : String(number)
            parts.append("Cap. \(formatted)")
        }
        if let title, !title.isEmpty {
            parts.append(title)
        }
        return parts.isEmpty ? "Capítulo" : parts.joined(separator: " – ")
    }
}

/// Una página (imagen) de un capítulo.
public struct Page: Hashable, Identifiable, Sendable {
    public var index: Int
    public var url: URL
    /// Cabeceras que hay que mandar al pedir la imagen (por ejemplo `Referer`). Casi siempre vacío.
    public var headers: [String: String]
    public var id: Int { index }

    public init(index: Int, url: URL, headers: [String: String] = [:]) {
        self.index = index
        self.url = url
        self.headers = headers
    }
}
