import Foundation

/// Stores imported sources: one `<id>.json` file per source.
public struct SourceStore: Sendable {
    private let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// Default folder: the app's `Documents/Sources`.
    public static func defaultDirectory() -> URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("Sources", isDirectory: true)
    }

    /// Saved sources, sorted by name. Damaged or invalid files are ignored,
    /// and so are files of sources already included in the app.
    public func list() -> [SourceDefinition] {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
            return []
        }
        return files
            .filter { $0.pathExtension.lowercased() == "json" }
            .compactMap { file in
                guard let data = try? Data(contentsOf: file),
                      let definition = try? SourceDefinition.decode(data),
                      // The file name must match the id, so unrelated files aren't read.
                      file.deletingPathExtension().lastPathComponent == definition.id,
                      !BuiltInSources.ids.contains(definition.id)
                else { return nil }
                return definition
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Validates and saves a source. If another one has the same `id`, replaces it without asking:
    /// the app uses `prepare` + `save` to ask for confirmation first.
    @discardableResult
    public func add(_ data: Data) throws -> SourceDefinition {
        try save(try prepare(data))
    }

    /// Saves a source already validated with `prepare` (replaces the one with the same `id`).
    @discardableResult
    public func save(_ pending: SourceImport) throws -> SourceDefinition {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try pending.data.write(to: file(for: pending.definition.id), options: .atomic)
        } catch {
            throw SourceDefinitionError.cannotSave(error.localizedDescription)
        }
        return pending.definition
    }

    /// Deletes files of imported sources that later became included in the app.
    public func purgeBuiltIns() {
        for id in BuiltInSources.ids { remove(id: id) }
    }

    public func remove(id: String) {
        // The id is only used as a file name if it has the allowed form.
        guard id.range(of: "^[a-z0-9][a-z0-9-]{1,39}$", options: .regularExpression) != nil else { return }
        try? FileManager.default.removeItem(at: file(for: id))
    }

    private func file(for id: String) -> URL {
        directory.appendingPathComponent("\(id).json")
    }
}
