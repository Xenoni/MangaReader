import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Guarda las portadas en disco para verlas sin conexión.
///
/// Solo se guardan las de mangas que te importan (biblioteca y descargados);
/// las del catálogo de Explorar se siguen cargando desde internet.
///
///     <root>/<fuente>_<manga>.jpg
public actor CoverStore {
    private let root: URL
    private let client: HTTPClient
    /// Descargas en curso, para no bajar dos veces la misma portada.
    private var inFlight: [String: Task<URL?, Never>] = [:]

    public init(root: URL, client: HTTPClient = URLSessionClient()) {
        self.root = root
        self.client = client
    }

    /// Carpeta por defecto: Application Support de la app.
    public static func defaultRoot() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("Covers", isDirectory: true)
    }

    // MARK: - Consulta

    /// Archivo local de la portada, o `nil` si todavía no se guardó.
    /// No toca la red ni espera al actor, así que se puede llamar desde la interfaz.
    public nonisolated func localURL(for manga: Manga) -> URL? {
        guard let url = fileURL(for: manga),
              FileManager.default.fileExists(atPath: url.path)
        else { return nil }
        return url
    }

    // MARK: - Guardado

    /// Guarda la portada si no estaba y devuelve el archivo local.
    /// Devuelve `nil` si el manga no tiene portada o la descarga falla.
    @discardableResult
    /// - Parameter headers: cabeceras que exige la fuente para servir imágenes (ver `Source.imageHeaders`).
    public func cache(_ manga: Manga, headers: [String: String] = [:]) async -> URL? {
        if let existing = localURL(for: manga) { return existing }
        guard let remote = manga.coverURL, let destination = fileURL(for: manga) else { return nil }

        let key = destination.lastPathComponent
        if let running = inFlight[key] {
            return await running.value
        }

        let client = self.client
        let root = self.root
        let task = Task<URL?, Never> {
            await Self.fetch(remote, to: destination, root: root, client: client, headers: headers)
        }
        inFlight[key] = task
        let result = await task.value
        inFlight[key] = nil
        return result
    }

    /// Borra las portadas de los mangas que ya no están en `keeping`.
    public func prune(keeping mangas: [Manga]) {
        let keep = Set(mangas.map { Self.stem(for: $0) })
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else {
            return
        }
        for entry in entries {
            let name = entry.deletingPathExtension().lastPathComponent
            if !keep.contains(name) {
                try? fm.removeItem(at: entry)
            }
        }
    }

    /// Espacio que ocupan las portadas guardadas.
    public func totalSizeBytes() -> Int64 {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else {
            return 0
        }
        return entries.reduce(Int64(0)) { total, url in
            let size = (try? fm.attributesOfItem(atPath: url.path))?[.size] as? NSNumber
            return total + (size?.int64Value ?? 0)
        }
    }

    public func removeAll() {
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: - Interno

    private nonisolated func fileURL(for manga: Manga) -> URL? {
        guard let remote = manga.coverURL else { return nil }
        let name = Self.stem(for: manga) + "." + Self.fileExtension(of: remote)
        return root.appendingPathComponent(name)
    }

    private static func stem(for manga: Manga) -> String {
        let raw = "\(manga.sourceID)_\(manga.id)"
        return String(raw.map { ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") ? $0 : "_" })
    }

    private static func fileExtension(of url: URL) -> String {
        let raw = url.pathExtension.lowercased()
        let isSafe = !raw.isEmpty && raw.count <= 5 && raw.allSatisfy { $0.isLetter || $0.isNumber }
        return isSafe ? raw : "jpg"
    }

    private static func fetch(
        _ remote: URL,
        to destination: URL,
        root: URL,
        client: HTTPClient,
        headers: [String: String]
    ) async -> URL? {
        do {
            var request = URLRequest(url: remote)
            request.setValue("MangaReaderPersonal/1.0", forHTTPHeaderField: "User-Agent")
            for (field, value) in headers {
                request.setValue(value, forHTTPHeaderField: field)
            }
            let (data, response) = try await client.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                return nil
            }
            guard !data.isEmpty else { return nil }
            try ResponseLimits.check(data, response, limit: ResponseLimits.coverBytes)

            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            #if canImport(Darwin)
            var folder = root
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? folder.setResourceValues(values)
            #endif
            try data.write(to: destination, options: .atomic)
            return destination
        } catch {
            return nil
        }
    }
}
