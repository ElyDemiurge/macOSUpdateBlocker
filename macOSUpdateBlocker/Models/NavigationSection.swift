import Foundation

enum NavigationSection: String, CaseIterable, Identifiable, Hashable, Sendable {
    case overview
    case policy
    case network
    case badgeCache
    case profiles

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .overview: return "nav.overview"
        case .policy: return "nav.policy"
        case .network: return "nav.network"
        case .badgeCache: return "nav.badge_cache"
        case .profiles: return "nav.profiles"
        }
    }

    var systemImage: String {
        switch self {
        case .overview: return "shield.lefthalf.filled"
        case .policy: return "slider.horizontal.3"
        case .network: return "network.slash"
        case .badgeCache: return "bell.badge.slash"
        case .profiles: return "doc.badge.gearshape"
        }
    }
}
