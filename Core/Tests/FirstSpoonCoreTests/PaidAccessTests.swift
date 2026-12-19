import XCTest
import FirstSpoonCore

final class PaidAccessTests: XCTestCase {
    func testOnlyPrimaryRussianLanguage() {
        for language in ["ru", "RU-kz", "ru_US", "ru-Cyrl-DE"] {
            XCTAssertTrue(PaidAccess.allowed([language, "en"]))
        }
        for language in ["en-RU", "kk", "uk-UA", "be", "hy", "az", "fr", ""] {
            XCTAssertFalse(PaidAccess.allowed([language, "ru"]))
        }
        XCTAssertFalse(PaidAccess.allowed([]))
    }
}
