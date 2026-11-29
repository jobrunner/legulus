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

    // MARK: - pinned (photo above the info panel)

    /// Hochformat 3:4 bei 400 pt Breite: natürlich 533 pt hoch.
    private let portrait = CGSize(width: 3000, height: 4000)

    func testPinned_RoomEnough_FullWidthCentredInSpace() {
        let rect = PhotoViewerGeometry.pinned(portrait, width: 400, top: 50, panelTop: 700)
        XCTAssertEqual(rect.minX, 0)
        XCTAssertEqual(rect.width, 400)
        XCTAssertEqual(rect.height, 400 * 4 / 3, accuracy: 0.001)
        XCTAssertEqual(rect.midY, 50 + 650 / 2, accuracy: 0.001)
    }

    func testPinned_PanelHigher_CropsTopAndBottom() {
        let rect = PhotoViewerGeometry.pinned(portrait, width: 400, top: 50, panelTop: 400)
        XCTAssertEqual(rect, CGRect(x: 0, y: 50, width: 400, height: 350))
    }

    func testPinned_BelowMinimum_MovesOutAtTheTop() {
        // Mindesthöhe: 60 % der Breite = 240 pt.
        let rect = PhotoViewerGeometry.pinned(portrait, width: 400, top: 50, panelTop: 200)
        XCTAssertEqual(rect, CGRect(x: 0, y: -40, width: 400, height: 240))
    }

    func testPinned_FlatPhotoNeverTallerThanItself() {
        let rect = PhotoViewerGeometry.pinned(CGSize(width: 4000, height: 1000), width: 400, top: 50, panelTop: 700)
        XCTAssertEqual(rect.height, 100, accuracy: 0.001)
    }

    func testInterpolate_Halfway() {
        let rect = PhotoViewerGeometry.interpolate(
            CGRect(x: 0, y: 0, width: 100, height: 100),
            CGRect(x: 100, y: 200, width: 300, height: 50),
            0.5
        )
        XCTAssertEqual(rect, CGRect(x: 50, y: 100, width: 200, height: 75))
    }
}
