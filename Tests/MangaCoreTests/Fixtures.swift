import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import MangaCore

/// Respuestas de ejemplo de la API de MangaDex, guardadas como texto.
/// Cuando una fuente se rompa, pega aquí la respuesta real nueva y ajusta el parser.
enum Fixtures {
    static let mangaList = #"""
    {
      "result": "ok",
      "response": "collection",
      "data": [
        {
          "id": "m1",
          "type": "manga",
          "attributes": {
            "title": { "ja-ro": "Hoshi no Ko" },
            "description": { "en": "A story." },
            "status": "ongoing"
          },
          "relationships": [
            { "id": "a1", "type": "author" },
            { "id": "c1", "type": "cover_art", "attributes": { "fileName": "cover1.jpg" } }
          ]
        },
        {
          "id": "m2",
          "type": "manga",
          "attributes": {
            "title": { "en": "Second" },
            "description": [],
            "status": null
          },
          "relationships": []
        }
      ],
      "limit": 24,
      "offset": 0,
      "total": 2
    }
    """#

    static let mangaOne = #"""
    {
      "result": "ok",
      "response": "entity",
      "data": {
        "id": "m1",
        "type": "manga",
        "attributes": {
          "title": { "en": "Test" },
          "description": [],
          "availableTranslatedLanguages": ["ru", "en", "pt-br", "es-la", null],
          "status": "ongoing"
        },
        "relationships": []
      }
    }
    """#

    static let chapterFeed = #"""
    {
      "result": "ok",
      "response": "collection",
      "data": [
        {
          "id": "ch1",
          "type": "chapter",
          "attributes": {
            "volume": "1",
            "chapter": "1",
            "title": "Inicio",
            "translatedLanguage": "es-la",
            "publishAt": "2022-01-01T00:00:00+00:00",
            "externalUrl": null
          }
        },
        {
          "id": "ch2",
          "type": "chapter",
          "attributes": {
            "volume": null,
            "chapter": "1.5",
            "title": null,
            "translatedLanguage": "es-la",
            "publishAt": "2022-01-08T00:00:00+00:00",
            "externalUrl": null
          }
        },
        {
          "id": "ch3",
          "type": "chapter",
          "attributes": {
            "volume": null,
            "chapter": null,
            "title": "Externo",
            "translatedLanguage": "en",
            "publishAt": "2022-01-09T00:00:00+00:00",
            "externalUrl": "https://example.com/read"
          }
        }
      ],
      "limit": 100,
      "offset": 0,
      "total": 3
    }
    """#

    static let atHome = #"""
    {
      "result": "ok",
      "baseUrl": "https://cdn.example.org",
      "chapter": {
        "hash": "abc",
        "data": ["1.png", "2.png"],
        "dataSaver": ["1s.jpg", "2s.jpg"]
      }
    }
    """#
}

/// Cliente de red falso: devuelve lo que le indiques, sin tocar internet.
struct MockClient: HTTPClient {
    let handler: @Sendable (URLRequest) throws -> (Data, Int)

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let (data, status) = try handler(request)
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://example.org")!,
            statusCode: status,
            httpVersion: nil,
            headerFields: nil
        )!
        return (data, response)
    }

    static func returning(_ json: String, status: Int = 200) -> MockClient {
        MockClient { _ in (Data(json.utf8), status) }
    }
}
