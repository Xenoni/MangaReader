import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Network pieces shared by imported sources (JSON and HTML).
enum SourceHTTP {
    /// Chapter identifier unique across the app. Many sites number chapters per manga
    /// ("c3"), so without the manga in front, two different mangas would clash when saving downloads.
    static func chapterID(raw: String, mangaID: String) -> String {
        "\(mangaID)::\(raw)"
    }

    /// The identifier as the site knows it (drops the manga prefix, if any).
    /// Chapters saved by earlier versions have no prefix and stay as they are.
    static func rawChapterID(_ id: String, mangaID: String) -> String {
        let prefix = "\(mangaID)::"
        return id.hasPrefix(prefix) ? String(id.dropFirst(prefix.count)) : id
    }

    /// For compound ids like `49/my-series`: besides `{idRaw}`, allows `{idRaw.1}` (what comes before
    /// the first slash), `{idRaw.2}`, etc. The same for `{id}`, `{mangaID}` and `{mangaIDRaw}`.
    static func addingSegments(to variables: [String: String]) -> [String: String] {
        var result = variables
        for name in ["id", "idRaw", "mangaID", "mangaIDRaw"] {
            guard let value = variables[name] else { continue }
            let segments = value.split(separator: "/", omittingEmptySubsequences: false)
            for (index, segment) in segments.enumerated() {
                result["\(name).\(index + 1)"] = String(segment)
            }
        }
        return result
    }

    /// Total attempts when the site answers 429 ("too many requests").
    static let maxRateLimitAttempts = 3

    /// Sends the request and fails with `.timeout` if it doesn't finish in time (total time, not between bytes).
    /// If the site answers 429, waits as asked (`Retry-After`) or a little longer on each attempt, and every
    /// other request to that site waits too, so as not to make things worse.
    static func send(
        _ request: URLRequest,
        client: HTTPClient,
        timeout: TimeInterval
    ) async throws -> (Data, URLResponse) {
        let host = request.url?.host ?? ""
        var attempt = 1
        while true {
            try await HostCooldown.shared.wait(for: host)
            let (data, response) = try await sendOnce(request, client: client, timeout: timeout)
            guard let http = response as? HTTPURLResponse, http.statusCode == 429, attempt < maxRateLimitAttempts else {
                try ResponseLimits.check(data, response, limit: ResponseLimits.sourceBytes)
                return (data, response)
            }
            await HostCooldown.shared.extend(host: host, seconds: retryDelay(after: http, attempt: attempt))
            attempt += 1
        }
    }

    /// Seconds to wait after a 429: what `Retry-After` says (between 1 and 10) or, if it says nothing,
    /// 2 s on the first attempt, 4 s on the second…
    static func retryDelay(after response: HTTPURLResponse, attempt: Int) -> TimeInterval {
        if let header = response.value(forHTTPHeaderField: "Retry-After"), let seconds = Double(header) {
            return min(max(seconds, 1), 10)
        }
        return min(Double(attempt) * 2, 10)
    }

    private static func sendOnce(
        _ request: URLRequest,
        client: HTTPClient,
        timeout: TimeInterval
    ) async throws -> (Data, URLResponse) {
        // Besides the countdown below, the request itself gets the timeout: that way it ends even if the
        // connection is stuck and doesn't respond to cancellation.
        var request = request
        request.timeoutInterval = timeout
        let limited = request
        return try await withThrowingTaskGroup(of: (Data, URLResponse).self) { group in
            group.addTask {
                do {
                    return try await client.data(for: limited)
                } catch let error as URLError where error.code == .timedOut {
                    throw SourceError.timeout
                }
            }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                throw SourceError.timeout
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else { throw SourceError.timeout }
            return first
        }
    }

    /// Joins with `baseURL` if relative, and only accepts https.
    static func absoluteURL(_ text: String, baseURL: String) -> URL? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.lowercased().hasPrefix("http") {
            var base = baseURL
            while base.hasSuffix("/") { base.removeLast() }
            value = base + (value.hasPrefix("/") ? value : "/" + value)
        }
        // Unencoded brackets and spaces break URL(string:) on some versions.
        value = value
            .replacingOccurrences(of: " ", with: "%20")
            .replacingOccurrences(of: "[", with: "%5B")
            .replacingOccurrences(of: "]", with: "%5D")
        guard let url = URL(string: value), url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty
        else { return nil }
        return url
    }
}

/// Per-site pause: when a site answers 429, the following requests to that same site wait.
actor HostCooldown {
    static let shared = HostCooldown()

    private var until: [String: Date] = [:]

    func wait(for host: String) async throws {
        while let end = until[host] {
            let remaining = end.timeIntervalSinceNow
            if remaining <= 0 {
                until[host] = nil
                return
            }
            try await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
        }
    }

    func extend(host: String, seconds: TimeInterval) {
        let end = Date().addingTimeInterval(seconds)
        if let current = until[host], current >= end { return }
        until[host] = end
    }
}
