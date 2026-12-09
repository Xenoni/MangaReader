import Foundation

/// Guarda las fuentes importadas: un archivo `<id>.json` por fuente.
public struct SourceStore: Sendable {
    private let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// Carpeta por defecto: `Documents/Sources` de la app.
    public static func defaultDirectory() -> URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("Sources", isDirectory: true)
    }

    /// Fuentes guardadas, ordenadas por nombre. Los archivos dañados o inválidos se ignoran,
    /// y también los de fuentes que ya vienen incluidas en la app.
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
                      // El nombre del archivo debe coincidir con el id, para no leer archivos ajenos.
                      file.deletingPathExtension().lastPathComponent == definition.id,
                      !BuiltInSources.ids.contains(definition.id)
                else { return nil }
                return definition
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Valida y guarda una fuente. Si ya había otra con el mismo `id`, la reemplaza sin preguntar:
    /// la app usa `prepare` + `save` para pedir confirmación antes.
    @discardableResult
    public func add(_ data: Data) throws -> SourceDefinition {
        try save(try prepare(data))
    }

    /// Guarda una fuente ya validada con `prepare` (reemplaza la que tenga su mismo `id`).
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

    /// Borra los archivos de fuentes importadas que luego pasaron a venir incluidas en la app.
    public func purgeBuiltIns() {
        for id in BuiltInSources.ids { remove(id: id) }
    }

    public func remove(id: String) {
        // El id solo se usa como nombre de archivo si tiene la forma permitida.
        guard id.range(of: "^[a-z0-9][a-z0-9-]{1,39}$", options: .regularExpression) != nil else { return }
        try? FileManager.default.removeItem(at: file(for: id))
    }

    private func file(for id: String) -> URL {
        directory.appendingPathComponent("\(id).json")
    }
}
