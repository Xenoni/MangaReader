import Foundation

/// Fuentes descritas por archivo que vienen incluidas en la app, además de MangaDex (que tiene su
/// propio código). Se activan y desactivan en Ajustes.
///
/// La versión pública no incluye ninguna: solo entraría aquí una fuente cuyo sitio permita
/// expresamente este uso. Cualquier otra se publica como archivo JSON aparte y se importa desde
/// Ajustes (ver `docs/FUENTES.md`).
public enum BuiltInSources {
    /// Fuentes incluidas, descritas por un archivo.
    public static let definitions: [SourceDefinition] = []

    /// Identificadores de todo lo que ya viene en la app, incluido MangaDex.
    public static var ids: Set<String> {
        Set(definitions.map(\.id)).union(["mangadex"])
    }
}
