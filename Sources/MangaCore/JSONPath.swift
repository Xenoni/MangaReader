import Foundation

/// Reads values from a JSON response already turned into dictionaries and arrays.
///
/// Paths:
///  - `a.b.c`            nested keys
///  - `list.0.name`      position in an array
///  - `rel[type=cover].x` the first element of array `rel` whose `type` field is `cover`
///  - `.`                the current element
///  - `$.a.b`            starts from the whole response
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

    /// Turns a JSON value into text. Empty values and `null` give `nil`.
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

    /// Resolves a path or a template (`"https://x/{id}/{cover}"`) to text.
    static func text(_ spec: String, item: Any?, root: Any?) -> String? {
        if spec.contains("{") {
            return expandTemplate(spec, item: item, root: root)
        }
        return string(from: resolve(spec, item: item, root: root))
    }

    /// Tries each option in order and returns the first one that yields text.
    static func first(_ spec: FieldSpec, item: Any?, root: Any?) -> String? {
        for option in spec.options {
            if let value = text(option, item: item, root: root) { return value }
        }
        return nil
    }

    /// Replaces each `{path}` with its value. If any is missing, the whole template fails.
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

    // MARK: - Internals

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
