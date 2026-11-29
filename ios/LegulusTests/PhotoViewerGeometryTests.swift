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
    private let natural: CGFloat = 400 * 4 / 3

    func testPinned_RoomEnough_WholePhotoCentredBelowStatusBar() {
        let photo = PhotoViewerGeometry.pinned(portrait, width: 400, visibleTop: 50, panelTop: 700)
        XCTAssertEqual(photo.frame, photo.image)
        XCTAssertEqual(photo.frame.width, 400)
        XCTAssertEqual(photo.frame.height, natural, accuracy: 0.001)
        XCTAssertEqual(photo.frame.midY, 50 + 650 / 2, accuracy: 0.001)
    }

    func testPinned_LessRoom_MiddleStaysInTheVisiblePart() {
        let photo = PhotoViewerGeometry.pinned(portrait, width: 400, visibleTop: 50, panelTop: 400)
        // Mitte des Fotos = Mitte zwischen Statusleiste und Info.
        XCTAssertEqual(photo.image.midY, 225, accuracy: 0.001)
        XCTAssertEqual(photo.image.height, natural, accuracy: 0.001)
        // Der Rahmen reicht bis unter die Notch, unten bis zur Info.
        XCTAssertEqual(photo.frame.minY, 0)
        XCTAssertEqual(photo.frame.maxY, 400, accuracy: 0.001)
    }

    func testPinned_BelowMinimum_MovesOutAtTheTop() {
        // Mindesthöhe sichtbar: 60 % der Breite = 240 pt.
        let atMinimum = PhotoViewerGeometry.pinned(portrait, width: 400, visibleTop: 50, panelTop: 290)
        let further = PhotoViewerGeometry.pinned(portrait, width: 400, visibleTop: 50, panelTop: 190)
        XCTAssertEqual(further.image.minY, atMinimum.image.minY - 100, accuracy: 0.001)
        XCTAssertEqual(further.frame.maxY, 190, accuracy: 0.001)
        XCTAssertEqual(further.frame.height, atMinimum.frame.height, accuracy: 0.001)
    }

    func testPinned_FlatPhotoNeverTallerThanItself() {
        let flat = CGSize(width: 4000, height: 1000)
        let photo = PhotoViewerGeometry.pinned(flat, width: 400, visibleTop: 50, panelTop: 700)
        XCTAssertEqual(photo.frame.height, 100, accuracy: 0.001)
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
