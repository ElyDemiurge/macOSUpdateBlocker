import Foundation

struct SystemInfoService: Sendable {
    func shortOSVersion() -> String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        if v.patchVersion > 0 {
            return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
        }
        return "\(v.majorVersion).\(v.minorVersion)"
    }

    func fullOSVersionString() -> String {
        ProcessInfo.processInfo.operatingSystemVersionString
    }

    func checkMDMEnrollment() async -> MDMEnrollmentStatus {
        await Task.detached(priority: .utility) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/profiles")
            process.arguments = ["status", "-type", "enrollment"]

            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe

            do {
                try process.run()
                process.waitUntilExit()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let output = String(data: data, encoding: .utf8)?.lowercased() ?? ""

                if output.contains("mdm enrollment: yes") {
                    return MDMEnrollmentStatus.enrolled
                } else if output.contains("mdm enrollment: no") {
                    return MDMEnrollmentStatus.unmanaged
                } else {
                    return MDMEnrollmentStatus.unknown
                }
            } catch {
                return MDMEnrollmentStatus.unknown
            }
        }.value
    }
}
