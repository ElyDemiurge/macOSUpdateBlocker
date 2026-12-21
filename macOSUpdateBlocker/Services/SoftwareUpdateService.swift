import Foundation

struct SoftwareUpdateService: Sendable {
    static let softwareUpdateDomain = "com.apple.SoftwareUpdate"
    static let commerceDomain = "com.apple.commerce"
    static let softwareUpdatePlistPath = "/Library/Preferences/com.apple.SoftwareUpdate.plist"
    static let commercePlistPath = "/Library/Preferences/com.apple.commerce.plist"

    func readCurrentState() -> (policy: UpdatePolicyState, entries: [PlistInspectorEntry]) {
        let suCFDomain = Self.softwareUpdateDomain as CFString
        let commerceCFDomain = Self.commerceDomain as CFString

        // Synchronize with cfprefsd so recently written values are read immediately without stale disk cache.
        CFPreferencesSynchronize(suCFDomain, kCFPreferencesAnyUser, kCFPreferencesCurrentHost)
        CFPreferencesSynchronize(commerceCFDomain, kCFPreferencesAnyUser, kCFPreferencesCurrentHost)

        let suDiskDict = loadPlistDictionary(at: Self.softwareUpdatePlistPath)
        let commerceDiskDict = loadPlistDictionary(at: Self.commercePlistPath)

        func resolvedValue(domain: String, key: String, diskDict: [String: Any]) -> (value: Any?, forced: Bool) {
            let cfDomain = domain as CFString
            let cfKey = key as CFString
            let isForced = CFPreferencesAppValueIsForced(cfKey, cfDomain)

            if let cfVal = CFPreferencesCopyValue(cfKey, cfDomain, kCFPreferencesAnyUser, kCFPreferencesCurrentHost) {
                return (cfVal, isForced)
            }
            if isForced, let appVal = CFPreferencesCopyAppValue(cfKey, cfDomain) {
                return (appVal, true)
            }
            return (diskDict[key], isForced)
        }

        let autoCheck = resolvedValue(domain: Self.softwareUpdateDomain, key: "AutomaticCheckEnabled", diskDict: suDiskDict)
        let autoDownload = resolvedValue(domain: Self.softwareUpdateDomain, key: "AutomaticDownload", diskDict: suDiskDict)
        let autoInstallOS = resolvedValue(domain: Self.softwareUpdateDomain, key: "AutomaticallyInstallMacOSUpdates", diskDict: suDiskDict)
        let configData = resolvedValue(domain: Self.softwareUpdateDomain, key: "ConfigDataInstall", diskDict: suDiskDict)
        let criticalUpdate = resolvedValue(domain: Self.softwareUpdateDomain, key: "CriticalUpdateInstall", diskDict: suDiskDict)
        let lastCheckDate = resolvedValue(domain: Self.softwareUpdateDomain, key: "LastFullSuccessfulDate", diskDict: suDiskDict)
        let appStoreAuto = resolvedValue(domain: Self.commerceDomain, key: "AutoUpdate", diskDict: commerceDiskDict)

        let policy = UpdatePolicyState(
            automaticCheckEnabled: boolValue(from: autoCheck.value, default: true),
            automaticDownload: boolValue(from: autoDownload.value, default: true),
            automaticallyInstallMacOSUpdates: boolValue(from: autoInstallOS.value, default: true),
            configDataInstall: boolValue(from: configData.value, default: true),
            criticalUpdateInstall: boolValue(from: criticalUpdate.value, default: true),
            appStoreAutoUpdate: boolValue(from: appStoreAuto.value, default: true)
        )

        let entries: [PlistInspectorEntry] = [
            PlistInspectorEntry(domain: Self.softwareUpdateDomain, key: "AutomaticCheckEnabled", rawValueDescription: describeValue(autoCheck.value), isForcedByMDM: autoCheck.forced),
            PlistInspectorEntry(domain: Self.softwareUpdateDomain, key: "AutomaticDownload", rawValueDescription: describeValue(autoDownload.value), isForcedByMDM: autoDownload.forced),
            PlistInspectorEntry(domain: Self.softwareUpdateDomain, key: "AutomaticallyInstallMacOSUpdates", rawValueDescription: describeValue(autoInstallOS.value), isForcedByMDM: autoInstallOS.forced),
            PlistInspectorEntry(domain: Self.softwareUpdateDomain, key: "ConfigDataInstall", rawValueDescription: describeValue(configData.value), isForcedByMDM: configData.forced),
            PlistInspectorEntry(domain: Self.softwareUpdateDomain, key: "CriticalUpdateInstall", rawValueDescription: describeValue(criticalUpdate.value), isForcedByMDM: criticalUpdate.forced),
            PlistInspectorEntry(domain: Self.softwareUpdateDomain, key: "LastFullSuccessfulDate", rawValueDescription: describeValue(lastCheckDate.value), isForcedByMDM: lastCheckDate.forced),
            PlistInspectorEntry(domain: Self.commerceDomain, key: "AutoUpdate", rawValueDescription: describeValue(appStoreAuto.value), isForcedByMDM: appStoreAuto.forced)
        ]

        return (policy, entries)
    }

    private func loadPlistDictionary(at path: String) -> [String: Any] {
        guard let data = FileManager.default.contents(atPath: path),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = plist as? [String: Any] else {
            return [:]
        }
        return dict
    }

    private func boolValue(from value: Any?, default defaultValue: Bool) -> Bool {
        if let boolVal = value as? Bool {
            return boolVal
        }
        if let numVal = value as? NSNumber {
            return numVal.boolValue
        }
        return defaultValue
    }

    private func describeValue(_ value: Any?) -> String {
        guard let value else {
            return "<not set (system default)>"
        }
        if let boolVal = value as? Bool {
            return boolVal ? "true" : "false"
        }
        if let numVal = value as? NSNumber {
            if CFGetTypeID(numVal) == CFBooleanGetTypeID() {
                return numVal.boolValue ? "true" : "false"
            }
            return numVal.stringValue
        }
        if let dateVal = value as? Date {
            return dateVal.formatted(date: .abbreviated, time: .shortened)
        }
        return String(describing: value)
    }
}
