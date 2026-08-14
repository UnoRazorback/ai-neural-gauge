import Foundation
import XCTest
@testable import AI_Neural_Gauge

final class AppMetadataTests: XCTestCase {
    func testMetadataFormatsInstalledVersionAndBuild() {
        let metadata = AppMetadata(
            version: "0.3.2",
            build: "5",
            macOSVersion: "27.0",
            macOSBuild: "26A000",
            modelIdentifier: "Mac17,3",
            architecture: "arm64"
        )

        XCTAssertEqual(metadata.versionDisplay, "Version 0.3.2 (5)")
    }

    func testMissingBundleMetadataIsUnavailable() {
        let provider = SystemAppMetadataProvider(
            infoDictionary: [:],
            processInfo: .processInfo,
            modelIdentifier: { "Mac17,3" },
            architecture: { "arm64" }
        )

        XCTAssertEqual(provider.metadata.versionDisplay, "Version unavailable")
    }
}
