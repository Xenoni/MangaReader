import Foundation

/// Decide qué capítulos conviene encolar para descargar. Lógica pura, sin red ni disco.
///
/// Todas las listas de capítulos van en orden de lectura (del más antiguo al más nuevo).
public enum DownloadPlanner {
    /// Capítulos que todavía se pueden descargar: ni descargados ni ya en cola.
    /// - Parameters:
    ///   - unavailable: IDs de capítulos que se deben saltar (descargados o en curso).
    ///   - readIDs: capítulos leídos; solo se usan si `unreadOnly` es `true`.
    ///   - limit: máximo de capítulos a devolver (`nil` = todos).
    public static func pending(
        in chapters: [Chapter],
        excluding unavailable: Set<String>,
        readIDs: Set<String> = [],
        unreadOnly: Bool = false,
        limit: Int? = nil
    ) -> [Chapter] {
        let result = chapters.filter { chapter in
            !unavailable.contains(chapter.id) && !(unreadOnly && readIDs.contains(chapter.id))
        }
        guard let limit else { return result }
        return Array(result.prefix(max(0, limit)))
    }

    /// El capítulo `chapterID` y todos los siguientes (más nuevos) que se pueden descargar.
    /// Devuelve una lista vacía si el capítulo no está en `chapters`.
    public static func fromChapter(
        _ chapterID: String,
        in chapters: [Chapter],
        excluding unavailable: Set<String>
    ) -> [Chapter] {
        guard let start = chapters.firstIndex(where: { $0.id == chapterID }) else { return [] }
        return chapters[start...].filter { !unavailable.contains($0.id) }
    }

    /// De una selección de IDs, los capítulos que se pueden descargar, en orden de lectura.
    public static func selected(
        _ ids: Set<String>,
        in chapters: [Chapter],
        excluding unavailable: Set<String>
    ) -> [Chapter] {
        chapters.filter { ids.contains($0.id) && !unavailable.contains($0.id) }
    }
}

/// Lleva la cuenta de una tanda de descargas para calcular un único progreso global.
/// Una tanda empieza al encolar el primer capítulo y termina cuando no queda ninguno.
public struct DownloadBatch: Equatable, Sendable {
    /// Cómo terminó un capítulo de la tanda.
    public enum Outcome: Sendable {
        case succeeded, failed, cancelled
    }

    public private(set) var total = 0
    public private(set) var finished = 0
    public private(set) var succeeded = 0
    public private(set) var failed = 0

    public init() {}

    public var isFinished: Bool { total > 0 && finished >= total }
    public var remaining: Int { max(0, total - finished) }

    /// Se encola un capítulo.
    public mutating func add() {
        total += 1
    }

    /// Un capítulo terminó, falló o se canceló.
    public mutating func complete(_ outcome: Outcome = .succeeded) {
        guard finished < total else { return }
        finished += 1
        switch outcome {
        case .succeeded: succeeded += 1
        case .failed: failed += 1
        case .cancelled: break
        }
    }

    public mutating func reset() {
        total = 0
        finished = 0
        succeeded = 0
        failed = 0
    }

    /// Texto para la notificación de fin de tanda, o `nil` si no hay nada que contar
    /// (por ejemplo, si todo se canceló).
    public var summary: String? {
        func chapters(_ count: Int) -> String { count == 1 ? "1 capítulo" : "\(count) capítulos" }
        switch (succeeded, failed) {
        case (0, 0):
            return nil
        case (let ok, 0):
            return ok == 1 ? "Se descargó 1 capítulo" : "Se descargaron \(ok) capítulos"
        case (0, let bad):
            return "No se pudo descargar \(chapters(bad))"
        case (let ok, let bad):
            return "Se descargaron \(chapters(ok)) y \(bad == 1 ? "1 falló" : "\(bad) fallaron")"
        }
    }

    /// Progreso global entre 0 y 1.
    /// - Parameter inFlight: fracción (0...1) de cada capítulo que sigue en cola o descargándose.
    public func fraction(inFlight: [Double]) -> Double {
        guard total > 0 else { return 0 }
        let partial = inFlight.reduce(0) { $0 + min(1, max(0, $1)) }
        return min(1, max(0, (Double(finished) + partial) / Double(total)))
    }
}
