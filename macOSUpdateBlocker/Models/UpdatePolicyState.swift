import Foundation

struct PlistInspectorEntry: Identifiable, Equatable, Sendable {
    let domain: String
    let key: String
    let rawValueDescription: String
    let isForcedByMDM: Bool

    var id: String { "\(domain).\(key)" }

    init(domain: String, key: String, rawValueDescription: String, isForcedByMDM: Bool = false) {
        self.domain = domain
        self.key = key
        self.rawValueDescription = rawValueDescription
        self.isForcedByMDM = isForcedByMDM
    }
}

/// Represents the actual macOS Software Update & App Store preference values.
/// Missing keys default to `true` (Apple's out-of-the-box macOS behavior).
struct UpdatePolicyState: Equatable, Sendable, Codable {
    var automaticCheckEnabled: Bool = true
    var automaticDownload: Bool = true
    var automaticallyInstallMacOSUpdates: Bool = true
    var configDataInstall: Bool = true
    var criticalUpdateInstall: Bool = true
    var appStoreAutoUpdate: Bool = true

    static let systemDefault = UpdatePolicyState(
        automaticCheckEnabled: true,
        automaticDownload: true,
        automaticallyInstallMacOSUpdates: true,
        configDataInstall: true,
        criticalUpdateInstall: true,
        appStoreAutoUpdate: true
    )

    /// Recommended blocking preset: silences OS checks, downloads & installs while preserving security data.
    static let recommendedBlocked = UpdatePolicyState(
        automaticCheckEnabled: false,
        automaticDownload: false,
        automaticallyInstallMacOSUpdates: false,
        configDataInstall: true,
        criticalUpdateInstall: true,
        appStoreAutoUpdate: true
    )

    // MARK: - UI-Oriented Convenience Properties

    var blockAutomaticCheck: Bool {
        get { !automaticCheckEnabled }
        set { automaticCheckEnabled = !newValue }
    }

    var blockAutomaticDownload: Bool {
        get { !automaticDownload }
        set { automaticDownload = !newValue }
    }

    var blockAutomaticMacOSInstall: Bool {
        get { !automaticallyInstallMacOSUpdates }
        set { automaticallyInstallMacOSUpdates = !newValue }
    }

    var blockAppStoreAutoUpdate: Bool {
        get { !appStoreAutoUpdate }
        set { appStoreAutoUpdate = !newValue }
    }

    var isCoreOSUpdatesSilenced: Bool {
        !automaticDownload && !automaticallyInstallMacOSUpdates
    }

    var isSecurityKeptEnabled: Bool {
        configDataInstall && criticalUpdateInstall
    }

    var isDefaultState: Bool {
        self == .systemDefault
    }

    /// Counts how many individual preference fields differ from another state.
    func changedFieldCount(comparedTo other: UpdatePolicyState) -> Int {
        var count = 0
        if automaticCheckEnabled != other.automaticCheckEnabled { count += 1 }
        if automaticDownload != other.automaticDownload { count += 1 }
        if automaticallyInstallMacOSUpdates != other.automaticallyInstallMacOSUpdates { count += 1 }
        if configDataInstall != other.configDataInstall { count += 1 }
        if criticalUpdateInstall != other.criticalUpdateInstall { count += 1 }
        if appStoreAutoUpdate != other.appStoreAutoUpdate { count += 1 }
        return count
    }
}
