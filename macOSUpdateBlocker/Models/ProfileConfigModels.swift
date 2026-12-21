import Foundation

enum MDMEnrollmentStatus: Equatable, Sendable {
    case enrolled
    case unmanaged
    case unknown

    var titleKey: String {
        switch self {
        case .enrolled: return "profile.mdm.enrolled"
        case .unmanaged: return "profile.mdm.unmanaged"
        case .unknown: return "profile.mdm.unknown"
        }
    }

    var hintKey: String {
        switch self {
        case .enrolled: return "profile.mdm.enrolled_hint"
        case .unmanaged, .unknown: return "profile.mdm.unmanaged_hint"
        }
    }
}

struct DeferralProfileConfig: Equatable, Sendable {
    var majorOSDelayDays: Int = 90
    var minorOSDelayDays: Int = 30
    var includeSoftwareUpdateRestrictions: Bool = true
}
