import XCTest
@testable import macOSUpdateBlocker

final class UpdatePolicyDiffTests: XCTestCase {

    func testRecommendedPresetSilencesOSUpdatesWhileKeepingSecurityEnabled() {
        let preset = UpdatePolicyState.recommendedBlocked

        XCTAssertTrue(preset.blockAutomaticCheck)
        XCTAssertTrue(preset.blockAutomaticDownload)
        XCTAssertTrue(preset.blockAutomaticMacOSInstall)
        XCTAssertTrue(preset.configDataInstall)
        XCTAssertTrue(preset.criticalUpdateInstall)
        XCTAssertTrue(preset.isCoreOSUpdatesSilenced)
        XCTAssertTrue(preset.isSecurityKeptEnabled)
    }

    func testChangedFieldCountTracksExactDelta() {
        let base = UpdatePolicyState.systemDefault
        var draft = base

        XCTAssertEqual(draft.changedFieldCount(comparedTo: base), 0)

        draft.blockAutomaticDownload = true
        draft.blockAutomaticMacOSInstall = true
        XCTAssertEqual(draft.changedFieldCount(comparedTo: base), 2)

        draft.blockAutomaticDownload = false
        XCTAssertEqual(draft.changedFieldCount(comparedTo: base), 1)
    }
}
