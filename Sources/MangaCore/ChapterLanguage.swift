import Foundation

/// Idiomas de los capítulos de un manga: nombres para mostrar y elección por defecto.
public enum ChapterLanguage {
    private static let names: [String: String] = [
        "es-la": "Español (Latinoamérica)",
        "es": "Español (España)",
        "en": "English",
        "pt-br": "Português (Brasil)",
        "pt": "Português (Portugal)",
        "fr": "Français",
        "it": "Italiano",
        "de": "Deutsch",
        "ru": "Русский",
        "id": "Bahasa Indonesia",
        "ja": "日本語",
        "ja-ro": "Japonés romanizado",
        "ko": "한국어",
        "zh": "中文 (简体)",
        "zh-hk": "中文 (繁體)",
        "tr": "Türkçe",
        "pl": "Polski",
        "vi": "Tiếng Việt",
        "th": "ไทย",
        "ar": "العربية",
        "uk": "Українська",
        "nl": "Nederlands",
    ]

    /// Nombre legible de un código de idioma (si no lo conocemos, el propio código).
    public static func name(for code: String) -> String {
        if let known = names[code.lowercased()] { return known }
        let base = String(code.split(separator: "-").first ?? Substring(code))
        if let local = Locale(identifier: base).localizedString(forLanguageCode: base), local.lowercased() != base.lowercased() {
            return local.prefix(1).uppercased() + local.dropFirst()
        }
        return code
    }

    /// Ordena los códigos: primero los de `preferred` (en ese orden) y luego el resto por nombre.
    public static func sorted(_ codes: [String], preferred: [String] = ["es-la", "es", "en"]) -> [String] {
        var seen = Set<String>()
        let unique = codes.filter { seen.insert($0).inserted }
        let first = preferred.filter { unique.contains($0) }
        let rest = unique.filter { !first.contains($0) }.sorted { name(for: $0) < name(for: $1) }
        return first + rest
    }

    /// Idiomas que prefiere quien usa el iPhone, con sus variantes de MangaDex, y el inglés al final.
    /// - Parameter systemLanguages: por ejemplo `Locale.preferredLanguages` ("es-CO", "en-US").
    public static func preferredCodes(systemLanguages: [String] = Locale.preferredLanguages) -> [String] {
        var result: [String] = []
        func add(_ code: String) { if !result.contains(code) { result.append(code) } }
        for identifier in systemLanguages {
            let base = identifier.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? ""
            switch base {
            case "es": add("es-la"); add("es")
            case "pt": add("pt-br"); add("pt")
            case "zh": add("zh"); add("zh-hk")
            case "": break
            default: add(base)
            }
        }
        add("en")
        return result
    }

    /// Idioma con el que se abre un manga que todavía no has configurado:
    /// el primero de `preferred` que exista; si ninguno existe, el primero de la lista.
    public static func defaultChoice(available: [String], preferred: [String]) -> String? {
        for code in preferred where available.contains(code) { return code }
        return available.first
    }
}
