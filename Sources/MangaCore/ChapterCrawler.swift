import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Walks chapter lists spread over several pages, with retries. Shared by JSON and HTML sources.
enum ChapterCrawler {
    /// Pages requested at the same time.
    static let batchSize = 4
    /// Safety cap on pages per manga.
    static let maxPages = 200

    /// Requests pages `start`, `start + 1`… (in batches) up to `last`, or until one brings no new chapters:
    /// many sites answer a page that doesn't exist with the last one again, or with an empty list.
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

    /// A passing failure (timeout, 429, 5xx) must not sink the whole list: it is retried twice more,
    /// waiting a little between attempts.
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
