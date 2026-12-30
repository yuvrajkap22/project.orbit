import Foundation
import XCTest
@testable import OrbitCore

final class OrbitPhase6Tests: XCTestCase {
    func testTrustedDownloadURLAcceptsRepoReleasesOnly() {
        let validLatest = URL(string: "https://github.com/yuvrajkap22/project.orbit/releases/latest/download/ORBIT.dmg")!
        let validTag = URL(string: "https://github.com/yuvrajkap22/project.orbit/releases/download/v1.2.0/ORBIT.dmg")!
        XCTAssertTrue(OrbitUpdateValidator.isTrustedDownloadURL(validLatest))
        XCTAssertTrue(OrbitUpdateValidator.isTrustedDownloadURL(validTag))

        let rejected = [
            "http://github.com/yuvrajkap22/project.orbit/releases/latest/download/ORBIT.dmg",
            "https://evil.example/yuvrajkap22/project.orbit/releases/latest/download/ORBIT.dmg",
            "https://github.com/other/project.orbit/releases/latest/download/ORBIT.dmg",
            "https://github.com/yuvrajkap22/project.orbit/archive/main.zip"
        ]
        for raw in rejected {
            XCTAssertFalse(OrbitUpdateValidator.isTrustedDownloadURL(URL(string: raw)!), "Should reject \(raw)")
        }
    }

    func testNormalizedSHA256ValidatesExact64HexChars() {
        let validUpper = String(repeating: "A1B2C3D4", count: 8)
        XCTAssertEqual(OrbitUpdateValidator.normalizedSHA256("  \(validUpper)\n"), validUpper.lowercased())

        XCTAssertNil(OrbitUpdateValidator.normalizedSHA256(nil))
        XCTAssertNil(OrbitUpdateValidator.normalizedSHA256(""))
        XCTAssertNil(OrbitUpdateValidator.normalizedSHA256("abc123"))
        XCTAssertNil(OrbitUpdateValidator.normalizedSHA256(String(repeating: "g", count: 64)))
        XCTAssertNil(OrbitUpdateValidator.normalizedSHA256(String(repeating: "a", count: 63)))
    }

    func testManifestDecodesWithAndWithoutSHA256() throws {
        let legacyJSON = #"{"version":"1.1.7","headline":"Orbit","releaseNotes":["Note"],"downloadURL":"https://github.com/yuvrajkap22/project.orbit/releases/latest/download/ORBIT.dmg"}"#
        let legacy = try JSONDecoder().decode(OrbitUpdateManifest.self, from: Data(legacyJSON.utf8))
        XCTAssertNil(legacy.sha256)
        XCTAssertTrue(OrbitUpdateValidator.isTrustedDownloadURL(try XCTUnwrap(legacy.downloadURL)))

        let digest = String(repeating: "0123456789abcdef", count: 4)
        let withHashJSON = #"{"version":"1.2.0","headline":"Orbit","releaseNotes":["Note"],"sha256":"\#(digest)"}"#
        let withHash = try JSONDecoder().decode(OrbitUpdateManifest.self, from: Data(withHashJSON.utf8))
        XCTAssertEqual(OrbitUpdateValidator.normalizedSHA256(withHash.sha256), digest)
    }

    func testReleaseHistoryReflectsCurrentVersionNotes() {
        let notes = OrbitReleaseHistory.current(version: "1.1.12")
        XCTAssertEqual(notes.version, "1.1.12")
        XCTAssertTrue(notes.headline.localizedCaseInsensitiveContains("Developer Cache Cleanup"))
    }
}
