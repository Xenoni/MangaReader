import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Minimal network abstraction, so tests can swap in a mock.
public protocol HTTPClient: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

/// The real implementation, on top of URLSession.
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
    /// Session for talking to sources (lists, chapters, reader pages). It is separate from the images'
    /// so stuck requests of one kind don't block the other, and it limits connections to one site so it
    /// doesn't look like an attack (several sites slow down or cut off clients that ask too much at once).
    public static let sources: URLSessionClient = {
        let configuration = URLSessionConfiguration.cookieless()
        configuration.httpMaximumConnectionsPerHost = 3
        configuration.timeoutIntervalForRequest = 20
        return URLSessionClient(session: URLSession(configuration: configuration))
    }()
}

public extension URLSessionConfiguration {
    /// Configuration without cookies: none are stored or sent. With shared cookies, a site could set one
    /// that then travels with another source's requests to the same domain, and follow you from one
    /// source to another. Sources have no user session, so they don't need cookies (the `curl` test in
    /// docs/SOURCES.md doesn't use them either).
    static func cookieless() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.default
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        return configuration
    }
}

public extension URLSession {
    /// Shared session without cookies, used instead of `URLSession.shared` by images, downloads
    /// and source imports.
    static let cookieless = URLSession(configuration: .cookieless())
}

public enum SourceError: Error, Equatable {
    case invalidURL
    case badStatus(Int)
    case decoding(String)
    case notFound
    case timeout
    /// The response is larger than the app accepts for that kind of request.
    case tooLarge
}

/// Maximum response sizes, checked before a response is parsed or saved, so a site (or an imported
/// source) can't exhaust memory or storage with a huge file.
public enum ResponseLimits {
    /// Sources' HTML pages and JSON responses.
    public static let sourceBytes = 16 * 1024 * 1024
    /// Each image of a downloaded chapter.
    public static let pageImageBytes = 32 * 1024 * 1024
    /// Each cover.
    public static let coverBytes = 8 * 1024 * 1024

    /// Throws `.tooLarge` if the server announced or sent more than `limit` bytes.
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
            return L("The source's address isn't valid.")
        case .badStatus(let code):
            if code == 403 || code == 503 {
                return L("The source answered with an error (code %ld). The site may be blocking apps.", code)
            }
            if code == 429 {
                return L("The source is getting too many requests (code 429). Wait a moment and try again.")
            }
            return L("The source answered with an error (code %ld).", code)
        case .decoding(let detail):
            return detail
        case .notFound:
            return L("Not found. If it came from an imported source, the source may no longer be installed.")
        case .timeout:
            return L("The source didn't answer in time. It may be down or very slow; try again later.")
        case .tooLarge:
            return L("The source sent a file that was too large, and it was discarded.")
        }
    }
}
