import XCTest
@testable import macOSUpdateBlocker

final class HostsManagedBlockTests: XCTestCase {

    func testDomainValidatorRejectsInvalidUnsafeAndIPInputs() {
        XCTAssertEqual(DomainValidator.normalizeAndValidate("swscan.apple.com"), "swscan.apple.com")
        XCTAssertEqual(DomainValidator.normalizeAndValidate("  HTTPS://GDMF.Apple.COM/ "), "gdmf.apple.com")

        XCTAssertNil(DomainValidator.normalizeAndValidate(""))
        XCTAssertNil(DomainValidator.normalizeAndValidate("localhost"))
        XCTAssertNil(DomainValidator.normalizeAndValidate("192.168.1.1"))
        XCTAssertNil(DomainValidator.normalizeAndValidate("bad domain.com"))
        XCTAssertNil(DomainValidator.normalizeAndValidate("evil.com;rm -rf /"))
        XCTAssertNil(DomainValidator.normalizeAndValidate("example.com/path"))
        XCTAssertNil(DomainValidator.normalizeAndValidate("example.com:8080"))
        XCTAssertNil(DomainValidator.normalizeAndValidate("-invalid.apple.com"))
        XCTAssertNil(DomainValidator.normalizeAndValidate("invalid-.apple.com"))
        XCTAssertNil(DomainValidator.normalizeAndValidate("a..b.com"))
    }

    func testApplyManagedBlockPreservesUserEntriesAndRemovesCleanly() {
        let original = """
        ##
        # Host Database
        ##
        127.0.0.1\tlocalhost
        255.255.255.255\tbroadcasthost
        ::1             localhost
        192.168.1.50    my-nas.local
        """

        let domains = HostsRuleGroupID.pallasDiscovery.domains + ["custom.example.com"]
        let updated = HostsFileBlockingProvider.applyManagedBlock(to: original, domains: domains)

        XCTAssertTrue(updated.contains("192.168.1.50    my-nas.local"))
        XCTAssertTrue(updated.contains(HostsFileBlockingProvider.startMarker))
        XCTAssertTrue(updated.contains("0.0.0.0 gdmf.apple.com"))
        XCTAssertTrue(updated.contains("::0 gdmf.apple.com"))
        XCTAssertTrue(updated.contains("0.0.0.0 custom.example.com"))
        XCTAssertTrue(updated.contains(HostsFileBlockingProvider.endMarker))

        let parsed = HostsFileBlockingProvider.parseState(from: updated)
        XCTAssertEqual(parsed.enabledGroups, [.pallasDiscovery])
        XCTAssertEqual(parsed.customDomains, ["custom.example.com"])

        // Idempotent second apply should not duplicate blocks
        let updatedAgain = HostsFileBlockingProvider.applyManagedBlock(to: updated, domains: domains)
        XCTAssertEqual(updated, updatedAgain)

        // Applying empty domains cleanly removes the managed block and keeps user entries
        let cleaned = HostsFileBlockingProvider.applyManagedBlock(to: updated, domains: [])
        XCTAssertFalse(cleaned.contains(HostsFileBlockingProvider.startMarker))
        XCTAssertFalse(cleaned.contains("gdmf.apple.com"))
        XCTAssertTrue(cleaned.contains("192.168.1.50    my-nas.local"))
        XCTAssertTrue(cleaned.contains("127.0.0.1\tlocalhost"))
    }

    func testOrphanedStartMarkerNeverDeletesTrailingUserEntries() {
        let corruptedHosts = """
        127.0.0.1\tlocalhost
        \(HostsFileBlockingProvider.startMarker)
        10.0.0.8\timportant-internal-server.local
        10.0.0.9\tanother-server.local
        """

        let cleaned = HostsFileBlockingProvider.removeManagedBlock(from: corruptedHosts)
        XCTAssertFalse(cleaned.contains(HostsFileBlockingProvider.startMarker))
        XCTAssertTrue(cleaned.contains("127.0.0.1\tlocalhost"))
        XCTAssertTrue(cleaned.contains("10.0.0.8\timportant-internal-server.local"))
        XCTAssertTrue(cleaned.contains("10.0.0.9\tanother-server.local"))
    }

    func testWindowsCRLFHostsLineEndingsAreHandledCleanly() {
        let crlfHosts = "127.0.0.1\tlocalhost\r\n::1\tlocalhost\r\n192.168.1.2\trouter.local\r\n"
        let updated = HostsFileBlockingProvider.applyManagedBlock(to: crlfHosts, domains: ["gdmf.apple.com"])
        XCTAssertFalse(updated.contains("\r"))
        XCTAssertTrue(updated.contains("192.168.1.2\trouter.local"))
        XCTAssertEqual(HostsFileBlockingProvider.extractManagedDomains(from: updated), ["gdmf.apple.com"])
    }

    func testNetworkBlockingChangedItemCountHasNoPhantomDiffsWhenDuplicateDomainOverlapsGroup() {
        let live = NetworkBlockingState(enabledGroups: [.pallasDiscovery], customDomains: [], flushDNSCache: true)
        let draftWithDuplicate = NetworkBlockingState(
            enabledGroups: [.pallasDiscovery],
            customDomains: ["gdmf.apple.com"],
            flushDNSCache: true
        )

        XCTAssertEqual(draftWithDuplicate.changedItemCount(comparedTo: live), 0)
    }
}
