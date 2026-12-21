import Foundation

enum HostsRuleGroupID: String, CaseIterable, Identifiable, Codable, Sendable {
    case catalogAndCDN
    case pallasDiscovery
    case mobileAsset

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .catalogAndCDN: return "network.group.catalog.title"
        case .pallasDiscovery: return "network.group.pallas.title"
        case .mobileAsset: return "network.group.mobileasset.title"
        }
    }

    var descriptionKey: String {
        switch self {
        case .catalogAndCDN: return "network.group.catalog.desc"
        case .pallasDiscovery: return "network.group.pallas.desc"
        case .mobileAsset: return "network.group.mobileasset.desc"
        }
    }

    var isHighImpact: Bool {
        self == .mobileAsset
    }

    var isRecommendedPreset: Bool {
        switch self {
        case .catalogAndCDN, .pallasDiscovery:
            return true
        case .mobileAsset:
            return false
        }
    }

    var domains: [String] {
        switch self {
        case .catalogAndCDN:
            return [
                "swscan.apple.com",
                "swcdn.apple.com",
                "swdist.apple.com",
                "swquery.apple.com",
                "updates.cdn-apple.com",
                "updates-http.cdn-apple.com"
            ]
        case .pallasDiscovery:
            return [
                "gdmf.apple.com"
            ]
        case .mobileAsset:
            return [
                "mesu.apple.com",
                "xp.apple.com"
            ]
        }
    }
}

enum CustomDomainAddResult: Equatable, Sendable {
    case added(String)
    case alreadyInCustomList
    case alreadyCoveredByEnabledGroup
    case invalidFormat
}

struct NetworkBlockingState: Equatable, Sendable {
    var enabledGroups: Set<HostsRuleGroupID> = []
    var customDomains: [String] = []
    var flushDNSCache: Bool = true

    static let empty = NetworkBlockingState(
        enabledGroups: [],
        customDomains: [],
        flushDNSCache: true
    )

    static let recommendedBlocked = NetworkBlockingState(
        enabledGroups: [.catalogAndCDN, .pallasDiscovery],
        customDomains: [],
        flushDNSCache: true
    )

    /// Deduplicated, deterministically ordered list of all active domains to block.
    var activeDomains: [String] {
        var result: [String] = []
        var seen = Set<String>()

        for group in HostsRuleGroupID.allCases where enabledGroups.contains(group) {
            for domain in group.domains {
                let normalized = domain.lowercased()
                if seen.insert(normalized).inserted {
                    result.append(normalized)
                }
            }
        }

        for domain in customDomains {
            let normalized = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !normalized.isEmpty && seen.insert(normalized).inserted {
                result.append(normalized)
            }
        }

        return result
    }

    var activeDomainCount: Int {
        activeDomains.count
    }

    func isDomainCoveredByEnabledGroup(_ normalizedDomain: String) -> Bool {
        for group in enabledGroups {
            if group.domains.contains(where: { $0.caseInsensitiveCompare(normalizedDomain) == .orderedSame }) {
                return true
            }
        }
        return false
    }

    /// Returns 0 whenever the effective active domain set matches `other`, preventing phantom pending changes.
    func changedItemCount(comparedTo other: NetworkBlockingState) -> Int {
        let currentSet = Set(activeDomains)
        let otherSet = Set(other.activeDomains)
        guard currentSet != otherSet else { return 0 }

        var count = 0
        for group in HostsRuleGroupID.allCases {
            if enabledGroups.contains(group) != other.enabledGroups.contains(group) {
                count += 1
            }
        }

        let currentExtra = currentSet.subtracting(Self.domainsForGroups(enabledGroups))
        let otherExtra = otherSet.subtracting(Self.domainsForGroups(other.enabledGroups))
        if currentExtra != otherExtra {
            count += 1
        }

        return max(1, count)
    }

    private static func domainsForGroups(_ groups: Set<HostsRuleGroupID>) -> Set<String> {
        var set = Set<String>()
        for group in groups {
            for d in group.domains {
                set.insert(d.lowercased())
            }
        }
        return set
    }
}

enum DomainValidator {
    /// Validates a strict RFC-like hostname safe for `/etc/hosts` and shell-free generation.
    static func normalizeAndValidate(_ input: String) -> String? {
        var cleaned = input
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        if cleaned.hasPrefix("https://") {
            cleaned.removeFirst("https://".count)
        } else if cleaned.hasPrefix("http://") {
            cleaned.removeFirst("http://".count)
        }

        // Strip trailing slash only (reject paths/queries/ports to avoid silent misinterpretation)
        while cleaned.hasSuffix("/") {
            cleaned.removeLast()
        }

        guard !cleaned.isEmpty, cleaned.count <= 253, cleaned.contains(".") else {
            return nil
        }

        let labels = cleaned.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2 else { return nil }

        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-")
        for label in labels {
            guard !label.isEmpty, label.count <= 63 else { return nil }
            guard !label.hasPrefix("-"), !label.hasSuffix("-") else { return nil }
            guard label.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        }

        // TLD must contain at least one letter (reject raw IPv4 addresses like 1.2.3.4)
        if let tld = labels.last, tld.unicodeScalars.allSatisfy({ CharacterSet.decimalDigits.contains($0) }) {
            return nil
        }

        return cleaned
    }
}
