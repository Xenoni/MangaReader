import Foundation

/// A field read from the API's response. It can be:
///  - a path: `"attributes.title"`, `"data.0.name"`, `"relationships[type=cover_art].attributes.fileName"`
///  - a template: `"https://cdn.example.org/{id}/{cover}.jpg"` (each `{...}` is a path)
///  - several options: `["attributes.title.es", "attributes.title.en"]` (the first that exists is used)
///
/// Inside a path, `.` is the current element and `$.` is the whole response.
public struct FieldSpec: Codable, Equatable, Sendable, ExpressibleByStringLiteral {
    public var options: [String]

    public init(_ options: [String]) {
        self.options = options
    }

    public init(stringLiteral value: String) {
        options = [value]
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let single = try? container.decode(String.self) {
            options = [single]
        } else {
            options = try container.decode([String].self)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if options.count == 1 {
            try container.encode(options[0])
        } else {
            try container.encode(options)
        }
    }
}

/// How to request and read a list of mangas (popular, or search results).
public struct ListEndpoint: Codable, Equatable, Sendable {
    /// Address relative to `baseURL` (or absolute, with https). Variables: `{page}`, `{offset}`, `{query}`.
    public var url: String
    /// Address of the first page, if it differs from the rest (for example `/manga` and `/manga/page/{page}`).
    public var firstURL: String?
    /// HTML only: regular expression that cuts the page's text before it is read with selectors
    /// (its first group is used, or the whole match if it has none). Speeds up heavy pages a lot.
    public var scope: String?
    /// JSON: path to the list inside the response (empty = the response is the list).
    /// HTML: CSS selector of each list element.
    public var list: String?
    public var id: FieldSpec
    public var title: FieldSpec
    public var cover: FieldSpec?
    public var summary: FieldSpec?
    public var status: FieldSpec?
}

/// Template to create chapters 1…total without requesting them one by one.
public struct ChapterGenerator: Codable, Equatable, Sendable {
    /// Regular expression that must match the WHOLE manga id; its groups are used as `$1`, `$2`…
    public var match: String
    /// Id of each chapter: `{n}` is its number and `$1`, `$2`… are the groups of `match`.
    /// For example `$1/ep-{n}/viewer?title_no=$2&episode_no={n}`.
    public var id: String
}

/// How to request and read a manga's chapters.
public struct ChapterEndpoint: Codable, Equatable, Sendable {
    /// Variables: `{id}` (the manga, encoded for an address), `{idRaw}` (the same, not encoded:
    /// for ids that already contain `?`, `&` or `=`) and `{page}` if `paged` is `true`. If the id has slashes
    /// (`49/my-series`), `{idRaw.1}`, `{idRaw.2}`… are its parts.
    public var url: String
    /// The site or API splits chapters over several pages. The app requests `{page}` = 1, 2, 3… until
    /// a page brings no new chapters (200 pages at most). Requires `{page}` in `url`.
    public var paged: Bool?
    /// JSON only, with `paged`: field of the first response holding the number of pages
    /// (for example `meta.totalPages`), so exactly the needed pages are requested, without guessing.
    public var totalPages: FieldSpec?
    /// HTML only: like `scope` of manga lists, for the chapters page.
    public var scope: String?
    /// HTML only, with `generate`: field giving the total number of chapters, read on the first
    /// page (for example, the number of the first chapter of a list ordered newest first).
    public var count: FieldSpec?
    /// HTML only: instead of walking every page, the app creates chapters 1…total with this template.
    /// Useful when the site numbers chapters consecutively and their addresses follow a pattern.
    public var generate: ChapterGenerator?
    public var list: String?
    public var id: FieldSpec
    public var number: FieldSpec?
    public var volume: FieldSpec?
    public var title: FieldSpec?
    public var language: FieldSpec?
    public var date: FieldSpec?
    /// `iso8601` (default), `unix` (seconds), `unixMillis`, or a pattern like `MMM-dd-yyyy`.
    public var dateFormat: String?
    /// Order the API returns chapters in: `asc` (default, oldest first) or `desc`.
    public var order: String?
}

/// How to request and read a chapter's pages (images).
public struct PageEndpoint: Codable, Equatable, Sendable {
    /// Variables: `{id}` (the chapter) and `{mangaID}`; `{idRaw}` and `{mangaIDRaw}` are the same, not encoded.
    public var url: String
    public var list: String?
    /// How to get each image's URL. Defaults to `"."` (JSON) or `"@src"` (HTML).
    public var page: FieldSpec?
    /// HTML only: regular expression that finds the image addresses inside the page's text
    /// (useful when they are inside a script). Each match is a page; if it has a group in
    /// parentheses, that group is used.
    public var regex: String?
    /// HTML only: regular expression that narrows the text `regex` runs on (its first group is used).
    public var scope: String?
}

/// A source described in a JSON file, so it can be imported without touching the code.
public struct SourceDefinition: Codable, Equatable, Sendable, Identifiable {
    public static let reservedIDs: Set<String> = ["mangadex"]
    public static let maxFileSize = 200_000

    public var isHTML: Bool { (type ?? "json").lowercased() == "html" }

    /// Unique identifier: lowercase letters, digits and hyphens (2 to 40 characters).
    public var id: String
    public var name: String
    public var version: Int?
    /// `json` (APIs that answer JSON, the default) or `html` (web pages read with CSS selectors).
    public var type: String?
    /// Must be https. Relative addresses are appended to it.
    public var baseURL: String
    public var headers: [String: String]?
    /// Headers sent when requesting images (covers and pages). Many sites only serve them
    /// with their own `Referer`, for example `{ "Referer": "https://site.example/" }`.
    public var imageHeaders: [String: String]?
    /// Items per page, to compute `{offset}`. Defaults to 20.
    public var pageSize: Int?
    /// Number of the first page. Defaults to 1.
    public var pageStart: Int?
    public var popular: ListEndpoint
    /// Without this, the source can't search.
    public var search: ListEndpoint?
    public var chapters: ChapterEndpoint
    public var pages: PageEndpoint

    // MARK: - Reading and validation

    /// Reads and validates a definition file. Throws `SourceDefinitionError` with a clear message.
    public static func decode(_ data: Data) throws -> SourceDefinition {
        guard data.count <= maxFileSize else { throw SourceDefinitionError.tooLarge }
        let definition: SourceDefinition
        do {
            definition = try JSONDecoder().decode(SourceDefinition.self, from: data)
        } catch let error as DecodingError {
            throw SourceDefinitionError.invalidJSON(Self.describe(error))
        } catch {
            throw SourceDefinitionError.invalidJSON(L("the file isn't valid JSON"))
        }
        try definition.validate()
        return definition
    }

    public func validate() throws {
        let idPattern = id.range(of: "^[a-z0-9][a-z0-9-]{1,39}$", options: .regularExpression)
        guard idPattern != nil else { throw SourceDefinitionError.invalidID(id) }
        guard !Self.reservedIDs.contains(id) else { throw SourceDefinitionError.reservedID(id) }
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { throw SourceDefinitionError.emptyName }

        let kind = (type ?? "json").lowercased()
        guard ["json", "html"].contains(kind) else { throw SourceDefinitionError.unsupportedType(kind) }

        guard Self.isHTTPS(baseURL) else { throw SourceDefinitionError.insecureURL("baseURL") }

        try Self.check(url: popular.url, field: "popular.url")
        try Self.check(url: chapters.url, field: "chapters.url")
        try Self.check(url: pages.url, field: "pages.url")
        if let search { try Self.check(url: search.url, field: "search.url") }
        if let first = popular.firstURL { try Self.check(url: first, field: "popular.firstURL") }
        if let first = search?.firstURL { try Self.check(url: first, field: "search.firstURL") }

        try Self.check(spec: popular.id, field: "popular.id")
        try Self.check(spec: popular.title, field: "popular.title")
        if let search {
            try Self.check(spec: search.id, field: "search.id")
            try Self.check(spec: search.title, field: "search.title")
        }
        try Self.check(spec: chapters.id, field: "chapters.id")

        if chapters.paged == true {
            guard chapters.url.contains("{page}") else {
                throw SourceDefinitionError.invalidValue("chapters.paged", L("“chapters.url” must contain {page}"))
            }
        }
        if chapters.totalPages != nil {
            guard kind == "json" else {
                throw SourceDefinitionError.invalidValue("chapters.totalPages", L("can only be used in “json” sources"))
            }
            guard chapters.paged == true else {
                throw SourceDefinitionError.invalidValue("chapters.totalPages", L("needs “chapters.paged”: true"))
            }
        }
        if let generate = chapters.generate {
            guard kind == "html" else {
                throw SourceDefinitionError.invalidValue("chapters.generate", L("can only be used in “html” sources"))
            }
            guard chapters.count != nil else { throw SourceDefinitionError.missing("chapters.count") }
            guard generate.id.contains("{n}") else {
                throw SourceDefinitionError.invalidValue("chapters.generate.id", "debe llevar {n}")
            }
            guard HTMLField.isValidPattern(generate.match) else {
                throw SourceDefinitionError.invalidValue("chapters.generate.match", L("isn't a valid regular expression"))
            }
        }
        if let order = chapters.order, !["asc", "desc"].contains(order) {
            throw SourceDefinitionError.invalidValue("chapters.order", L("must be “asc” or “desc”"))
        }
        if let format = chapters.dateFormat,
           !["iso8601", "unix", "unixMillis"].contains(format), !format.contains("yy") {
            throw SourceDefinitionError.invalidValue(
                "chapters.dateFormat",
                L("must be “iso8601”, “unix”, “unixMillis” or a pattern with the year, like “MMM-dd-yyyy”")
            )
        }
        try Self.check(headers: headers, field: "headers")
        try Self.check(headers: imageHeaders, field: "imageHeaders")
        if let pattern = chapters.generate?.match, !HTMLField.isSafePattern(pattern) {
            throw SourceDefinitionError.invalidValue("chapters.generate.match", HTMLField.unsafePatternReason)
        }
        if let size = pageSize, size < 1 {
            throw SourceDefinitionError.invalidValue("pageSize", L("must be 1 or more"))
        }
        if kind == "html" { try validateHTML() }
    }

    /// Extra rules for `html` sources.
    private func validateHTML() throws {
        func requireSelector(_ value: String?, _ field: String) throws {
            guard let value, !value.trimmingCharacters(in: .whitespaces).isEmpty else {
                throw SourceDefinitionError.missing(field)
            }
        }
        try requireSelector(popular.list, "popular.list")
        if let search { try requireSelector(search.list, "search.list") }
        try requireSelector(chapters.list, "chapters.list")
        if (pages.regex ?? "").isEmpty { try requireSelector(pages.list, "pages.list") }

        for (field, pattern) in [
            ("pages.regex", pages.regex), ("pages.scope", pages.scope),
            ("popular.scope", popular.scope), ("search.scope", search?.scope), ("chapters.scope", chapters.scope),
        ] {
            if let pattern, !pattern.isEmpty, !HTMLField.isValidPattern(pattern) {
                throw SourceDefinitionError.invalidValue(field, L("isn't a valid regular expression"))
            }
            if let pattern, !pattern.isEmpty, !HTMLField.isSafePattern(pattern) {
                throw SourceDefinitionError.invalidValue(field, HTMLField.unsafePatternReason)
            }
        }

        // Every field may carry a regular expression after " => "; all of them are checked.
        var specs: [(String, FieldSpec?)] = [
            ("popular.id", popular.id), ("popular.title", popular.title), ("popular.cover", popular.cover),
            ("popular.summary", popular.summary), ("popular.status", popular.status),
            ("chapters.id", chapters.id), ("chapters.count", chapters.count), ("chapters.number", chapters.number), ("chapters.volume", chapters.volume),
            ("chapters.title", chapters.title), ("chapters.language", chapters.language), ("chapters.date", chapters.date),
            ("pages.page", pages.page),
        ]
        if let search {
            specs += [
                ("search.id", search.id), ("search.title", search.title), ("search.cover", search.cover),
                ("search.summary", search.summary), ("search.status", search.status),
            ]
        }
        for (field, spec) in specs {
            for option in spec?.options ?? [] {
                if let pattern = HTMLField.parse(option).regex, !HTMLField.isValidPattern(pattern) {
                    throw SourceDefinitionError.invalidValue(field, L("the regular expression “%@” isn't valid", pattern))
                }
                if let pattern = HTMLField.parse(option).regex, !HTMLField.isSafePattern(pattern) {
                    throw SourceDefinitionError.invalidValue(field, HTMLField.unsafePatternReason)
                }
            }
        }
    }

    // MARK: - Ayudas

    static func isHTTPS(_ text: String) -> Bool {
        guard let url = URL(string: text), url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty
        else { return false }
        return true
    }

    private static func check(url: String, field: String) throws {
        let trimmed = url.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { throw SourceDefinitionError.missing(field) }
        if trimmed.lowercased().hasPrefix("http"), !trimmed.lowercased().hasPrefix("https://") {
            throw SourceDefinitionError.insecureURL(field)
        }
    }

    /// Maximum custom headers per group (`headers` or `imageHeaders`).
    static let maxHeaders = 10

    /// Headers a source can't set: the system manages them, or they could slip in session or
    /// connection data that doesn't belong to the source.
    static let forbiddenHeaders: Set<String> = [
        "host", "cookie", "authorization", "proxy-authorization", "connection", "content-length",
        "transfer-encoding", "upgrade", "te", "keep-alive", "expect",
    ]

    /// Header names per HTTP (token), and values without line breaks or control characters.
    private static func check(headers: [String: String]?, field: String) throws {
        guard let headers else { return }
        guard headers.count <= maxHeaders else {
            throw SourceDefinitionError.invalidValue(field, L("%ld headers at most", maxHeaders))
        }
        for (name, value) in headers {
            let validName = name.range(of: "^[A-Za-z0-9!#$%&'*+.^_`|~-]{1,64}$", options: .regularExpression) != nil
            let validValue = value.count <= 1_000
                && !value.unicodeScalars.contains { $0.value < 0x20 && $0 != "\t" || $0.value == 0x7F }
            guard validName, validValue else {
                throw SourceDefinitionError.invalidValue(field, L("header “%@” isn't valid", name))
            }
            guard !forbiddenHeaders.contains(name.lowercased()) else {
                throw SourceDefinitionError.invalidValue(field, L("the header “%@” can't be set", name))
            }
        }
    }

    private static func check(spec: FieldSpec, field: String) throws {
        guard !spec.options.isEmpty, spec.options.allSatisfy({ !$0.trimmingCharacters(in: .whitespaces).isEmpty }) else {
            throw SourceDefinitionError.missing(field)
        }
    }

    private static func describe(_ error: DecodingError) -> String {
        func path(_ context: DecodingError.Context) -> String {
            context.codingPath.map(\.stringValue).joined(separator: ".")
        }
        switch error {
        case .keyNotFound(let key, let context):
            let parent = path(context)
            return L("the field “%@” is missing", parent.isEmpty ? key.stringValue : parent + "." + key.stringValue)
        case .typeMismatch(_, let context), .valueNotFound(_, let context):
            return L("the field “%@” has the wrong type", path(context))
        case .dataCorrupted:
            return L("the file isn't valid JSON")
        @unknown default:
            return L("the file couldn't be read")
        }
    }
}

public enum SourceDefinitionError: Error, Equatable, LocalizedError {
    case invalidJSON(String)
    case tooLarge
    case invalidID(String)
    case reservedID(String)
    case emptyName
    case unsupportedType(String)
    case insecureURL(String)
    case missing(String)
    case invalidValue(String, String)
    case cannotSave(String)

    public var errorDescription: String? {
        switch self {
        case .invalidJSON(let detail):
            return L("Invalid source file: %@.", detail)
        case .tooLarge:
            return L("The file is too large to be a source.")
        case .invalidID(let id):
            return L("The “id” “%@” isn't valid: use lowercase letters, digits and hyphens (2 to 40 characters).", id)
        case .reservedID(let id):
            return L("The “id” “%@” is reserved for a source included in the app.", id)
        case .emptyName:
            return L("The source needs a “name”.")
        case .unsupportedType(let type):
            return L("The source type “%@” isn't supported (only “json” and “html”).", type)
        case .insecureURL(let field):
            return L("The address in “%@” must start with https://.", field)
        case .missing(let field):
            return L("The field “%@” is missing.", field)
        case .invalidValue(let field, let reason):
            return L("The field “%1$@” isn't valid: %2$@.", field, reason)
        case .cannotSave(let detail):
            return L("The source couldn't be saved: %@.", detail)
        }
    }
}
