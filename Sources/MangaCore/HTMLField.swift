import Foundation
import SwiftSoup

/// Lee valores de una página HTML con selectores CSS.
///
/// Un campo se escribe así (cada parte es opcional):
///
///     selector@atributo => expresión regular
///
///  - `h3.title a`            texto del primer elemento que coincide
///  - `.wrap_img img@src`     valor del atributo `src`
///  - `@href`                 atributo del propio elemento de la lista
///  - `a@href => /manga/([^/?#]+)`   se queda con el primer grupo de la expresión regular
///  - Atributos especiales: `text` (por defecto), `html` y `own` (solo el texto propio, sin hijos).
enum HTMLField {
    struct Parsed: Equatable {
        var selector: String
        var attribute: String?
        var regex: String?
    }

    static func parse(_ option: String) -> Parsed {
        var left = option
        var regex: String?
        if let range = option.range(of: " => ") {
            left = String(option[..<range.lowerBound])
            regex = String(option[range.upperBound...])
        }
        left = left.trimmingCharacters(in: .whitespaces)

        var selector = left
        var attribute: String?
        if let at = left.lastIndex(of: "@") {
            let name = String(left[left.index(after: at)...])
            if isAttributeName(name) {
                selector = String(left[..<at]).trimmingCharacters(in: .whitespaces)
                attribute = name
            }
        }
        return Parsed(selector: selector, attribute: attribute, regex: regex)
    }

    /// Prueba cada opción en orden y devuelve la primera que dé un texto.
    static func first(_ spec: FieldSpec, in element: Element) -> String? {
        for option in spec.options {
            if let value = value(option, in: element) { return value }
        }
        return nil
    }

    static func value(_ option: String, in element: Element) -> String? {
        let parsed = parse(option)

        var target: Element? = element
        if !parsed.selector.isEmpty, parsed.selector != "." {
            target = (try? element.select(parsed.selector))?.first()
        }
        guard let node = target else { return nil }

        var text: String
        switch parsed.attribute {
        case nil, "text"?:
            text = (try? node.text()) ?? ""
        case "html"?:
            text = (try? node.html()) ?? ""
        case "own"?:
            text = node.ownText()
        case let name?:
            text = (try? node.attr(name)) ?? ""
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }

        if let pattern = parsed.regex {
            return captures(of: pattern, in: text, all: false).first
        }
        return text
    }

    // MARK: - Expresiones regulares

    static func isValidPattern(_ pattern: String) -> Bool {
        (try? NSRegularExpression(pattern: pattern)) != nil
    }

    /// Longitud máxima de una expresión regular de una fuente.
    static let maxPatternLength = 300

    static let unsafePatternReason =
        "la expresión regular es demasiado larga o repite un grupo que ya se repite (como «(a+)+»), "
        + "algo que puede dejar la app bloqueada en algunas páginas"

    /// Rechaza los patrones que pueden tardar un tiempo exponencial (backtracking catastrófico):
    /// un grupo con una repetición sin límite (`*`, `+`, `{n,}`) que a su vez se repite sin límite,
    /// como `(a+)+` o `(?:.*,)*`. Las fuentes importadas vienen de terceros, así que se comprueba al importar.
    static func isSafePattern(_ pattern: String) -> Bool {
        guard pattern.count <= maxPatternLength else { return false }
        let chars = Array(pattern)
        // Por cada grupo abierto: si dentro hay alguna repetición sin límite.
        var groups: [Bool] = [false]
        var index = 0
        var inClass = false

        /// Si en `position` empieza un cuantificador sin límite, devuelve su longitud.
        func unboundedQuantifier(at position: Int) -> Int? {
            guard position < chars.count else { return nil }
            if chars[position] == "*" || chars[position] == "+" { return 1 }
            guard chars[position] == "{" else { return nil }
            var end = position + 1
            while end < chars.count, chars[end].isNumber { end += 1 }
            guard end > position + 1, end + 1 < chars.count, chars[end] == ",", chars[end + 1] == "}" else {
                return nil
            }
            return end + 2 - position
        }

        while index < chars.count {
            let char = chars[index]
            if char == "\\" {
                index += 2
                if let length = unboundedQuantifier(at: index) {
                    groups[groups.count - 1] = true
                    index += length
                }
                continue
            }
            if inClass {
                if char == "]" {
                    inClass = false
                    if let length = unboundedQuantifier(at: index + 1) {
                        groups[groups.count - 1] = true
                        index += length
                    }
                }
                index += 1
                continue
            }
            switch char {
            case "[":
                inClass = true
                // `[]...]` y `[^]...]`: el primer `]` es literal.
                if index + 1 < chars.count, chars[index + 1] == "^" { index += 1 }
                if index + 1 < chars.count, chars[index + 1] == "]" { index += 1 }
            case "(":
                groups.append(false)
            case ")":
                guard groups.count > 1 else { return false }
                let innerRepeats = groups.removeLast()
                if let length = unboundedQuantifier(at: index + 1) {
                    if innerRepeats { return false }
                    groups[groups.count - 1] = true
                    index += length
                } else if innerRepeats {
                    groups[groups.count - 1] = true
                }
            default:
                if unboundedQuantifier(at: index) != nil {
                    groups[groups.count - 1] = true
                }
            }
            index += 1
        }
        return true
    }

    /// Busca las direcciones de las imágenes dentro del texto de una página.
    /// `scope` (opcional) acota primero el texto; sin repetidos y en el orden en que aparecen.
    static func extract(pattern: String, scope: String?, from text: String) throws -> [String] {
        var haystack = text
        if let scope, !scope.isEmpty {
            guard let block = captures(of: scope, in: text, all: false).first else {
                throw SourceError.decoding("No se encontró el bloque «\(scope)» en la página")
            }
            haystack = block
        }
        var seen = Set<String>()
        var result: [String] = []
        for item in captures(of: pattern, in: haystack, all: true) where seen.insert(item).inserted {
            result.append(item)
        }
        return result
    }

    /// Texto de cada coincidencia: el primer grupo si el patrón tiene uno, o toda la coincidencia.
    static func captures(of pattern: String, in text: String, all: Bool) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let full = NSRange(text.startIndex..., in: text)
        let matches: [NSTextCheckingResult]
        if all {
            matches = regex.matches(in: text, options: [], range: full)
        } else if let one = regex.firstMatch(in: text, options: [], range: full) {
            matches = [one]
        } else {
            matches = []
        }
        return matches.compactMap { match in
            let index = match.numberOfRanges > 1 ? 1 : 0
            guard let range = Range(match.range(at: index), in: text) else { return nil }
            let value = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : value
        }
    }

    private static func isAttributeName(_ name: String) -> Bool {
        name.range(of: "^[A-Za-z_][A-Za-z0-9_:.-]*$", options: .regularExpression) != nil
    }
}
