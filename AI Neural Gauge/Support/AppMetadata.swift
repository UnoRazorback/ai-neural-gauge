import Darwin
import Foundation

struct AppMetadata: Equatable, Sendable {
    let version: String?
    let build: String?
    let macOSVersion: String
    let macOSBuild: String
    let modelIdentifier: String
    let architecture: String

    var versionDisplay: String {
        guard let version, let build else { return "Version unavailable" }
        return "Version \(version) (\(build))"
    }
}

protocol AppMetadataProviding: Sendable {
    var metadata: AppMetadata { get }
}

struct SystemAppMetadataProvider: AppMetadataProviding {
    let metadata: AppMetadata

    init(
        infoDictionary: [String: Any] = Bundle.main.infoDictionary ?? [:],
        processInfo: ProcessInfo = .processInfo,
        modelIdentifier: @escaping @Sendable () -> String = { Self.systemModelIdentifier() },
        architecture: @escaping @Sendable () -> String = { Self.systemArchitecture() }
    ) {
        let operatingSystemVersion = processInfo.operatingSystemVersion
        metadata = AppMetadata(
            version: Self.stringValue(for: "CFBundleShortVersionString", in: infoDictionary),
            build: Self.stringValue(for: "CFBundleVersion", in: infoDictionary),
            macOSVersion: "\(operatingSystemVersion.majorVersion).\(operatingSystemVersion.minorVersion)",
            macOSBuild: Self.buildNumber(from: processInfo.operatingSystemVersionString),
            modelIdentifier: modelIdentifier(),
            architecture: architecture()
        )
    }

    private static func stringValue(for key: String, in infoDictionary: [String: Any]) -> String? {
        guard let value = infoDictionary[key] as? String, !value.isEmpty else { return nil }
        return value
    }

    private static func buildNumber(from operatingSystemVersionString: String) -> String {
        guard let buildRange = operatingSystemVersionString.range(of: "Build "),
              let closingParenthesis = operatingSystemVersionString[buildRange.upperBound...].firstIndex(of: ")")
        else {
            return "unavailable"
        }
        return String(operatingSystemVersionString[buildRange.upperBound ..< closingParenthesis])
    }

    private static func systemModelIdentifier() -> String {
        var length: size_t = 0
        guard sysctlbyname("hw.model", nil, &length, nil, 0) == 0, length > 1 else {
            return "unavailable"
        }

        var buffer = [CChar](repeating: 0, count: Int(length))
        guard sysctlbyname("hw.model", &buffer, &length, nil, 0) == 0 else {
            return "unavailable"
        }
        return String(cString: buffer)
    }

    private static func systemArchitecture() -> String {
        #if arch(arm64)
            "arm64"
        #else
            "unavailable"
        #endif
    }
}
