import AppKit
import Foundation

enum BadgeServiceError: LocalizedError, Sendable {
    case commandFailed(command: String, code: Int32, stderr: String)
    case tccProtected

    var errorDescription: String? {
        switch self {
        case .commandFailed(let command, let code, let stderr):
            let detail = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            if detail.isEmpty {
                return "\(command) failed (exit code \(code))."
            }
            return "\(command) failed (exit code \(code)): \(detail)"
        case .tccProtected:
            return "macOS App Data protection blocked unprivileged write to System Settings preferences."
        }
    }
}

struct BadgeAndCacheService: Sendable {

    static let macSoftwareUpdateAssetXMLPath =
        "/System/Library/AssetsV2/com_apple_MobileAsset_MacSoftwareUpdate/com_apple_MobileAsset_MacSoftwareUpdate.xml"
    static let libraryUpdatesPath = "/Library/Updates"

    static var userSystemPreferencesPlistPath: String {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/com.apple.systempreferences.plist")
            .path
    }

    static var userSoftwareUpdatePlistPath: String {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/com.apple.SoftwareUpdate.plist")
            .path
    }

    func readDockBadgeState() -> DockBadgeState {
        let domain = "com.apple.systempreferences" as CFString
        let key = "AttentionPrefBundleIDs" as CFString
        CFPreferencesAppSynchronize(domain)

        let value: Any?
        if let cfVal = CFPreferencesCopyAppValue(key, domain) {
            value = cfVal
        } else if let data = FileManager.default.contents(atPath: Self.userSystemPreferencesPlistPath),
                  let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            value = dict["AttentionPrefBundleIDs"]
        } else {
            value = nil
        }

        guard let value else {
            return .clean
        }

        if let number = value as? NSNumber {
            let count = max(0, number.intValue)
            return DockBadgeState(badgeCount: count, rawDescription: "\(count)")
        }

        if let dict = value as? [String: Any] {
            var total = 0
            var sources: [String] = []
            for (bundleID, v) in dict {
                if let n = v as? NSNumber, n.intValue > 0 {
                    total += n.intValue
                    sources.append(bundleID)
                } else if let b = v as? Bool, b {
                    total += 1
                    sources.append(bundleID)
                }
            }
            return DockBadgeState(
                badgeCount: max(0, total),
                rawDescription: sources.isEmpty ? "0" : "\(total) (\(sources.joined(separator: ", ")))",
                badgeSources: sources.sorted()
            )
        }

        return DockBadgeState(badgeCount: 0, rawDescription: String(describing: value))
    }

    func readCachedRecommendedUpdates() -> [CachedRecommendedUpdate] {
        let domain = SoftwareUpdateService.softwareUpdateDomain as CFString
        CFPreferencesSynchronize(domain, kCFPreferencesAnyUser, kCFPreferencesCurrentHost)

        var rawList: [[String: Any]]?
        if let cfList = CFPreferencesCopyValue(
            "RecommendedUpdates" as CFString,
            domain,
            kCFPreferencesAnyUser,
            kCFPreferencesCurrentHost
        ) as? [[String: Any]] {
            rawList = cfList
        } else if let data = FileManager.default.contents(atPath: SoftwareUpdateService.softwareUpdatePlistPath),
                  let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                  let diskList = dict["RecommendedUpdates"] as? [[String: Any]] {
            rawList = diskList
        }

        guard let rawList else { return [] }

        return rawList.compactMap { item in
            let name = (item["Display Name"] as? String)
                ?? (item["Identifier"] as? String)
                ?? ""
            guard !name.isEmpty else { return nil }
            let version = (item["Display Version"] as? String) ?? ""
            let id = (item["Product Key"] as? String) ?? (item["Identifier"] as? String) ?? name
            return CachedRecommendedUpdate(id: id, displayName: name, displayVersion: version)
        }
    }

    /// Read-only inspection of SIP-protected (`restricted`) system update caches so users understand
    /// why previously-discovered updates may briefly remain visible before a fresh check runs.
    func scanSIPProtectedSystemCaches() async -> [SIPProtectedCacheEntry] {
        await Task.detached(priority: .utility) {
            let fm = FileManager.default
            var entries: [SIPProtectedCacheEntry] = []

            let msuXMLURL = URL(fileURLWithPath: Self.macSoftwareUpdateAssetXMLPath)
            if fm.fileExists(atPath: msuXMLURL.path),
               let attrs = try? fm.attributesOfItem(atPath: msuXMLURL.path) {
                let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
                let modDate = attrs[.modificationDate] as? Date
                entries.append(
                    SIPProtectedCacheEntry(
                        id: msuXMLURL.path,
                        title: "MobileAsset · MacSoftwareUpdate",
                        path: msuXMLURL.path,
                        modifiedAt: modDate,
                        sizeBytes: size
                    )
                )
            }

            let updatesDirURL = URL(fileURLWithPath: Self.libraryUpdatesPath, isDirectory: true)
            if let contents = try? fm.contentsOfDirectory(
                at: updatesDirURL,
                includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey, .isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) {
                let relevant = contents.filter { url in
                    let name = url.lastPathComponent
                    return name != "Rosetta" && (name == "ProductMetadata.plist" || name == "index.plist" || name.contains("-"))
                }

                if !relevant.isEmpty {
                    var totalSize: Int64 = 0
                    var latestDate: Date?
                    for itemURL in relevant {
                        let vals = try? itemURL.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey, .fileSizeKey])
                        if vals?.isDirectory == true {
                            totalSize += Self.directorySizeBytes(at: itemURL)
                        } else {
                            totalSize += Int64(vals?.fileSize ?? 0)
                        }
                        if let d = vals?.contentModificationDate {
                            latestDate = latestDate.map { max($0, d) } ?? d
                        }
                    }

                    entries.append(
                        SIPProtectedCacheEntry(
                            id: updatesDirURL.path,
                            title: "SoftwareUpdate · /Library/Updates",
                            path: updatesDirURL.path,
                            modifiedAt: latestDate,
                            sizeBytes: totalSize
                        )
                    )
                }
            }

            return entries
        }.value
    }

    /// Attempts to clear Dock badge via native CFPreferences (direct to `~/Library/Preferences/com.apple.systempreferences.plist`,
    /// avoiding the TCC-blocked sandboxed container target of `/usr/bin/defaults write com.apple.systempreferences`).
    /// Returns `true` if cleared without needing admin elevation, or `false` if macOS TCC (`com.apple.macl`) kept a badge active.
    func tryClearBadgeUnprivileged() async throws -> Bool {
        let cleared = try await Task.detached(priority: .userInitiated) { () -> Bool in
            let sysPrefDomain = "com.apple.systempreferences" as CFString
            let emptyDict: CFDictionary = [:] as CFDictionary
            CFPreferencesSetValue(
                "AttentionPrefBundleIDs" as CFString,
                emptyDict,
                sysPrefDomain,
                kCFPreferencesCurrentUser,
                kCFPreferencesAnyHost
            )
            _ = CFPreferencesSynchronize(sysPrefDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)

            let suDomain = "com.apple.SoftwareUpdate" as CFString
            CFPreferencesSetValue(
                "AvailableUpdatesNotificationCountKey" as CFString,
                0 as CFNumber,
                suDomain,
                kCFPreferencesCurrentUser,
                kCFPreferencesAnyHost
            )
            _ = CFPreferencesSynchronize(suDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)

            let afterState = BadgeAndCacheService().readDockBadgeState()
            if afterState.hasBadge {
                return false
            }

            try Self.restartDockProcess()
            return true
        }.value

        return cleared
    }

    func restartDock() async throws {
        try await Task.detached(priority: .userInitiated) {
            try Self.restartDockProcess()
        }.value
    }

    private static func restartDockProcess() throws {
        let killProc = Process()
        killProc.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        killProc.arguments = ["Dock"]
        let errPipe = Pipe()
        killProc.standardError = errPipe
        try killProc.run()
        killProc.waitUntilExit()
    }

    func scanDownloadedInstallers() async -> [CachedInstallerItem] {
        await Task.detached(priority: .utility) {
            let fm = FileManager.default
            let appsURL = URL(fileURLWithPath: "/Applications", isDirectory: true)

            guard let contents = try? fm.contentsOfDirectory(
                at: appsURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else {
                return []
            }

            var items: [CachedInstallerItem] = []

            for url in contents {
                let name = url.lastPathComponent
                guard name.hasSuffix(".app") else { continue }

                let metadata = Self.readBundleMetadata(appURL: url)
                let isInstallerByName = name.hasPrefix("Install macOS")
                let isInstallerByBundleID = metadata.bundleID?.hasPrefix("com.apple.InstallAssistant.") == true

                guard isInstallerByName || isInstallerByBundleID else {
                    continue
                }

                let size = Self.directorySizeBytes(at: url)
                items.append(
                    CachedInstallerItem(
                        id: url.path,
                        name: name,
                        url: url,
                        sizeBytes: size,
                        version: metadata.version
                    )
                )
            }

            return items.sorted { $0.sizeBytes > $1.sizeBytes }
        }.value
    }

    @MainActor
    func revealInFinder(_ item: CachedInstallerItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    @MainActor
    func revealPathInFinder(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    func moveToTrash(_ item: CachedInstallerItem) async throws {
        try await Task.detached(priority: .userInitiated) {
            var resultingURL: NSURL?
            try FileManager.default.trashItem(at: item.url, resultingItemURL: &resultingURL)
        }.value
    }

    private static func readBundleMetadata(appURL: URL) -> (bundleID: String?, version: String?) {
        let infoURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: infoURL),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return (nil, nil)
        }
        return (
            dict["CFBundleIdentifier"] as? String,
            dict["CFBundleShortVersionString"] as? String
        )
    }

    private static func directorySizeBytes(at url: URL) -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey],
            options: [],
            errorHandler: nil
        ) else {
            return 0
        }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(
                forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey]
            ),
            values.isRegularFile == true,
            values.isSymbolicLink != true else {
                continue
            }
            total += Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
        }
        return total
    }
}
