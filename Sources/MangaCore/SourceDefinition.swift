import Foundation

/// Un campo que se lee de la respuesta de la API. Puede ser:
///  - una ruta: `"attributes.title"`, `"data.0.name"`, `"relationships[type=cover_art].attributes.fileName"`
///  - una plantilla: `"https://cdn.example.org/{id}/{cover}.jpg"` (cada `{...}` es una ruta)
///  - varias opciones: `["attributes.title.es", "attributes.title.en"]` (se usa la primera que exista)
///
/// Dentro de una ruta, `.` es el elemento actual y `$.` es la respuesta completa.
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

/// Cómo pedir y leer una lista de mangas (populares o resultados de búsqueda).
public struct ListEndpoint: Codable, Equatable, Sendable {
    /// Dirección relativa a `baseURL` (o absoluta con https). Variables: `{page}`, `{offset}`, `{query}`.
    public var url: String
    /// Dirección para la primera página, si es distinta de las demás (por ejemplo `/manga` y `/manga/page/{page}`).
    public var firstURL: String?
    /// Solo HTML: expresión regular que recorta el texto de la página antes de leerla con selectores
    /// (se usa su primer grupo, o toda la coincidencia si no tiene). Acelera mucho las páginas pesadas.
    public var scope: String?
    /// JSON: ruta a la lista dentro de la respuesta (vacío = la respuesta ya es la lista).
    /// HTML: selector CSS de cada elemento de la lista.
    public var list: String?
    public var id: FieldSpec
    public var title: FieldSpec
    public var cover: FieldSpec?
    public var summary: FieldSpec?
    public var status: FieldSpec?
}

/// Plantilla para crear los capítulos 1…total sin pedirlos uno a uno.
public struct ChapterGenerator: Codable, Equatable, Sendable {
    /// Expresión regular que debe coincidir con TODO el id del manga; sus grupos se usan como `$1`, `$2`…
    public var match: String
    /// Id de cada capítulo: `{n}` es su número y `$1`, `$2`… son los grupos de `match`.
    /// Por ejemplo `$1/ep-{n}/viewer?title_no=$2&episode_no={n}`.
    public var id: String
}

/// Cómo pedir y leer los capítulos de un manga.
public struct ChapterEndpoint: Codable, Equatable, Sendable {
    /// Variables: `{id}` (el manga; codificado para una dirección), `{idRaw}` (el mismo, sin codificar:
    /// para ids que ya traen `?`, `&` o `=`) y `{page}` si `paged` es `true`. Si el id lleva barras
    /// (`49/mi-serie`), `{idRaw.1}`, `{idRaw.2}`… son sus partes.
    public var url: String
    /// La web o la API reparte los capítulos en varias páginas. La app pide `{page}` = 1, 2, 3… hasta
    /// que una página no trae capítulos nuevos (máximo 200 páginas). Requiere `{page}` en `url`.
    public var paged: Bool?
    /// Solo JSON, junto con `paged`: campo de la primera respuesta con el número de páginas
    /// (por ejemplo `meta.totalPages`). Así se piden justo las que hacen falta, sin adivinar.
    public var totalPages: FieldSpec?
    /// Solo HTML: igual que `scope` de las listas de mangas, para la página de capítulos.
    public var scope: String?
    /// Solo HTML, junto con `generate`: campo que da el número total de capítulos, leído en la primera
    /// página (por ejemplo, el número del primer capítulo de una lista que va del más nuevo al más viejo).
    public var count: FieldSpec?
    /// Solo HTML: en vez de recorrer todas las páginas, la app crea los capítulos 1…total con esta plantilla.
    /// Sirve cuando la web numera los capítulos seguidos y sus direcciones siguen un patrón.
    public var generate: ChapterGenerator?
    public var list: String?
    public var id: FieldSpec
    public var number: FieldSpec?
    public var volume: FieldSpec?
    public var title: FieldSpec?
    public var language: FieldSpec?
    public var date: FieldSpec?
    /// `iso8601` (por defecto), `unix` (segundos), `unixMillis`, o un patrón como `MMM-dd-yyyy`.
    public var dateFormat: String?
    /// Orden en que la API devuelve los capítulos: `asc` (por defecto, el más antiguo primero) o `desc`.
    public var order: String?
}

/// Cómo pedir y leer las páginas (imágenes) de un capítulo.
public struct PageEndpoint: Codable, Equatable, Sendable {
    /// Variables: `{id}` (el capítulo) y `{mangaID}`; `{idRaw}` y `{mangaIDRaw}` son los mismos sin codificar.
    public var url: String
    public var list: String?
    /// Cómo sacar la URL de cada imagen. Por defecto `"."` (JSON) o `"@src"` (HTML).
    public var page: FieldSpec?
    /// Solo HTML: expresión regular que busca las direcciones de las imágenes dentro del texto de la
    /// página (útil cuando vienen dentro de un script). Cada coincidencia es una página; si tiene un
    /// grupo entre paréntesis, se usa ese grupo.
    public var regex: String?
    /// Solo HTML: expresión regular que acota el texto donde se aplica `regex` (se usa su primer grupo).
    public var scope: String?
}

/// Descripción de una fuente en un archivo JSON, para importarla sin tocar el código.
public struct SourceDefinition: Codable, Equatable, Sendable, Identifiable {
    public static let reservedIDs: Set<String> = ["mangadex"]
    public static let maxFileSize = 200_000

    public var isHTML: Bool { (type ?? "json").lowercased() == "html" }

    /// Identificador único: minúsculas, números y guiones (2 a 40 caracteres).
    public var id: String
    public var name: String
    public var version: Int?
    /// `json` (APIs que responden JSON, por defecto) o `html` (páginas web leídas con selectores CSS).
    public var type: String?
    /// Debe ser https. Las direcciones relativas se añaden a esta.
    public var baseURL: String
    public var headers: [String: String]?
    /// Cabeceras que se mandan al pedir las imágenes (portadas y páginas). Muchos sitios solo
    /// las sirven si llega un `Referer` suyo, por ejemplo `{ "Referer": "https://sitio.com/" }`.
    public var imageHeaders: [String: String]?
    /// Elementos por página, para calcular `{offset}`. Por defecto 20.
    public var pageSize: Int?
    /// Número de la primera página. Por defecto 1.
    public var pageStart: Int?
    public var popular: ListEndpoint
    /// Sin esto, la fuente no permite buscar.
    public var search: ListEndpoint?
    public var chapters: ChapterEndpoint
    public var pages: PageEndpoint

    // MARK: - Lectura y validación

    /// Lee y valida un archivo de definición. Lanza `SourceDefinitionError` con un mensaje claro.
    public static func decode(_ data: Data) throws -> SourceDefinition {
        guard data.count <= maxFileSize else { throw SourceDefinitionError.tooLarge }
        let definition: SourceDefinition
        do {
            definition = try JSONDecoder().decode(SourceDefinition.self, from: data)
        } catch let error as DecodingError {
            throw SourceDefinitionError.invalidJSON(Self.describe(error))
        } catch {
            throw SourceDefinitionError.invalidJSON("el archivo no es un JSON válido")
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
                throw SourceDefinitionError.invalidValue("chapters.paged", "«chapters.url» debe llevar {page}")
            }
        }
        if chapters.totalPages != nil {
            guard kind == "json" else {
                throw SourceDefinitionError.invalidValue("chapters.totalPages", "solo se puede usar en fuentes «json»")
            }
            guard chapters.paged == true else {
                throw SourceDefinitionError.invalidValue("chapters.totalPages", "necesita «chapters.paged»: true")
            }
        }
        if let generate = chapters.generate {
            guard kind == "html" else {
                throw SourceDefinitionError.invalidValue("chapters.generate", "solo se puede usar en fuentes «html»")
            }
            guard chapters.count != nil else { throw SourceDefinitionError.missing("chapters.count") }
            guard generate.id.contains("{n}") else {
                throw SourceDefinitionError.invalidValue("chapters.generate.id", "debe llevar {n}")
            }
            guard HTMLField.isValidPattern(generate.match) else {
                throw SourceDefinitionError.invalidValue("chapters.generate.match", "no es una expresión regular válida")
            }
        }
        if let order = chapters.order, !["asc", "desc"].contains(order) {
            throw SourceDefinitionError.invalidValue("chapters.order", "debe ser «asc» o «desc»")
        }
        if let format = chapters.dateFormat,
           !["iso8601", "unix", "unixMillis"].contains(format), !format.contains("yy") {
            throw SourceDefinitionError.invalidValue(
                "chapters.dateFormat",
                "debe ser «iso8601», «unix», «unixMillis» o un patrón con el año, como «MMM-dd-yyyy»"
            )
        }
        try Self.check(headers: headers, field: "headers")
        try Self.check(headers: imageHeaders, field: "imageHeaders")
        if let pattern = chapters.generate?.match, !HTMLField.isSafePattern(pattern) {
            throw SourceDefinitionError.invalidValue("chapters.generate.match", HTMLField.unsafePatternReason)
        }
        if let size = pageSize, size < 1 {
            throw SourceDefinitionError.invalidValue("pageSize", "debe ser 1 o más")
        }
        if kind == "html" { try validateHTML() }
    }

    /// Reglas extra para las fuentes de tipo `html`.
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
                throw SourceDefinitionError.invalidValue(field, "no es una expresión regular válida")
            }
            if let pattern, !pattern.isEmpty, !HTMLField.isSafePattern(pattern) {
                throw SourceDefinitionError.invalidValue(field, HTMLField.unsafePatternReason)
            }
        }

        // Cada campo puede llevar una expresión regular después de « => »; se revisan todas.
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
                    throw SourceDefinitionError.invalidValue(field, "la expresión regular «\(pattern)» no es válida")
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

    /// Máximo de cabeceras propias por grupo (`headers` o `imageHeaders`).
    static let maxHeaders = 10

    /// Cabeceras que una fuente no puede fijar: las gestiona el sistema, o podrían colar datos
    /// de sesión o de conexión ajenos a la fuente.
    static let forbiddenHeaders: Set<String> = [
        "host", "cookie", "authorization", "proxy-authorization", "connection", "content-length",
        "transfer-encoding", "upgrade", "te", "keep-alive", "expect",
    ]

    /// Nombres de cabecera según HTTP (token) y valores sin saltos de línea ni caracteres de control.
    private static func check(headers: [String: String]?, field: String) throws {
        guard let headers else { return }
        guard headers.count <= maxHeaders else {
            throw SourceDefinitionError.invalidValue(field, "como máximo \(maxHeaders) cabeceras")
        }
        for (name, value) in headers {
            let validName = name.range(of: "^[A-Za-z0-9!#$%&'*+.^_`|~-]{1,64}$", options: .regularExpression) != nil
            let validValue = value.count <= 1_000
                && !value.unicodeScalars.contains { $0.value < 0x20 && $0 != "\t" || $0.value == 0x7F }
            guard validName, validValue else {
                throw SourceDefinitionError.invalidValue(field, "cabecera «\(name)» no válida")
            }
            guard !forbiddenHeaders.contains(name.lowercased()) else {
                throw SourceDefinitionError.invalidValue(field, "la cabecera «\(name)» no se puede fijar")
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
            return "falta el campo «\(parent.isEmpty ? key.stringValue : parent + "." + key.stringValue)»"
        case .typeMismatch(_, let context), .valueNotFound(_, let context):
            return "el campo «\(path(context))» tiene un tipo incorrecto"
        case .dataCorrupted:
            return "el archivo no es un JSON válido"
        @unknown default:
            return "el archivo no se pudo leer"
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
            return "Archivo de fuente no válido: \(detail)."
        case .tooLarge:
            return "El archivo es demasiado grande para ser una fuente."
        case .invalidID(let id):
            return "El «id» «\(id)» no es válido: usa minúsculas, números y guiones (2 a 40 caracteres)."
        case .reservedID(let id):
            return "El «id» «\(id)» está reservado para una fuente que ya viene en la app."
        case .emptyName:
            return "La fuente necesita un «name»."
        case .unsupportedType(let type):
            return "El tipo de fuente «\(type)» no está soportado (solo «json» y «html»)."
        case .insecureURL(let field):
            return "La dirección de «\(field)» debe empezar por https://."
        case .missing(let field):
            return "Falta el campo «\(field)»."
        case .invalidValue(let field, let reason):
            return "El campo «\(field)» no es válido: \(reason)."
        case .cannotSave(let detail):
            return "No se pudo guardar la fuente: \(detail)."
        }
    }
}
