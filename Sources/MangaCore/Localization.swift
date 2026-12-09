import Foundation

/// User-facing text. English is the base language and every key is the English text itself;
/// translations live in `Resources/<language>.lproj/Localizable.strings` (a test checks that every
/// key used in the code is translated and keeps its placeholders).
///
/// The strings live in MangaCore because it is the only module built the same way by xtool and by
/// Xcode in CI (as a SwiftPM package with its own resource bundle).
public enum Localization {
    /// The text for `key` in the device's language, or `key` itself (English).
    public static func string(_ key: String) -> String {
        #if canImport(Darwin)
        return Bundle.module.localizedString(forKey: key, value: key, table: nil)
        #else
        // Linux only runs the tests: always English, so the results don't depend on the machine's locale.
        return key
        #endif
    }
}

/// Localized text: `L("Settings")`.
public func L(_ key: String) -> String {
    Localization.string(key)
}

/// Localized text with `String(format:)` placeholders: `L("Source “%@” imported.", name)`.
public func L(_ key: String, _ arguments: CVarArg...) -> String {
    String(format: Localization.string(key), locale: Locale.current, arguments: arguments)
}
