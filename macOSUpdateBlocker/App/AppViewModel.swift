import Foundation
import Observation
import SwiftUI

enum OverallProtectionStatus: Equatable, Sendable {
    case blocked
    case partial
    case systemDefault

    var titleKey: String {
        switch self {
        case .blocked: return "status.blocked.title"
        case .partial: return "status.partial.title"
        case .systemDefault: return "status.default.title"
        }
    }

    var shortLabelKey: String {
        switch self {
        case .blocked: return "sidebar.status.blocked"
        case .partial: return "sidebar.status.partial"
        case .systemDefault: return "sidebar.status.default"
        }
    }

    var systemImage: String {
        switch self {
        case .blocked: return "checkmark.shield.fill"
        case .partial: return "shield.lefthalf.filled"
        case .systemDefault: return "shield"
        }
    }

    var tintColor: Color {
        switch self {
        case .blocked: return .green
        case .partial: return .blue
        case .systemDefault: return .secondary
        }
    }
}

struct ToastMessage: Identifiable, Equatable, Sendable {
    enum Style: Sendable {
        case success
        case warning
        case error
    }

    let id = UUID()
    let style: Style
    let text: String
}

@MainActor
@Observable
final class AppViewModel {
    // MARK: - Navigation & System Info
    var selectedSection: NavigationSection = .overview
    var osVersion: String = ""
    var mdmStatus: MDMEnrollmentStatus = .unknown
    var lastSyncedAt: Date?
    var hasBackupFiles: Bool = false

    // MARK: - Verified Live State vs Local Draft State
    var livePolicy: UpdatePolicyState = .systemDefault
    var draftPolicy: UpdatePolicyState = .systemDefault

    var liveNetwork: NetworkBlockingState = .empty
    var draftNetwork: NetworkBlockingState = .empty

    var plistEntries: [PlistInspectorEntry] = []

    // MARK: - Badge & Cache
    var dockBadge: DockBadgeState = .clean
    var cachedRecommendedUpdates: [CachedRecommendedUpdate] = []
    var sipProtectedCaches: [SIPProtectedCacheEntry] = []
    var cachedInstallers: [CachedInstallerItem] = []
    var isScanningInstallers: Bool = false
    private var isRefreshing: Bool = false

    // MARK: - Deferral Profile
    var profileConfig: DeferralProfileConfig = DeferralProfileConfig()

    // MARK: - UI Feedback
    var isBusy: Bool = false
    var showRefreshDiscardConfirm: Bool = false
    var toast: ToastMessage?
    private var toastDismissTask: Task<Void, Never>?

    // MARK: - Services
    private let systemInfoService = SystemInfoService()
    private let softwareUpdateService = SoftwareUpdateService()
    private let hostsProvider = HostsFileBlockingProvider()
    private let privilegedExecutor = PrivilegedExecutor()
    private let badgeAndCacheService = BadgeAndCacheService()
    private let profileGenerator = ProfileGeneratorService()
    private let backupService = SnapshotBackupService()

    init() {
        self.osVersion = systemInfoService.shortOSVersion()
        self.hasBackupFiles = backupService.hasBackupFiles
    }

    // MARK: - Computed Properties

    var pendingChangesCount: Int {
        draftPolicy.changedFieldCount(comparedTo: livePolicy)
            + draftNetwork.changedItemCount(comparedTo: liveNetwork)
    }

    var hasPendingChanges: Bool {
        pendingChangesCount > 0
    }

    var overallProtectionStatus: OverallProtectionStatus {
        let prefsSilenced = livePolicy.isCoreOSUpdatesSilenced
        let hasHostsRules = liveNetwork.activeDomainCount > 0

        if prefsSilenced || hasHostsRules {
            if prefsSilenced && (!livePolicy.automaticCheckEnabled || hasHostsRules) {
                return .blocked
            }
            return .partial
        }
        return livePolicy.isDefaultState ? .systemDefault : .partial
    }

    var totalInstallersBytes: Int64 {
        cachedInstallers.reduce(0) { $0 + $1.sizeBytes }
    }

    var formattedTotalInstallersSize: String {
        ByteCountFormatter.string(fromByteCount: totalInstallersBytes, countStyle: .file)
    }

    var statusSummaryLine: String {
        let prefsText: String
        if livePolicy.isCoreOSUpdatesSilenced {
            prefsText = String(localized: "status.summary.prefs_silenced")
        } else if livePolicy.isDefaultState {
            prefsText = String(localized: "status.summary.prefs_default")
        } else {
            prefsText = String(localized: "status.summary.prefs_partial")
        }

        return String(
            format: String(localized: "status.summary.format"),
            osVersion,
            prefsText,
            Int64(liveNetwork.activeDomainCount)
        )
    }

    // MARK: - Refresh & Read State

    func requestRefresh() {
        guard !isBusy else { return }
        if hasPendingChanges {
            showRefreshDiscardConfirm = true
        } else {
            Task { await refreshAll(showToast: true) }
        }
    }

    func refreshAll(showToast: Bool) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        osVersion = systemInfoService.shortOSVersion()

        let suResult = softwareUpdateService.readCurrentState()
        livePolicy = suResult.policy
        draftPolicy = suResult.policy
        plistEntries = suResult.entries

        do {
            let hostsState = try hostsProvider.readCurrentState()
            let flushPref = draftNetwork.flushDNSCache
            liveNetwork = hostsState
            draftNetwork = hostsState
            draftNetwork.flushDNSCache = flushPref
        } catch {
            presentToast(.error, String(localized: "error.prefix") + error.localizedDescription)
        }

        dockBadge = badgeAndCacheService.readDockBadgeState()
        cachedRecommendedUpdates = badgeAndCacheService.readCachedRecommendedUpdates()
        hasBackupFiles = backupService.hasBackupFiles
        lastSyncedAt = Date()

        async let mdmResult = systemInfoService.checkMDMEnrollment()
        isScanningInstallers = true
        async let installersResult = badgeAndCacheService.scanDownloadedInstallers()
        async let sipCachesResult = badgeAndCacheService.scanSIPProtectedSystemCaches()

        mdmStatus = await mdmResult
        cachedInstallers = await installersResult
        sipProtectedCaches = await sipCachesResult
        isScanningInstallers = false

        if showToast {
            presentToast(.success, String(localized: "toast.refreshed"))
        }
    }

    func rescanInstallers(showToast: Bool = false) async {
        guard !isScanningInstallers, !isBusy else { return }
        isScanningInstallers = true
        dockBadge = badgeAndCacheService.readDockBadgeState()
        cachedRecommendedUpdates = badgeAndCacheService.readCachedRecommendedUpdates()
        async let installersResult = badgeAndCacheService.scanDownloadedInstallers()
        async let sipCachesResult = badgeAndCacheService.scanSIPProtectedSystemCaches()
        cachedInstallers = await installersResult
        sipProtectedCaches = await sipCachesResult
        isScanningInstallers = false
        if showToast {
            presentToast(.success, String(localized: "toast.refreshed"))
        }
    }

    func revealPathInFinder(_ path: String) {
        badgeAndCacheService.revealPathInFinder(path)
    }

    // MARK: - Batch Privileged Mutations

    func applyDraftChanges() async {
        guard hasPendingChanges, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        let policyChanged = draftPolicy != livePolicy
        let hostsChanged = Set(draftNetwork.activeDomains) != Set(liveNetwork.activeDomains)

        do {
            let updatedHosts: String?
            if hostsChanged {
                // Must succeed in reading `/etc/hosts` before mutating — never overwrite with empty content.
                let rawHosts = try hostsProvider.readRawHostsFile()
                backupService.saveInitialBackupIfNeeded(currentPolicy: livePolicy, currentHostsContent: rawHosts)
                updatedHosts = HostsFileBlockingProvider.applyManagedBlock(
                    to: rawHosts,
                    domains: draftNetwork.activeDomains
                )
            } else {
                let rawHosts = try? hostsProvider.readRawHostsFile()
                backupService.saveInitialBackupIfNeeded(currentPolicy: livePolicy, currentHostsContent: rawHosts)
                updatedHosts = nil
            }

            let request = PrivilegedBatchRequest(
                policy: policyChanged ? draftPolicy : nil,
                updatedHostsContent: updatedHosts,
                flushDNSCache: draftNetwork.flushDNSCache
            )

            try await privilegedExecutor.executeBatch(request)
            await refreshAll(showToast: false)
            presentToast(.success, String(localized: "toast.applied"))
        } catch PrivilegedExecutionError.userCancelled {
            presentToast(.warning, String(localized: "toast.cancelled"))
        } catch {
            presentToast(.error, String(localized: "error.prefix") + error.localizedDescription)
        }
    }

    func applyRecommendedPreset() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        let targetPolicy = UpdatePolicyState.recommendedBlocked
        var targetNetwork = NetworkBlockingState.recommendedBlocked
        targetNetwork.customDomains = draftNetwork.customDomains
        targetNetwork.flushDNSCache = draftNetwork.flushDNSCache

        do {
            let rawHosts = try hostsProvider.readRawHostsFile()
            backupService.saveInitialBackupIfNeeded(currentPolicy: livePolicy, currentHostsContent: rawHosts)

            let updatedHosts = HostsFileBlockingProvider.applyManagedBlock(
                to: rawHosts,
                domains: targetNetwork.activeDomains
            )

            let request = PrivilegedBatchRequest(
                policy: targetPolicy,
                updatedHostsContent: updatedHosts,
                flushDNSCache: targetNetwork.flushDNSCache,
                clearCachedUpdates: true,
                clearSystemPreferencesBadge: true,
                restartDock: true
            )

            try await privilegedExecutor.executeBatch(request)
            try? await Task.sleep(for: .milliseconds(350))
            await refreshAll(showToast: false)
            presentToast(.success, String(localized: "toast.applied"))
        } catch PrivilegedExecutionError.userCancelled {
            presentToast(.warning, String(localized: "toast.cancelled"))
        } catch {
            presentToast(.error, String(localized: "error.prefix") + error.localizedDescription)
        }
    }

    func restoreSystemDefaults() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        do {
            let rawHosts = try hostsProvider.readRawHostsFile()
            let cleanedHosts = HostsFileBlockingProvider.applyManagedBlock(
                to: rawHosts,
                domains: []
            )

            let request = PrivilegedBatchRequest(
                policy: .systemDefault,
                updatedHostsContent: cleanedHosts,
                flushDNSCache: true,
                clearCachedUpdates: false,
                clearSystemPreferencesBadge: false,
                restartDock: true
            )

            try await privilegedExecutor.executeBatch(request)
            await refreshAll(showToast: false)
            presentToast(.success, String(localized: "toast.restored"))
        } catch PrivilegedExecutionError.userCancelled {
            presentToast(.warning, String(localized: "toast.cancelled"))
        } catch {
            presentToast(.error, String(localized: "error.prefix") + error.localizedDescription)
        }
    }

    func discardDraftChanges() {
        draftPolicy = livePolicy
        let flushPref = draftNetwork.flushDNSCache
        draftNetwork = liveNetwork
        draftNetwork.flushDNSCache = flushPref
    }

    func openBackupFolder() {
        backupService.openBackupFolder()
    }

    // MARK: - Network Blocking Helpers

    func toggleHostsGroup(_ group: HostsRuleGroupID, enabled: Bool) {
        if enabled {
            draftNetwork.enabledGroups.insert(group)
            let groupDomains = Set(group.domains.map { $0.lowercased() })
            draftNetwork.customDomains.removeAll { groupDomains.contains($0.lowercased()) }
        } else {
            draftNetwork.enabledGroups.remove(group)
        }
    }

    @discardableResult
    func addCustomDomain(_ input: String) -> CustomDomainAddResult {
        guard let normalized = DomainValidator.normalizeAndValidate(input) else {
            return .invalidFormat
        }
        if draftNetwork.isDomainCoveredByEnabledGroup(normalized) {
            return .alreadyCoveredByEnabledGroup
        }
        if draftNetwork.customDomains.contains(where: { $0.caseInsensitiveCompare(normalized) == .orderedSame }) {
            return .alreadyInCustomList
        }
        draftNetwork.customDomains.append(normalized)
        return .added(normalized)
    }

    func removeCustomDomain(_ domain: String) {
        draftNetwork.customDomains.removeAll { $0 == domain }
    }

    func stageClearAllHostsRules() {
        draftNetwork.enabledGroups.removeAll()
        draftNetwork.customDomains.removeAll()
    }

    func managedHostsPreview() -> String {
        hostsProvider.previewManagedConfiguration(for: draftNetwork)
    }

    // MARK: - Badge & Cache Helpers

    /// Clears Dock badge: attempts native unprivileged CFPreferences first, and falls back to
    /// on-demand administrator authorization if macOS 26/27 App Data TCC protects the plist.
    func clearDockBadge() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        do {
            let clearedUnprivileged = try await badgeAndCacheService.tryClearBadgeUnprivileged()
            if !clearedUnprivileged {
                let request = PrivilegedBatchRequest(
                    clearCachedUpdates: false,
                    clearSystemPreferencesBadge: true,
                    restartDock: true
                )
                try await privilegedExecutor.executeBatch(request)
            }

            try? await Task.sleep(for: .milliseconds(450))
            dockBadge = badgeAndCacheService.readDockBadgeState()
            presentToast(.success, String(localized: "toast.badge_cleared"))
        } catch PrivilegedExecutionError.userCancelled {
            presentToast(.warning, String(localized: "toast.cancelled"))
        } catch {
            presentToast(.error, String(localized: "error.prefix") + error.localizedDescription)
        }
    }

    /// Clears stale cached `RecommendedUpdates` from `/Library/Preferences/com.apple.SoftwareUpdate`,
    /// restarts `softwareupdated`, clears the System Settings badge, and refreshes Dock.
    func clearCachedUpdatesAndBadge() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        do {
            let request = PrivilegedBatchRequest(
                clearCachedUpdates: true,
                clearSystemPreferencesBadge: true,
                restartDock: true
            )
            try await privilegedExecutor.executeBatch(request)
            try? await Task.sleep(for: .milliseconds(450))
            dockBadge = badgeAndCacheService.readDockBadgeState()
            cachedRecommendedUpdates = badgeAndCacheService.readCachedRecommendedUpdates()
            presentToast(.success, String(localized: "toast.cached_updates_cleared"))
        } catch PrivilegedExecutionError.userCancelled {
            presentToast(.warning, String(localized: "toast.cancelled"))
        } catch {
            presentToast(.error, String(localized: "error.prefix") + error.localizedDescription)
        }
    }

    func revealInstaller(_ item: CachedInstallerItem) {
        badgeAndCacheService.revealInFinder(item)
    }

    func trashInstaller(_ item: CachedInstallerItem) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        do {
            try await badgeAndCacheService.moveToTrash(item)
            cachedInstallers = await badgeAndCacheService.scanDownloadedInstallers()
            presentToast(.success, String(localized: "toast.trash_moved"))
        } catch {
            presentToast(.error, String(localized: "error.prefix") + error.localizedDescription)
        }
    }

    // MARK: - Deferral Profile Helpers

    func exportDeferralProfile() {
        do {
            if try profileGenerator.exportProfileInteractively(config: profileConfig) != nil {
                presentToast(.success, String(localized: "toast.profile_exported"))
            }
        } catch {
            presentToast(.error, String(localized: "error.prefix") + error.localizedDescription)
        }
    }

    func openDeviceManagementSettings() {
        profileGenerator.openDeviceManagementSettings()
    }

    // MARK: - Toast Management

    func presentToast(_ style: ToastMessage.Style, _ text: String) {
        toastDismissTask?.cancel()
        withAnimation(.snappy) {
            toast = ToastMessage(style: style, text: text)
        }
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.6))
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) {
                self?.toast = nil
            }
        }
    }
}
