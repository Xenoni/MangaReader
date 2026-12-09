import XCTest
@testable import MangaCore

/// English is the base language and the keys are the English text itself. These checks keep the
/// Spanish table in step with the code: every `L("…")` key is translated, with the same format
/// specifiers, and the table has no stale keys or syntax errors.
final class LocalizationTests: XCTestCase {
    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// Keys used in the code: the string literal passed to `L(`.
    private func keysInCode() throws -> [String: String] {
        let sources = Self.root.appendingPathComponent("Sources")
        let pattern = try NSRegularExpression(pattern: #"\bL\("((?:[^"\\]|\\.)*)""#)
        var keys: [String: String] = [:]
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)!
        for case let file as URL in files where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            let range = NSRange(text.startIndex..., in: text)
            for match in pattern.matches(in: text, range: range) {
                let literal = String(text[Range(match.range(at: 1), in: text)!])
                XCTAssertFalse(literal.contains(#"\("#),
                               "Interpolation inside L() can't be translated: \(literal) (\(file.lastPathComponent))")
                keys[Self.unescape(literal)] = file.lastPathComponent
            }
        }
        return keys
    }

    /// Parses a `.strings` table, failing on any line that isn't a comment, blank or `"key" = "value";`.
    private func table(_ language: String) throws -> [String: String] {
        let url = Self.root.appendingPathComponent("Sources/MangaCore/Resources/\(language).lproj/Localizable.strings")
        let text = try String(contentsOf: url, encoding: .utf8)
        let entry = try NSRegularExpression(pattern: #"^"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)";\s*$"#)
        var result: [String: String] = [:]
        var inComment = false
        for (number, raw) in text.components(separatedBy: "\n").enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if inComment {
                if line.contains("*/") { inComment = false }
                continue
            }
            if line.isEmpty || line.hasPrefix("//") { continue }
            if line.hasPrefix("/*") {
                if !line.contains("*/") { inComment = true }
                continue
            }
            let range = NSRange(line.startIndex..., in: line)
            guard let match = entry.firstMatch(in: line, range: range) else {
                XCTFail("\(language).lproj line \(number + 1) isn't valid: \(line)")
                continue
            }
            let key = Self.unescape(String(line[Range(match.range(at: 1), in: line)!]))
            let value = Self.unescape(String(line[Range(match.range(at: 2), in: line)!]))
            XCTAssertNil(result[key], "\(language).lproj repeats the key: \(key)")
            result[key] = value
        }
        return result
    }

    private static func unescape(_ literal: String) -> String {
        var out = ""
        var escaping = false
        for character in literal {
            if escaping {
                switch character {
                case "n": out.append("\n")
                case "t": out.append("\t")
                default: out.append(character)
                }
                escaping = false
            } else if character == "\\" {
                escaping = true
            } else {
                out.append(character)
            }
        }
        return out
    }

    /// Format specifiers by argument type, ignoring positions (`%1$@` and `%@` both count as `@`).
    private static func specifiers(_ text: String) -> [String] {
        let pattern = try! NSRegularExpression(pattern: #"%(?:\d+\$)?(l{0,2}[@dDuUxXoOfeEgGcCsSp]|%)"#)
        let range = NSRange(text.startIndex..., in: text)
        return pattern.matches(in: text, range: range)
            .map { String(text[Range($0.range(at: 1), in: text)!]) }
            .filter { $0 != "%" }
            .sorted()
    }

    func testEverySpanishKeyMatchesTheCode() throws {
        let code = try keysInCode()
        let spanish = try table("es")
        XCTAssertGreaterThan(code.count, 100)

        for (key, file) in code.sorted(by: { $0.key < $1.key }) {
            guard let value = spanish[key] else {
                XCTFail("Missing Spanish translation for \"\(key)\" (\(file))")
                continue
            }
            XCTAssertEqual(Self.specifiers(key), Self.specifiers(value),
                           "Format specifiers differ for \"\(key)\"")
        }
        for key in spanish.keys.sorted() where code[key] == nil {
            XCTFail("Spanish key not used in the code: \"\(key)\"")
        }
    }

    func testEnglishTableParses() throws {
        _ = try table("en")
    }

    func testLinuxFallsBackToTheEnglishKey() {
        #if !canImport(Darwin)
        XCTAssertEqual(L("Settings"), "Settings")
        XCTAssertEqual(L("Ch. %@", "12"), "Ch. 12")
        #endif
    }
}
