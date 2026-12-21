import AppKit
import Foundation

struct SnapshotBackupService: Sendable {
    var backupDirectoryURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return appSupport
            .appendingPathComponent("macOSUpdateBlocker", isDirectory: true)
            .appendingPathComponent("Backups", isDirectory: true)
    }

    var hasBackupFiles: Bool {
        let fm = FileManager.default
        let dir = backupDirectoryURL
        let hostsBak = dir.appendingPathComponent("hosts.initial.bak").path
        let policyBak = dir.appendingPathComponent("initial_policy.json").path
        return fm.fileExists(atPath: hostsBak) || fm.fileExists(atPath: policyBak)
    }

    /// Saves a one-time backup of the original `/etc/hosts` and policy snapshot before the first mutation.
    func saveInitialBackupIfNeeded(currentPolicy: UpdatePolicyState, currentHostsContent: String?) {
        let fm = FileManager.default
        let dir = backupDirectoryURL

        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)

            let policyURL = dir.appendingPathComponent("initial_policy.json")
            if !fm.fileExists(atPath: policyURL.path) {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                let data = try encoder.encode(currentPolicy)
                try data.write(to: policyURL, options: .atomic)
            }

            if let currentHostsContent {
                let hostsBackupURL = dir.appendingPathComponent("hosts.initial.bak")
                if !fm.fileExists(atPath: hostsBackupURL.path) {
                    try currentHostsContent.write(to: hostsBackupURL, atomically: true, encoding: .utf8)
                }
            }
        } catch {
            // Backup failure is non-fatal and should not block user actions.
        }
    }

    @MainActor
    func openBackupFolder() {
        NSWorkspace.shared.open(backupDirectoryURL)
    }
}
