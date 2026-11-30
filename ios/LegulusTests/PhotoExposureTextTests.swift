@testable import Legulus
import XCTest

/// Die Belichtungszeit im Info-Panel gibt wieder, was die Datei sagt:
/// echte Bruchteile als „1/n s“, alles andere als Dezimalzahl.
final class PhotoExposureTextTests: XCTestCase {
    private let german = Locale(identifier: "de_DE")

    func testUnitFractions() {
        XCTAssertEqual(PhotoInfoPanel.exposureText(1.0 / 250, locale: german), "1/250 s")
        XCTAssertEqual(PhotoInfoPanel.exposureText(1.0 / 3, locale: german), "1/3 s")
        XCTAssertEqual(PhotoInfoPanel.exposureText(0.5, locale: german), "1/2 s")
    }

    func testOtherValuesBelowOneSecondStayDecimal() {
        XCTAssertEqual(PhotoInfoPanel.exposureText(0.8, locale: german), "0,8 s")
        XCTAssertEqual(PhotoInfoPanel.exposureText(0.3, locale: german), "0,3 s")
        XCTAssertEqual(PhotoInfoPanel.exposureText(0.15, locale: german), "0,15 s")
    }

    func testSecondsAndLonger() {
        XCTAssertEqual(PhotoInfoPanel.exposureText(2, locale: german), "2 s")
        XCTAssertEqual(PhotoInfoPanel.exposureText(1.5, locale: german), "1,5 s")
        XCTAssertEqual(PhotoInfoPanel.exposureText(20, locale: german), "20 s")
    }
}
