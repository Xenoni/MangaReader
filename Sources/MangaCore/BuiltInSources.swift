import Foundation

/// File-described sources included in the app, besides MangaDex (which has its own code). They are
/// turned on and off in Settings.
///
/// The public app includes none: a source only belongs here if its site explicitly allows this use.
/// Any other source is published as a separate JSON file and imported from Settings
/// (see `docs/SOURCES.md`).
public enum BuiltInSources {
    /// Included sources, described by a file.
    public static let definitions: [SourceDefinition] = []

    /// IDs of everything included in the app, MangaDex too.
    public static var ids: Set<String> {
        Set(definitions.map(\.id)).union(["mangadex"])
    }
}
