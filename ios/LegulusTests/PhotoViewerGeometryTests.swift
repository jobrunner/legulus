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

    /// Platz zwischen den Leisten: von 100 (unter der oberen Leiste) bis
    /// 660 (über dem Filmstreifen), unten also mehr belegt als oben.
    private let room = CGRect(x: 0, y: 100, width: 400, height: 560)

    func testPlaced_FitsInRoom_SitsInTheMiddleOfTheScreen() {
        // 4:3 quer: 400 × 300, Mitte des Bildschirms ist 400.
        let rect = PhotoViewerGeometry.placed(CGSize(width: 4000, height: 3000), in: room, centredIn: screen)
        XCTAssertEqual(rect, CGRect(x: 0, y: 250, width: 400, height: 300))
    }

    func testPlaced_MiddleWouldReachTheStrip_MovesUpJustEnough() {
        // Quadratisch: 400 × 400 hätte in der Mitte unten 600, passt
        // also noch; bei Platz bis 560 rückt es an den Filmstreifen.
        let shorter = CGRect(x: 0, y: 100, width: 400, height: 460)
        let rect = PhotoViewerGeometry.placed(CGSize(width: 1000, height: 1000), in: shorter, centredIn: screen)
        XCTAssertEqual(rect, CGRect(x: 0, y: 160, width: 400, height: 400))
    }

    func testPlaced_TallerThanRoom_FillsTheRoomHeight() {
        let rect = PhotoViewerGeometry.placed(CGSize(width: 1000, height: 2000), in: room, centredIn: screen)
        XCTAssertEqual(rect, CGRect(x: 60, y: 100, width: 280, height: 560))
    }

    func testContentTop_FitsInRoom_PlacedLikeTheFlight() {
        XCTAssertEqual(PhotoViewerGeometry.contentTop(height: 300, in: room, centredIn: screen), 250)
    }

    func testContentTop_NarrowPhotoRoundedAboveRoomHeight_StaysInTheRoom() {
        // 80 × 300 auf 509 Höhe skaliert ergibt 509.00000000000006: das
        // Foto füllt den Raum und darf nicht auf die Bildschirmmitte
        // (145.5) rutschen, sonst ragt es in den Filmstreifen.
        let narrowRoom = CGRect(x: 0, y: 100, width: 400, height: 509)
        let fitted = PhotoViewerGeometry.fitted(CGSize(width: 80, height: 300), in: narrowRoom)
        XCTAssertGreaterThan(fitted.height, narrowRoom.height)
        let top = PhotoViewerGeometry.contentTop(height: fitted.height, in: narrowRoom, centredIn: screen)
        XCTAssertEqual(top, 100, accuracy: 0.001)
    }

    func testContentTop_ZoomedBeyondRoom_CentredOnTheScreen() {
        XCTAssertEqual(PhotoViewerGeometry.contentTop(height: 700, in: room, centredIn: screen), 50)
    }

    func testContentTop_ZoomedBeyondScreen_StartsAtTheTop() {
        XCTAssertEqual(PhotoViewerGeometry.contentTop(height: 1200, in: room, centredIn: screen), 0)
    }

    func testMaximumZoom_OneSourcePixelBecomesSixDevicePixels() {
        // 4032 px lang, eingepasst 524 pt bei 3× = 1572 Gerätepixel:
        // 4032 × 6 / 1572 ≈ 15,4.
        let zoom = PhotoViewerGeometry.maximumZoom(sourceLongEdge: 4032, fittedLongEdge: 524, displayScale: 3)
        XCTAssertEqual(zoom, 4032 * 6 / 1572, accuracy: 0.001)
    }

    func testMaximumZoom_NeverBelowFour() {
        // Kleines Bild: 800 × 6 / 1572 ≈ 3,1, also bleibt es bei 4.
        XCTAssertEqual(PhotoViewerGeometry.maximumZoom(sourceLongEdge: 800, fittedLongEdge: 524, displayScale: 3), 4)
        // Unbekannte Größe.
        XCTAssertEqual(PhotoViewerGeometry.maximumZoom(sourceLongEdge: nil, fittedLongEdge: 524, displayScale: 3), 4)
    }

    func testFittingScale_FullWhileItFits() {
        XCTAssertEqual(PhotoViewerGeometry.fittingScale(content: 248, available: 315), 1)
    }

    func testFittingScale_ShrinksWhenLargeTextMakesItWider() {
        // AX5 auf 375 pt: 2 × 139 + 2 × 158 = 594 pt Knöpfe, 303 pt Platz.
        XCTAssertEqual(PhotoViewerGeometry.fittingScale(content: 594, available: 303), 303.0 / 594, accuracy: 0.0001)
        XCTAssertEqual(PhotoViewerGeometry.fittingScale(content: 594, available: -10), 0)
    }

    func testSameShape_ThumbnailAndLargePictureOfOnePhoto() {
        // Vorschau 300 × 225 (gerundet) und großes Bild 3072 × 2304.
        XCTAssertTrue(PhotoViewerGeometry.sameShape(CGSize(width: 300, height: 225), CGSize(width: 3072, height: 2304)))
        XCTAssertTrue(PhotoViewerGeometry.sameShape(CGSize(width: 301, height: 225), CGSize(width: 3072, height: 2304)))
        XCTAssertFalse(PhotoViewerGeometry.sameShape(CGSize(width: 225, height: 300), CGSize(width: 3072, height: 2304)))
        XCTAssertFalse(PhotoViewerGeometry.sameShape(.zero, CGSize(width: 3072, height: 2304)))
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

    func testPinned_RoomEnough_WholePhotoSitsOnThePanel() {
        let photo = PhotoViewerGeometry.pinned(portrait, width: 400, visibleTop: 50, panelTop: 700)
        XCTAssertEqual(photo.frame, photo.image)
        XCTAssertEqual(photo.frame.width, 400)
        XCTAssertEqual(photo.frame.height, natural, accuracy: 0.001)
        XCTAssertEqual(photo.frame.maxY, 700, accuracy: 0.001)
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
