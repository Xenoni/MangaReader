import Foundation

/// Lee valores de una respuesta JSON ya convertida a diccionarios y arreglos.
///
/// Rutas:
///  - `a.b.c`            claves anidadas
///  - `list.0.name`      posición dentro de un arreglo
///  - `rel[type=cover].x` el primer elemento del arreglo `rel` cuyo campo `type` valga `cover`
///  - `.`                el elemento actual
///  - `$.a.b`            empieza desde la respuesta completa
enum JSONPath {
    static func resolve(_ expression: String, item: Any?, root: Any?) -> Any? {
        let text = expression.trimmingCharacters(in: .whitespaces)
        if text == "." { return item }
        if text == "$" { return root }

        var current: Any?
        var path = Substring(text)
        if path.hasPrefix("$.") {
            current = root
            path = path.dropFirst(2)
        } else {
            current = item
        }

        for part in path.split(separator: ".", omittingEmptySubsequences: false) {
            guard let value = current else { return nil }
            current = step(String(part), in: value)
        }
        return current
    }

    /// Convierte un valor JSON a texto. Los vacíos y `null` dan `nil`.
    static func string(from value: Any?) -> String? {
        switch value {
        case let text as String:
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        case let number as NSNumber:
            let double = number.doubleValue
            if double == double.rounded(), abs(double) < 1e15 { return String(number.int64Value) }
            return String(double)
        case let number as Int:
            return String(number)
        case let number as Double:
            if number == number.rounded(), abs(number) < 1e15 { return String(Int(number)) }
            return String(number)
        default:
            return nil
        }
    }

    /// Resuelve una ruta o una plantilla (`"https://x/{id}/{cover}"`) a texto.
    static func text(_ spec: String, item: Any?, root: Any?) -> String? {
        if spec.contains("{") {
            return expandTemplate(spec, item: item, root: root)
        }
        return string(from: resolve(spec, item: item, root: root))
    }

    /// Prueba cada opción en orden y devuelve la primera que dé un texto.
    static func first(_ spec: FieldSpec, item: Any?, root: Any?) -> String? {
        for option in spec.options {
            if let value = text(option, item: item, root: root) { return value }
        }
        return nil
    }

    /// Reemplaza cada `{ruta}` por su valor. Si alguna no existe, la plantilla entera falla.
    static func expandTemplate(_ template: String, item: Any?, root: Any?) -> String? {
        var output = ""
        var rest = Substring(template)
        while let open = rest.firstIndex(of: "{") {
            output += rest[..<open]
            guard let close = rest[open...].firstIndex(of: "}") else { return nil }
            let expression = String(rest[rest.index(after: open)..<close])
            guard let value = string(from: resolve(expression, item: item, root: root)) else { return nil }
            output += value
            rest = rest[rest.index(after: close)...]
        }
        output += rest
        return output
    }

    // MARK: - Interno

    private static func step(_ part: String, in value: Any) -> Any? {
        var name = part
        var condition: (key: String, expected: String)?

        if part.hasSuffix("]"), let open = part.firstIndex(of: "[") {
            name = String(part[..<open])
            let inner = part[part.index(after: open)..<part.index(before: part.endIndex)]
            guard let equals = inner.firstIndex(of: "=") else { return nil }
            condition = (String(inner[..<equals]), String(inner[inner.index(after: equals)...]))
        }

        var target: Any? = value
        if !name.isEmpty {
            if let dictionary = value as? [String: Any] {
                target = dictionary[name]
            } else if let array = value as? [Any], let index = Int(name), array.indices.contains(index) {
                target = array[index]
            } else {
                return nil
            }
        }

        if let condition {
            guard let array = target as? [Any] else { return nil }
            return array.first { element in
                guard let dictionary = element as? [String: Any] else { return false }
                return string(from: dictionary[condition.key]) == condition.expected
            }
        }
        return target
    }
}
