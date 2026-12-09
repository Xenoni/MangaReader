import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Recorrido de capítulos repartidos en varias páginas y reintentos, compartido por las fuentes
/// de tipo JSON y HTML.
enum ChapterCrawler {
    /// Páginas que se piden a la vez.
    static let batchSize = 4
    /// Tope de seguridad de páginas por manga.
    static let maxPages = 200

    /// Pide las páginas `start`, `start + 1`… (por lotes) hasta `last` o hasta que una no aporta capítulos
    /// nuevos: muchas webs, al pedir una página que no existe, devuelven la última repetida o una lista vacía.
    static func crawl(
        from start: Int = 1,
        through last: Int = ChapterCrawler.maxPages,
        load: @escaping @Sendable (Int) async throws -> [Chapter]
    ) async throws -> [Chapter] {
        var result: [Chapter] = []
        var seen = Set<String>()
        var next = start
        let end = min(last, maxPages)

        while next <= end {
            try Task.checkCancellation()
            let numbers = Array(next..<min(next + batchSize, end + 1))
            let batch = try await withThrowingTaskGroup(of: (Int, [Chapter]).self) { group -> [Int: [Chapter]] in
                for number in numbers {
                    group.addTask { (number, try await load(number)) }
                }
                var loaded: [Int: [Chapter]] = [:]
                for try await (number, chapters) in group { loaded[number] = chapters }
                return loaded
            }

            var reachedTheEnd = false
            for number in numbers {
                let fresh = (batch[number] ?? []).filter { seen.insert($0.id).inserted }
                if fresh.isEmpty {
                    reachedTheEnd = true
                    break
                }
                result += fresh
            }
            if reachedTheEnd { break }
            next += batchSize
        }
        return result
    }

    /// Un fallo pasajero (tiempo agotado, 429, 5xx) no debe tumbar toda la lista: se reintenta dos
    /// veces más, esperando un poco entre intentos.
    static func withRetries<T>(_ operation: () async throws -> T) async throws -> T {
        var attempt = 1
        while true {
            do {
                return try await operation()
            } catch {
                if error is CancellationError || attempt >= 3 || !isTemporary(error) { throw error }
                try await Task.sleep(nanoseconds: UInt64(attempt) * 800_000_000)
                attempt += 1
            }
        }
    }

    static func isTemporary(_ error: Error) -> Bool {
        if let source = error as? SourceError {
            switch source {
            case .timeout: return true
            case .badStatus(let code): return code == 429 || code >= 500
            default: return false
            }
        }
        return error is URLError
    }
}
