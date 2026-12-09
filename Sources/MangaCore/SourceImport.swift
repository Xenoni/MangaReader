import Foundation

/// A source that was read and validated, waiting to be saved. If you already have one with the same
/// `id`, the app asks before replacing it: a shared file could use one of your sources' `id`
/// to point at other servers.
public struct SourceImport: Sendable {
    public let definition: SourceDefinition
    /// The imported source that would be replaced, if any.
    public let replacing: SourceDefinition?
    /// The file's original content, which is what gets saved.
    let data: Data

    public var needsConfirmation: Bool { replacing != nil }

    /// Servers the new source will connect to (the ones known in advance).
    public var hosts: [String] { definition.knownHosts }

    /// Whether the new source connects to a server the old one didn't.
    public var addsHosts: Bool {
        guard let replacing else { return false }
        return !Set(hosts).isSubset(of: Set(replacing.knownHosts))
    }

    /// Text for the confirmation prompt.
    public var replacementSummary: String {
        guard let replacing else { return "" }
        var lines = [
            L("You already have “%1$@” with the id “%2$@”. If you replace it with “%3$@”, what you saved from it will open with the new version.",
              replacing.name, definition.id, definition.name),
        ]
        if let old = replacing.version, let new = definition.version, old != new {
            lines.append(L("Version: %1$ld → %2$ld.", old, new))
        }
        if addsHosts {
            lines.append(L("⚠️ The servers change.\nBefore: %1$@\nNow: %2$@", Self.list(replacing.knownHosts), Self.list(hosts)))
        } else {
            lines.append(L("Servers: %@", Self.list(hosts)))
        }
        return lines.joined(separator: "\n\n")
    }

    private static func list(_ hosts: [String]) -> String {
        hosts.isEmpty ? L("none") : hosts.joined(separator: ", ")
    }
}

extension SourceDefinition {
    /// Servers that appear in the definition: the one in `baseURL` and those of each request's absolute
    /// addresses. Images may come from others, only known once the responses are read.
    public var knownHosts: [String] {
        var addresses = [baseURL, popular.url, chapters.url, pages.url]
        addresses += [popular.firstURL, search?.url, search?.firstURL].compactMap { $0 }
        let hosts = addresses.compactMap(Self.host(of:))
        return Array(Set(hosts)).sorted()
    }

    /// Host of an absolute https address; relative ones (and those with `{variables}` in the host) don't count.
    static func host(of address: String) -> String? {
        let text = address.trimmingCharacters(in: .whitespaces)
        guard let range = text.range(of: "^https://([^/?#:{}@]+)", options: [.regularExpression, .caseInsensitive])
        else { return nil }
        let host = text[range].dropFirst("https://".count).lowercased()
        return host.isEmpty ? nil : host
    }
}

extension SourceStore {
    /// Reads and validates a file without saving it, and tells whether it would replace a source you have.
    public func prepare(_ data: Data) throws -> SourceImport {
        let definition = try SourceDefinition.decode(data)
        // Included sources are turned on in Settings; importing over them would only confuse.
        guard !BuiltInSources.ids.contains(definition.id) else {
            throw SourceDefinitionError.reservedID(definition.id)
        }
        let existing = list().first { $0.id == definition.id }
        return SourceImport(definition: definition, replacing: existing, data: data)
    }
}
