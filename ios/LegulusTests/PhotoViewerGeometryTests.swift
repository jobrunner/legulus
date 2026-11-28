@testable import Legulus
import XCTest

/// Die Flug-Animation des Foto-Viewers startet und landet genau dort,
/// wo das Foto gerade zu sehen ist.
final class PhotoViewerGeometryTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 400, height: 800)

    func testFitted_LandscapeFillsWidthCentred() {
        let rect = PhotoViewerGeometry.fitted(CGSize(width: 4000, height: 3000), in: screen)
        XCTAssertEqual(rect, CGRect(x: 0, y: 250, width: 400, height: 300))
    }

    func testFitted_PortraitFillsHeightCentred() {
        let rect = PhotoViewerGeometry.fitted(CGSize(width: 1000, height: 4000), in: screen)
        XCTAssertEqual(rect, CGRect(x: 100, y: 0, width: 200, height: 800))
    }

    func testFitted_EmptyImageKeepsBounds() {
        XCTAssertEqual(PhotoViewerGeometry.fitted(.zero, in: screen), screen)
    }

    func testDisplayed_ScalesAroundCentreThenMoves() {
        let fitted = CGRect(x: 0, y: 250, width: 400, height: 300)
        let rect = PhotoViewerGeometry.displayed(
            fitted,
            scale: 0.5,
            around: CGPoint(x: 200, y: 400),
            offset: CGSize(width: 10, height: 100)
        )
        XCTAssertEqual(rect, CGRect(x: 110, y: 425, width: 200, height: 150))
    }

    func testDismissProgress_GrowsWithSwipeDownOnly() {
        XCTAssertEqual(PhotoViewerGeometry.dismissProgress(dragHeight: -50, screenHeight: 800), 0)
        XCTAssertEqual(PhotoViewerGeometry.dismissProgress(dragHeight: 200, screenHeight: 800), 0.5)
        XCTAssertEqual(PhotoViewerGeometry.dismissProgress(dragHeight: 2000, screenHeight: 800), 1)
    }
}
