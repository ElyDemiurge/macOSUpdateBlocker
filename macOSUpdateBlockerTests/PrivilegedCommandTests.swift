import XCTest
@testable import macOSUpdateBlocker

final class PrivilegedCommandTests: XCTestCase {

    func testBuildShellCommandGroupsOptionalDNSFlushSoFailuresAreNeverSwallowed() throws {
        let cmd = PrivilegedExecutor.buildShellCommand(
            policy: .recommendedBlocked,
            tempHostsPath: "/tmp/test hosts'file.tmp",
            flushDNSCache: true
        )

        XCTAssertTrue(cmd.contains("/usr/bin/defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticDownload -bool false"))
        XCTAssertTrue(cmd.contains("/usr/bin/install -m 644 -o root -g wheel '/tmp/test hosts'\\''file.tmp' /etc/hosts"))
        XCTAssertTrue(cmd.contains("{ /usr/bin/killall -HUP mDNSResponder || true; }"))
        XCTAssertFalse(cmd.hasSuffix("mDNSResponder || true"))

        // Verify POSIX /bin/sh actually returns non-zero when an earlier step fails despite grouped `|| true`
        let testScript = "false && { echo ok || true; }"
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = ["-c", testScript]
        try proc.run()
        proc.waitUntilExit()
        XCTAssertNotEqual(proc.terminationStatus, 0)
    }

    func testBuildShellCommandClearsCachedUpdatesAndExactUserSystemPreferencesPlist() {
        let cmd = PrivilegedExecutor.buildShellCommand(
            policy: nil,
            tempHostsPath: nil,
            flushDNSCache: false,
            clearCachedUpdates: true,
            clearSystemPreferencesBadge: true,
            targetUser: "testuser",
            userSystemPreferencesPlistPath: "/Users/testuser/Library/Preferences/com.apple.systempreferences.plist",
            userSoftwareUpdatePlistPath: "/Users/testuser/Library/Preferences/com.apple.SoftwareUpdate.plist"
        )

        XCTAssertTrue(cmd.contains("defaults delete /Library/Preferences/com.apple.SoftwareUpdate RecommendedUpdates"))
        XCTAssertTrue(cmd.contains("killall softwareupdated"))
        XCTAssertTrue(cmd.contains("defaults write '/Users/testuser/Library/Preferences/com.apple.systempreferences.plist' AttentionPrefBundleIDs -dict"))
        XCTAssertTrue(cmd.contains("chown 'testuser':staff '/Users/testuser/Library/Preferences/com.apple.systempreferences.plist'"))
        XCTAssertTrue(cmd.contains("killall -u 'testuser' cfprefsd"))
    }

    func testBuildShellCommandReturnsEmptyWhenNothingChanged() {
        let cmd = PrivilegedExecutor.buildShellCommand(policy: nil, tempHostsPath: nil, flushDNSCache: true)
        XCTAssertEqual(cmd, "")
    }
}
