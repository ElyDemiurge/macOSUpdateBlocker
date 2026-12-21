import Foundation

struct DockBadgeState: Equatable, Sendable {
    let badgeCount: Int
    let rawDescription: String
    let badgeSources: [String]

    var hasBadge: Bool { badgeCount > 0 }

    init(badgeCount: Int, rawDescription: String, badgeSources: [String] = []) {
        self.badgeCount = badgeCount
        self.rawDescription = rawDescription
        self.badgeSources = badgeSources
    }

    static let clean = DockBadgeState(badgeCount: 0, rawDescription: "0", badgeSources: [])
}

struct CachedRecommendedUpdate: Identifiable, Equatable, Sendable {
    let id: String
    let displayName: String
    let displayVersion: String
}

struct SIPProtectedCacheEntry: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let path: String
    let modifiedAt: Date?
    let sizeBytes: Int64

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}

struct CachedInstallerItem: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let url: URL
    let sizeBytes: Int64
    let version: String?

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}
