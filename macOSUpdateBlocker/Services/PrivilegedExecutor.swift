import Foundation

enum PrivilegedExecutionError: LocalizedError, Sendable {
    case userCancelled
    case scriptCompilationFailed
    case executionFailed(String)

    var errorDescription: String? {
        switch self {
        case .userCancelled:
            return String(localized: "toast.cancelled")
        case .scriptCompilationFailed:
            return "Failed to prepare administrator authorization request."
        case .executionFailed(let message):
            return message
        }
    }
}

struct PrivilegedBatchRequest: Sendable {
    let policy: UpdatePolicyState?
    let updatedHostsContent: String?
    let flushDNSCache: Bool
    let clearCachedUpdates: Bool
    let clearSystemPreferencesBadge: Bool
    let restartDock: Bool

    init(
        policy: UpdatePolicyState? = nil,
        updatedHostsContent: String? = nil,
        flushDNSCache: Bool = true,
        clearCachedUpdates: Bool = false,
        clearSystemPreferencesBadge: Bool = false,
        restartDock: Bool = false
    ) {
        self.policy = policy
        self.updatedHostsContent = updatedHostsContent
        self.flushDNSCache = flushDNSCache
        self.clearCachedUpdates = clearCachedUpdates
        self.clearSystemPreferencesBadge = clearSystemPreferencesBadge
        self.restartDock = restartDock
    }
}

/// Executes system-level changes on demand using a single macOS administrator authorization prompt.
/// Zero background daemons or persistent helper processes are installed.
struct PrivilegedExecutor: Sendable {

    func executeBatch(_ request: PrivilegedBatchRequest) async throws {
        var tempHostsURL: URL?

        if let hostsContent = request.updatedHostsContent {
            let tmpURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("macos_update_blocker_hosts_\(UUID().uuidString).tmp")
            try hostsContent.write(to: tmpURL, atomically: true, encoding: .utf8)
            tempHostsURL = tmpURL
        }

        defer {
            if let tmp = tempHostsURL {
                try? FileManager.default.removeItem(at: tmp)
            }
        }

        let currentUser = NSUserName()
        let sysPrefPlistPath = BadgeAndCacheService.userSystemPreferencesPlistPath
        let userSUPlistPath = BadgeAndCacheService.userSoftwareUpdatePlistPath

        let combinedShell = Self.buildShellCommand(
            policy: request.policy,
            tempHostsPath: tempHostsURL?.path,
            flushDNSCache: request.flushDNSCache,
            clearCachedUpdates: request.clearCachedUpdates,
            clearSystemPreferencesBadge: request.clearSystemPreferencesBadge,
            targetUser: currentUser,
            userSystemPreferencesPlistPath: sysPrefPlistPath,
            userSoftwareUpdatePlistPath: userSUPlistPath
        )

        guard !combinedShell.isEmpty else { return }

        try await runWithAdminPrivileges(shellCommand: combinedShell)

        if request.restartDock {
            try? await BadgeAndCacheService().restartDock()
        }
    }

    /// Builds a deterministic, strictly grouped POSIX shell command chain.
    /// Ensures optional best-effort steps are grouped in `{ ... || true; }`
    /// so failures in earlier `defaults write` or `install` steps are NEVER masked.
    static func buildShellCommand(
        policy: UpdatePolicyState?,
        tempHostsPath: String?,
        flushDNSCache: Bool,
        clearCachedUpdates: Bool = false,
        clearSystemPreferencesBadge: Bool = false,
        targetUser: String? = nil,
        userSystemPreferencesPlistPath: String? = nil,
        userSoftwareUpdatePlistPath: String? = nil
    ) -> String {
        var commands: [String] = []
        let suPath = "/Library/Preferences/com.apple.SoftwareUpdate"
        let commercePath = "/Library/Preferences/com.apple.commerce"

        if let policy {
            commands.append("/usr/bin/defaults write \(suPath) AutomaticCheckEnabled -bool \(policy.automaticCheckEnabled ? "true" : "false")")
            commands.append("/usr/bin/defaults write \(suPath) AutomaticDownload -bool \(policy.automaticDownload ? "true" : "false")")
            commands.append("/usr/bin/defaults write \(suPath) AutomaticallyInstallMacOSUpdates -bool \(policy.automaticallyInstallMacOSUpdates ? "true" : "false")")
            commands.append("/usr/bin/defaults write \(suPath) ConfigDataInstall -bool \(policy.configDataInstall ? "true" : "false")")
            commands.append("/usr/bin/defaults write \(suPath) CriticalUpdateInstall -bool \(policy.criticalUpdateInstall ? "true" : "false")")
            commands.append("/usr/bin/defaults write \(commercePath) AutoUpdate -bool \(policy.appStoreAutoUpdate ? "true" : "false")")
        }

        if clearCachedUpdates {
            commands.append("{ /usr/bin/defaults delete \(suPath) RecommendedUpdates || true; }")
            commands.append("{ /usr/bin/defaults delete \(suPath) LastUpdatesAvailable || true; }")
            commands.append("{ /usr/bin/defaults delete \(suPath) LastRecommendedUpdatesAvailable || true; }")
            if let userSoftwareUpdatePlistPath, let targetUser, !targetUser.isEmpty {
                let escapedSU = shellSingleQuote(userSoftwareUpdatePlistPath)
                let escapedUser = shellSingleQuote(targetUser)
                commands.append("{ /usr/bin/defaults write \(escapedSU) AvailableUpdatesNotificationCountKey -int 0 && /usr/sbin/chown \(escapedUser):staff \(escapedSU) || true; }")
            }
            commands.append("{ /usr/bin/killall softwareupdated || true; }")
        }

        if clearSystemPreferencesBadge,
           let userSystemPreferencesPlistPath,
           let targetUser,
           !targetUser.isEmpty {
            let escapedPlist = shellSingleQuote(userSystemPreferencesPlistPath)
            let escapedUser = shellSingleQuote(targetUser)
            commands.append("/usr/bin/defaults write \(escapedPlist) AttentionPrefBundleIDs -dict")
            commands.append("/usr/sbin/chown \(escapedUser):staff \(escapedPlist)")
            commands.append("{ /usr/bin/killall -u \(escapedUser) cfprefsd || true; }")
        }

        if let tempHostsPath {
            let escapedPath = shellSingleQuote(tempHostsPath)
            commands.append("/usr/bin/install -m 644 -o root -g wheel \(escapedPath) /etc/hosts")
            commands.append("/bin/rm -f \(escapedPath)")

            if flushDNSCache {
                commands.append("{ /usr/bin/dscacheutil -flushcache || true; }")
                commands.append("{ /usr/bin/killall -HUP mDNSResponder || true; }")
            }
        }

        return commands.joined(separator: " && ")
    }

    private func runWithAdminPrivileges(shellCommand: String) async throws {
        try await Task.detached(priority: .userInitiated) {
            let escapedForAppleScript = shellCommand
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")

            let appleScriptSource = "do shell script \"\(escapedForAppleScript)\" with administrator privileges"

            guard let script = NSAppleScript(source: appleScriptSource) else {
                throw PrivilegedExecutionError.scriptCompilationFailed
            }

            var errorInfo: NSDictionary?
            script.executeAndReturnError(&errorInfo)

            if let errorInfo {
                let errorNumber = errorInfo[NSAppleScript.errorNumber] as? Int ?? 0
                if errorNumber == -128 {
                    throw PrivilegedExecutionError.userCancelled
                }
                let message = (errorInfo[NSAppleScript.errorMessage] as? String)
                    ?? (errorInfo[NSAppleScript.errorBriefMessage] as? String)
                    ?? "Unknown authorization error (\(errorNumber))"
                throw PrivilegedExecutionError.executionFailed(message)
            }
        }.value
    }

    static func shellSingleQuote(_ value: String) -> String {
        let sanitized = value
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "\r", with: "")
        return "'" + sanitized.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
