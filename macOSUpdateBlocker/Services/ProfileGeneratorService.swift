import AppKit
import Foundation
import UniformTypeIdentifiers

struct ProfileGeneratorService: Sendable {

    func generateMobileConfigData(config: DeferralProfileConfig) throws -> Data {
        let majorDelay = max(0, min(90, config.majorOSDelayDays))
        let minorDelay = max(0, min(90, config.minorOSDelayDays))
        let overallDelay = max(majorDelay, minorDelay)

        var payloadContent: [[String: Any]] = []

        let appAccessPayload: [String: Any] = [
            "PayloadType": "com.apple.applicationaccess",
            "PayloadVersion": 1,
            "PayloadIdentifier": "com.cyberangel.macOSUpdateBlocker.profile.deferral.\(UUID().uuidString)",
            "PayloadUUID": UUID().uuidString,
            "PayloadEnabled": true,
            "PayloadDisplayName": "macOS Software Update Deferral",
            "forceDelayedSoftwareUpdates": overallDelay > 0,
            "enforcedSoftwareUpdateDelay": overallDelay,
            "enforcedSoftwareUpdateMajorOSDeferredInstallDelay": majorDelay,
            "enforcedSoftwareUpdateMinorOSDeferredInstallDelay": minorDelay
        ]
        payloadContent.append(appAccessPayload)

        if config.includeSoftwareUpdateRestrictions {
            let suPayload: [String: Any] = [
                "PayloadType": "com.apple.SoftwareUpdate",
                "PayloadVersion": 1,
                "PayloadIdentifier": "com.cyberangel.macOSUpdateBlocker.profile.softwareupdate.\(UUID().uuidString)",
                "PayloadUUID": UUID().uuidString,
                "PayloadEnabled": true,
                "PayloadDisplayName": "Software Update Preferences",
                "AutomaticCheckEnabled": false,
                "AutomaticDownload": false,
                "AutomaticallyInstallMacOSUpdates": false,
                "ConfigDataInstall": true,
                "CriticalUpdateInstall": true
            ]
            payloadContent.append(suPayload)
        }

        let rootProfile: [String: Any] = [
            "PayloadType": "Configuration",
            "PayloadVersion": 1,
            "PayloadIdentifier": "com.cyberangel.macOSUpdateBlocker.profile.\(UUID().uuidString)",
            "PayloadUUID": UUID().uuidString,
            "PayloadScope": "System",
            "PayloadDisplayName": "macOS UpdateBlocker Deferral Policy",
            "PayloadOrganization": "macOS UpdateBlocker",
            "PayloadDescription": "Configures macOS software update deferral intervals (Major: \(majorDelay)d, Minor: \(minorDelay)d) while keeping security updates enabled.",
            "PayloadRemovalDisallowed": false,
            "PayloadContent": payloadContent
        ]

        return try PropertyListSerialization.data(
            fromPropertyList: rootProfile,
            format: .xml,
            options: 0
        )
    }

    @MainActor
    func exportProfileInteractively(config: DeferralProfileConfig) throws -> URL? {
        let data = try generateMobileConfigData(config: config)

        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "macOSUpdateBlocker-Deferral.mobileconfig"
        if let profileType = UTType(filenameExtension: "mobileconfig") {
            panel.allowedContentTypes = [profileType]
        }

        let response = panel.runModal()
        guard response == .OK, let destination = panel.url else {
            return nil
        }

        try data.write(to: destination, options: .atomic)
        NSWorkspace.shared.activateFileViewerSelecting([destination])
        return destination
    }

    @MainActor
    func openDeviceManagementSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Profiles-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}
