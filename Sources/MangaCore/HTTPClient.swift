import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Abstracción mínima de red, para poder sustituirla por un mock en los tests.
public protocol HTTPClient: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

/// Implementación real basada en URLSession.
public struct URLSessionClient: HTTPClient {
    private let session: URLSession

    public init(session: URLSession = .cookieless) {
        self.session = session
    }

    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await session.data(for: request)
    }
}

extension URLSessionClient {
    /// Sesión propia para hablar con las fuentes (listas, capítulos, páginas de lectura). Va aparte de la
    /// de las imágenes para que unas peticiones atascadas no bloqueen a las otras, y limita las conexiones
    /// a un mismo sitio para no parecer un ataque (varias webs frenan o cortan al que pide demasiado de golpe).
    public static let sources: URLSessionClient = {
        let configuration = URLSessionConfiguration.cookieless()
        configuration.httpMaximumConnectionsPerHost = 3
        configuration.timeoutIntervalForRequest = 20
        return URLSessionClient(session: URLSession(configuration: configuration))
    }()
}

public extension URLSessionConfiguration {
    /// Configuración sin cookies: no se guardan ni se envían. Con cookies compartidas, un sitio podría
    /// dejar una que luego viajara en las peticiones de otra fuente al mismo dominio, y seguirte de una
    /// fuente a otra. Las fuentes no tienen sesión de usuario, así que no las necesitan (la prueba con
    /// `curl` de docs/FUENTES.md tampoco las usa).
    static func cookieless() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.default
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        return configuration
    }
}

public extension URLSession {
    /// Sesión compartida sin cookies, en lugar de `URLSession.shared`. La usan las imágenes, las
    /// descargas y la importación de fuentes.
    static let cookieless = URLSession(configuration: .cookieless())
}

public enum SourceError: Error, Equatable {
    case invalidURL
    case badStatus(Int)
    case decoding(String)
    case notFound
    case timeout
    /// La respuesta supera el tamaño máximo que la app acepta para ese tipo de petición.
    case tooLarge
}

/// Tamaños máximos de las respuestas. Se comprueban antes de leerlas o guardarlas, para que
/// un sitio (o una fuente importada) no pueda agotar la memoria o el espacio con un archivo enorme.
public enum ResponseLimits {
    /// Páginas HTML y respuestas JSON de las fuentes.
    public static let sourceBytes = 16 * 1024 * 1024
    /// Cada imagen de un capítulo descargado.
    public static let pageImageBytes = 32 * 1024 * 1024
    /// Cada portada.
    public static let coverBytes = 8 * 1024 * 1024

    /// Lanza `.tooLarge` si el servidor anunció o mandó más de `limit` bytes.
    public static func check(_ data: Data, _ response: URLResponse, limit: Int) throws {
        if response.expectedContentLength > Int64(limit) || data.count > limit {
            throw SourceError.tooLarge
        }
    }
}

extension SourceError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "La dirección de la fuente no es válida."
        case .badStatus(let code):
            if code == 403 || code == 503 {
                return "La fuente respondió con un error (código \(code)). Puede que el sitio bloquee a las apps."
            }
            if code == 429 {
                return "La fuente está recibiendo demasiadas peticiones (código 429). Espera un momento y reintenta."
            }
            return "La fuente respondió con un error (código \(code))."
        case .decoding(let detail):
            return detail
        case .notFound:
            return "No se encontró. Si era de una fuente importada, puede que ya no esté instalada."
        case .timeout:
            return "La fuente no respondió a tiempo. Puede estar caída o ir muy lenta; inténtalo más tarde."
        case .tooLarge:
            return "La fuente mandó un archivo demasiado grande y se descartó."
        }
    }
}
