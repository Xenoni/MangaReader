import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Piezas de red que comparten las fuentes importadas (JSON y HTML).
enum SourceHTTP {
    /// Identificador de capítulo único en toda la app. Muchas webs numeran los capítulos por manga
    /// ("c3"), así que sin el manga delante dos mangas distintos chocarían al guardar descargas.
    static func chapterID(raw: String, mangaID: String) -> String {
        "\(mangaID)::\(raw)"
    }

    /// Identificador tal como lo conoce la web (quita el prefijo del manga, si lo tiene).
    /// Los capítulos guardados con versiones anteriores no llevan prefijo y quedan igual.
    static func rawChapterID(_ id: String, mangaID: String) -> String {
        let prefix = "\(mangaID)::"
        return id.hasPrefix(prefix) ? String(id.dropFirst(prefix.count)) : id
    }

    /// Para ids compuestos como `49/mi-serie`: además de `{idRaw}`, deja usar `{idRaw.1}` (lo que va antes
    /// de la primera barra), `{idRaw.2}`, etc. Lo mismo para `{id}`, `{mangaID}` y `{mangaIDRaw}`.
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

    /// Intentos totales cuando la web contesta 429 («demasiadas peticiones»).
    static let maxRateLimitAttempts = 3

    /// Envía la petición y falla con `.timeout` si no termina a tiempo (tiempo total, no entre datos).
    /// Si la web contesta 429, espera lo que pide (`Retry-After`) o un poco más en cada intento, y todas las
    /// demás peticiones a ese sitio esperan también, para no seguir empeorándolo.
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

    /// Segundos que hay que esperar tras un 429: lo que diga `Retry-After` (entre 1 y 10) o, si no dice nada,
    /// 2 s en el primer intento, 4 s en el segundo…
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
        // Además de la cuenta atrás de abajo, se lo pedimos a la propia petición: así termina aunque la
        // conexión esté atascada y no responda a la cancelación.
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

    /// Une con `baseURL` si es relativa y acepta solo https.
    static func absoluteURL(_ text: String, baseURL: String) -> URL? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.lowercased().hasPrefix("http") {
            var base = baseURL
            while base.hasSuffix("/") { base.removeLast() }
            value = base + (value.hasPrefix("/") ? value : "/" + value)
        }
        // Los corchetes y espacios sin codificar rompen URL(string:) en algunas versiones.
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

/// Pausa por sitio: cuando una web contesta 429, las peticiones siguientes a ese mismo sitio esperan.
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
