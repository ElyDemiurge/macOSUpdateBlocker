import XCTest
@testable import macOSUpdateBlocker

final class ProfileGeneratorTests: XCTestCase {

    func testGenerateMobileConfigIncludesValidDeferralAndSoftwareUpdatePayloads() throws {
        let generator = ProfileGeneratorService()
        let config = DeferralProfileConfig(
            majorOSDelayDays: 90,
            minorOSDelayDays: 30,
            includeSoftwareUpdateRestrictions: true
        )

        let data = try generator.generateMobileConfigData(config: config)
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]

        XCTAssertNotNil(plist)
        XCTAssertEqual(plist?["PayloadType"] as? String, "Configuration")
        XCTAssertEqual(plist?["PayloadScope"] as? String, "System")

        let payloads = try XCTUnwrap(plist?["PayloadContent"] as? [[String: Any]])
        XCTAssertEqual(payloads.count, 2)

        let deferral = try XCTUnwrap(payloads.first { ($0["PayloadType"] as? String) == "com.apple.applicationaccess" })
        XCTAssertEqual(deferral["forceDelayedSoftwareUpdates"] as? Bool, true)
        XCTAssertEqual(deferral["enforcedSoftwareUpdateMajorOSDeferredInstallDelay"] as? Int, 90)
        XCTAssertEqual(deferral["enforcedSoftwareUpdateMinorOSDeferredInstallDelay"] as? Int, 30)

        let su = try XCTUnwrap(payloads.first { ($0["PayloadType"] as? String) == "com.apple.SoftwareUpdate" })
        XCTAssertEqual(su["AutomaticDownload"] as? Bool, false)
        XCTAssertEqual(su["AutomaticallyInstallMacOSUpdates"] as? Bool, false)
        XCTAssertEqual(su["ConfigDataInstall"] as? Bool, true)
        XCTAssertEqual(su["CriticalUpdateInstall"] as? Bool, true)
    }

    func testGenerateMobileConfigWithoutSoftwareUpdatePayloadAndClampsBounds() throws {
        let generator = ProfileGeneratorService()
        let config = DeferralProfileConfig(
            majorOSDelayDays: 180,
            minorOSDelayDays: -5,
            includeSoftwareUpdateRestrictions: false
        )

        let data = try generator.generateMobileConfigData(config: config)
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        let payloads = try XCTUnwrap(plist["PayloadContent"] as? [[String: Any]])

        XCTAssertEqual(payloads.count, 1)
        XCTAssertEqual(payloads[0]["enforcedSoftwareUpdateMajorOSDeferredInstallDelay"] as? Int, 90)
        XCTAssertEqual(payloads[0]["enforcedSoftwareUpdateMinorOSDeferredInstallDelay"] as? Int, 0)
    }
}
