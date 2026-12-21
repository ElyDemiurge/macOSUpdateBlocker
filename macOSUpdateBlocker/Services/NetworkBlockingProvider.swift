import Foundation

/// Extensible protocol for network-level update blocking.
/// Currently backed by `/etc/hosts`; designed so a future `NetworkExtension` provider can be plugged in cleanly.
protocol NetworkBlockingProvider: Sendable {
    var providerName: String { get }
    func readCurrentState() throws -> NetworkBlockingState
    func previewManagedConfiguration(for state: NetworkBlockingState) -> String
}

enum HostsFileError: LocalizedError, Sendable {
    case unreadableHostsFile(String)

    var errorDescription: String? {
        switch self {
        case .unreadableHostsFile(let detail):
            return "Unable to safely read /etc/hosts (\(detail)). Refusing to overwrite."
        }
    }
}

struct HostsFileBlockingProvider: NetworkBlockingProvider {
    static let hostsFilePath = "/etc/hosts"
    static let startMarker = "# >>> macOSUpdateBlocker Managed Start >>>"
    static let endMarker = "# <<< macOSUpdateBlocker Managed End <<<"

    let providerName = "HostsFile"
    private let hostsPath: String

    init(hostsPath: String = HostsFileBlockingProvider.hostsFilePath) {
        self.hostsPath = hostsPath
    }

    /// Reads `/etc/hosts` with UTF-8 first, falling back to ISO-Latin-1 for legacy comments.
    /// Always throws on read failure so callers never overwrite `/etc/hosts` with empty content.
    func readRawHostsFile() throws -> String {
        do {
            let data = try Data(contentsOf: URL(fileURLWithPath: hostsPath))
            if let utf8 = String(data: data, encoding: .utf8) {
                return utf8
            }
            if let latin1 = String(data: data, encoding: .isoLatin1) {
                return latin1
            }
            throw HostsFileError.unreadableHostsFile("unsupported text encoding")
        } catch let error as HostsFileError {
            throw error
        } catch {
            throw HostsFileError.unreadableHostsFile(error.localizedDescription)
        }
    }

    func readCurrentState() throws -> NetworkBlockingState {
        let content = try readRawHostsFile()
        return Self.parseState(from: content)
    }

    func previewManagedConfiguration(for state: NetworkBlockingState) -> String {
        Self.renderManagedBlock(for: state.activeDomains)
    }

    // MARK: - Pure Static Parsing & Rendering (Unit-Testable)

    static func parseState(from hostsContent: String) -> NetworkBlockingState {
        let domains = extractManagedDomains(from: hostsContent)
        let domainSet = Set(domains)

        var enabledGroups = Set<HostsRuleGroupID>()
        var coveredByGroups = Set<String>()

        for group in HostsRuleGroupID.allCases {
            let groupDomains = Set(group.domains.map { $0.lowercased() })
            if !groupDomains.isEmpty && groupDomains.isSubset(of: domainSet) {
                enabledGroups.insert(group)
                coveredByGroups.formUnion(groupDomains)
            }
        }

        let customDomains = domains.filter { !coveredByGroups.contains($0) }

        return NetworkBlockingState(
            enabledGroups: enabledGroups,
            customDomains: customDomains,
            flushDNSCache: true
        )
    }

    static func extractManagedDomains(from hostsContent: String) -> [String] {
        let lines = splitNormalizedLines(hostsContent)
        var domains: [String] = []
        var seen = Set<String>()

        var index = 0
        while index < lines.count {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            if trimmed == startMarker,
               let endIndex = findMatchingEndMarker(in: lines, startingAfter: index) {
                for innerIdx in (index + 1)..<endIndex {
                    let innerTrimmed = lines[innerIdx].trimmingCharacters(in: .whitespaces)
                    guard !innerTrimmed.isEmpty, !innerTrimmed.hasPrefix("#") else { continue }

                    let parts = innerTrimmed.split(whereSeparator: { $0 == " " || $0 == "\t" })
                    guard parts.count >= 2 else { continue }
                    let ip = parts[0]
                    guard ip == "0.0.0.0" || ip == "::0" || ip == "127.0.0.1" || ip == "::" else {
                        continue
                    }

                    for hostPart in parts.dropFirst() {
                        if hostPart.hasPrefix("#") { break }
                        if let valid = DomainValidator.normalizeAndValidate(String(hostPart)),
                           seen.insert(valid).inserted {
                            domains.append(valid)
                        }
                    }
                }
                index = endIndex + 1
            } else {
                index += 1
            }
        }

        return domains
    }

    static func renderManagedBlock(for domains: [String]) -> String {
        var normalized: [String] = []
        var seen = Set<String>()
        for domain in domains {
            if let valid = DomainValidator.normalizeAndValidate(domain),
               seen.insert(valid).inserted {
                normalized.append(valid)
            }
        }

        guard !normalized.isEmpty else { return "" }

        var lines: [String] = [
            startMarker,
            "# Managed by macOS UpdateBlocker — do not edit manually inside this block."
        ]

        for domain in normalized {
            lines.append("0.0.0.0 \(domain)")
            lines.append("::0 \(domain)")
        }

        lines.append(endMarker)
        return lines.joined(separator: "\n")
    }

    /// Safely inserts, updates, or cleanly removes ONLY matched managed blocks while preserving all user content verbatim.
    static func applyManagedBlock(to originalContent: String, domains: [String]) -> String {
        let cleanedOriginal = removeManagedBlock(from: originalContent)
        let newBlock = renderManagedBlock(for: domains)

        if newBlock.isEmpty {
            return cleanedOriginal.hasSuffix("\n") || cleanedOriginal.isEmpty
                ? cleanedOriginal
                : cleanedOriginal + "\n"
        }

        let trimmedRight = cleanedOriginal.replacingOccurrences(
            of: "\n+$",
            with: "",
            options: .regularExpression
        )

        if trimmedRight.isEmpty {
            return newBlock + "\n"
        }

        return trimmedRight + "\n\n" + newBlock + "\n"
    }

    /// Removes only properly paired `startMarker ... endMarker` blocks.
    /// If an orphaned `startMarker` or `endMarker` exists without a match, removes only the stray marker line
    /// so user entries below it are NEVER accidentally deleted.
    static func removeManagedBlock(from hostsContent: String) -> String {
        let lines = splitNormalizedLines(hostsContent)
        var output: [String] = []

        var index = 0
        while index < lines.count {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            if trimmed == startMarker {
                if let endIndex = findMatchingEndMarker(in: lines, startingAfter: index) {
                    index = endIndex + 1
                } else {
                    // Orphaned start marker without matching end marker: drop marker only, keep user lines!
                    index += 1
                }
            } else if trimmed == endMarker {
                // Orphaned end marker: drop marker only.
                index += 1
            } else {
                output.append(lines[index])
                index += 1
            }
        }

        // Trim trailing empty lines introduced by removed blocks, keeping a single trailing newline.
        while output.last?.trimmingCharacters(in: .whitespaces).isEmpty == true {
            output.removeLast()
        }

        guard !output.isEmpty else { return "" }
        return output.joined(separator: "\n") + "\n"
    }

    private static func splitNormalizedLines(_ content: String) -> [String] {
        let normalized = content
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        return normalized.components(separatedBy: "\n")
    }

    private static func findMatchingEndMarker(in lines: [String], startingAfter startIndex: Int) -> Int? {
        guard startIndex + 1 < lines.count else { return nil }
        for i in (startIndex + 1)..<lines.count {
            let trimmed = lines[i].trimmingCharacters(in: .whitespaces)
            if trimmed == endMarker {
                return i
            }
            if trimmed == startMarker {
                // Another start marker encountered before an end marker: first one was orphaned.
                return nil
            }
        }
        return nil
    }
}
