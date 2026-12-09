import Foundation

/// Una fuente leída y validada, pendiente de guardar. Si ya tienes otra con el mismo `id`, la app
/// pide confirmación antes de reemplazarla: un archivo compartido podría usar el `id` de una fuente
/// tuya para apuntar a otros servidores.
public struct SourceImport: Sendable {
    public let definition: SourceDefinition
    /// La fuente importada que se reemplazaría, si existe.
    public let replacing: SourceDefinition?
    /// Contenido original del archivo, que es lo que se guarda.
    let data: Data

    public var needsConfirmation: Bool { replacing != nil }

    /// Servidores a los que se conectará la fuente nueva (los conocidos de antemano).
    public var hosts: [String] { definition.knownHosts }

    /// Si la fuente nueva se conecta a algún servidor al que la anterior no se conectaba.
    public var addsHosts: Bool {
        guard let replacing else { return false }
        return !Set(hosts).isSubset(of: Set(replacing.knownHosts))
    }

    /// Texto para el aviso de confirmación.
    public var replacementSummary: String {
        guard let replacing else { return "" }
        var lines = [
            "Ya tienes «\(replacing.name)» con el id «\(definition.id)». Si la reemplazas por «\(definition.name)», "
                + "lo que guardaste de ella se abrirá con la versión nueva.",
        ]
        if let old = replacing.version, let new = definition.version, old != new {
            lines.append("Versión: \(old) → \(new).")
        }
        if addsHosts {
            lines.append("⚠️ Cambian los servidores.\nAntes: \(Self.list(replacing.knownHosts))\nAhora: \(Self.list(hosts))")
        } else {
            lines.append("Servidores: \(Self.list(hosts))")
        }
        return lines.joined(separator: "\n\n")
    }

    private static func list(_ hosts: [String]) -> String {
        hosts.isEmpty ? "ninguno" : hosts.joined(separator: ", ")
    }
}

extension SourceDefinition {
    /// Servidores que aparecen en la definición: el de `baseURL` y los de las direcciones absolutas de
    /// cada petición. Las imágenes pueden venir de otros, que solo se conocen al leer las respuestas.
    public var knownHosts: [String] {
        var addresses = [baseURL, popular.url, chapters.url, pages.url]
        addresses += [popular.firstURL, search?.url, search?.firstURL].compactMap { $0 }
        let hosts = addresses.compactMap(Self.host(of:))
        return Array(Set(hosts)).sorted()
    }

    /// Host de una dirección https absoluta; las relativas (y las que llevan `{variables}` en el host) no cuentan.
    static func host(of address: String) -> String? {
        let text = address.trimmingCharacters(in: .whitespaces)
        guard let range = text.range(of: "^https://([^/?#:{}@]+)", options: [.regularExpression, .caseInsensitive])
        else { return nil }
        let host = text[range].dropFirst("https://".count).lowercased()
        return host.isEmpty ? nil : host
    }
}

extension SourceStore {
    /// Lee y valida un archivo sin guardarlo, y dice si reemplazaría a una fuente que ya tienes.
    public func prepare(_ data: Data) throws -> SourceImport {
        let definition = try SourceDefinition.decode(data)
        // Las que ya vienen en la app se activan en Ajustes; importarlas encima solo confundiría.
        guard !BuiltInSources.ids.contains(definition.id) else {
            throw SourceDefinitionError.reservedID(definition.id)
        }
        let existing = list().first { $0.id == definition.id }
        return SourceImport(definition: definition, replacing: existing, data: data)
    }
}
