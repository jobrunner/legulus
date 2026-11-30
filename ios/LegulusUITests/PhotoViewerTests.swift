import CoreLocation
import XCTest

/// Foto-Viewer aus dem Foto-Streifen einer Probe und aus der Fotoliste:
/// blättern (ohne Umlauf), zoomen, Details aufziehen, Leisten ausblenden,
/// schließen, über den Chip zur Probe. Die Fotos kommen über „Probe
/// nachtragen → Aus Foto“ aus der Mediathek des Simulators; die
/// Test-Instanz wird vor jedem Lauf neu aufgesetzt.
final class PhotoViewerTests: XCTestCase {
    /// Der Chip auf dem Foto („Probe 120808/1“). Über den Identifier, nicht
    /// über das Label: das Info-Panel liegt vorab gebaut und versteckt im
    /// Viewer, und der Elementbaum von XCUITest enthält seine Zeilen
    /// („Probe, 120808/1“), obwohl VoiceOver sie nicht erreicht.
    private static let sampleChip = NSPredicate(format: "identifier == 'photoContextLink'")

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testViewerPagesShowsDetailsAndCloses() {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 49.681, longitude: 10.0406))
        let app = TestBackend.launchApp(signedIn: true, resetLocationPermission: true)
        let start = app.buttons["Neue Probe anlegen"]
        XCTAssertTrue(start.waitForExistence(timeout: 15), "Startansicht erscheint nicht")

        // Zwei nachgetragene Proben mit je einem Foto.
        addRetrospectiveSample(app, photoIndex: 0)
        app.buttons["Zurück"].tap()
        addRetrospectiveSample(app, photoIndex: 1)

        checkViewerFromSampleStrip(app)
        app.buttons["Zurück"].tap()
        checkViewerFromGallery(app)
    }

    /// Bei größter Schrift (AX5) passt die Werkzeugleiste auf den
    /// Bildschirm: alle Knöpfe ganz zu sehen und antippbar.
    @MainActor
    func testToolbarFitsWithLargestText() {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 49.681, longitude: 10.0406))
        let app = TestBackend.launchApp(
            signedIn: true,
            resetLocationPermission: true,
            contentSize: "UICTContentSizeCategoryAccessibilityXXXL"
        )
        XCTAssertTrue(app.buttons["Probe nachtragen"].waitForExistence(timeout: 15), "Startansicht erscheint nicht")
        addRetrospectiveSample(app, photoIndex: 0)
        let thumb = app.buttons["Foto 1 von 1"]
        XCTAssertTrue(thumb.waitForExistence(timeout: 10), "Foto-Streifen zeigt das Foto nicht")
        thumb.tap()
        XCTAssertTrue(app.images["Foto 1 von 1"].waitForExistence(timeout: 5), "Viewer öffnet nicht")
        attachScreenshot(app, "viewer-ax5")
        let screen = app.frame
        for label in ["Teilen", "Favorit", "Details", "Löschen"] {
            let button = app.buttons[label]
            XCTAssertTrue(button.exists, "„\(label)“ fehlt")
            XCTAssertTrue(screen.contains(button.frame), "„\(label)“ ragt bei AX5 über den Bildschirm: \(button.frame)")
        }
        XCTAssertTrue(app.buttons["Löschen"].isHittable, "„Löschen“ ist bei AX5 nicht antippbar")
        // Das Datum passt bei AX-Größen nicht neben den Zurück-Knopf; es
        // steht dann nur in den Details.
        XCTAssertFalse(
            app.descendants(matching: .any)["photoViewerTitle"].exists,
            "Titel erscheint bei AX5, obwohl er nicht passt"
        )

        // Aufräumen: Die Test-Instanz wird nur einmal pro Lauf neu
        // aufgesetzt, und der andere Test zählt die Fotos der Liste.
        // Nebenbei: „Löschen“ ist auch bei AX5 bedienbar.
        app.buttons["Löschen"].tap()
        let confirm = app.sheets.buttons["Löschen"].exists
            ? app.sheets.buttons["Löschen"]
            : app.buttons.matching(NSPredicate(format: "label == 'Löschen'")).element(boundBy: 1)
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Rückfrage zum Löschen fehlt bei AX5")
        confirm.tap()
        XCTAssertTrue(app.images["Foto 1 von 1"].waitForNonExistence(timeout: 5), "Letztes Foto gelöscht, Viewer bleibt offen")
    }

    // MARK: - steps

    /// Aus dem Foto-Streifen: Stack = Fotos dieser Probe, kein Chip;
    /// Details auf- und zuziehen, nach unten wischen schließt.
    @MainActor
    private func checkViewerFromSampleStrip(_ app: XCUIApplication) {
        let thumb = app.buttons["Foto 1 von 1"]
        XCTAssertTrue(thumb.waitForExistence(timeout: 10), "Foto-Streifen zeigt das Foto nicht")
        thumb.tap()
        let page = app.images["Foto 1 von 1"]
        XCTAssertTrue(page.waitForExistence(timeout: 5), "Viewer öffnet nicht")
        // Die Leisten sind gleich mit dem Öffnen da, nicht erst danach.
        XCTAssertTrue(app.buttons["Details"].exists, "Werkzeugleiste fehlt beim Öffnen")
        XCTAssertTrue(app.buttons["Löschen"].exists, "Löschen fehlt in der Werkzeugleiste")
        XCTAssertFalse(
            app.buttons.matching(Self.sampleChip).firstMatch.exists,
            "In der eigenen Probe gehört kein Probe-Chip aufs Foto"
        )
        attachScreenshot(app, "viewer-from-sample")

        // Offen oder zu zeigt „Details“ als ausgewählt; die Texte des Panels
        // stehen auch versteckt im Elementbaum.
        let details = app.buttons["Details"]
        page.swipeUp()
        XCTAssertTrue(waitForSelection(details, true), "Details erscheinen nicht")
        let infoPage = app.scrollViews["photoInfoPage"]
        XCTAssertTrue(waitForHittable(infoPage), "Detailseite rastet nicht ein")
        attachScreenshot(app, "viewer-info")
        // Aus der Probe geöffnet führt keine Zeile zurück in dieselbe Probe.
        XCTAssertFalse(
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Probe,'")).firstMatch.exists,
            "Die Details verlinken auf die Probe, aus der der Viewer kommt"
        )
        // Foto und Details scrollen als eine Seite.
        let fileSection = infoPage.staticTexts.matching(NSPredicate(format: "label ==[c] 'Datei'")).firstMatch
        let before = fileSection.frame.minY
        app.swipeUp()
        XCTAssertLessThan(fileSection.frame.minY, before, "Die Detailseite scrollt nicht als Ganzes")
        attachScreenshot(app, "viewer-info-scrolled")
        // Die Werkzeugleiste bleibt bei den Details sichtbar, „Details“
        // schließt sie wieder.
        XCTAssertTrue(details.exists, "Werkzeugleiste fehlt bei den Details")
        details.tap()
        XCTAssertTrue(waitForSelection(details, false), "Details schließen nicht")
        // Der Knopf öffnet die Details auch.
        details.tap()
        XCTAssertTrue(waitForSelection(details, true), "„Details“ öffnet die Details nicht")
        XCTAssertTrue(waitForHittable(infoPage), "Detailseite rastet nach dem Knopf nicht ein")
        // Die Seite über ihren Anfang hinaus nach unten ziehen schließt sie.
        infoPage.swipeDown(velocity: .fast)
        XCTAssertTrue(waitForSelection(details, false), "Herunterziehen schließt die Details nicht")
        page.swipeDown()
        XCTAssertTrue(app.textFields["Sample-Code"].waitForExistence(timeout: 5), "Viewer schließt nicht")
    }

    /// Aus der Fotoliste: Stack über alle Fotos, Chip zur Probe; blättern
    /// ohne Umlauf, Zoom, Leisten ausblenden.
    @MainActor
    private func checkViewerFromGallery(_ app: XCUIApplication) {
        let photosRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Fotos'")).firstMatch
        XCTAssertTrue(photosRow.waitForExistence(timeout: 10), "Fotos fehlt auf der Startansicht")
        photosRow.tap()
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Foto zu Probe'")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 5), "Fotoliste ist leer")
        tile.tap()

        let first = app.images["Foto 1 von 2"]
        XCTAssertTrue(first.waitForExistence(timeout: 5), "Viewer öffnet nicht mit beiden Fotos")
        let chip = app.buttons.matching(Self.sampleChip).firstMatch
        XCTAssertTrue(chip.exists, "Probe-Chip fehlt in der Fotoliste")
        attachScreenshot(app, "viewer-from-gallery")

        // Am Anfang geht es nicht weiter zurück (und der Viewer bleibt offen).
        first.swipeRight()
        XCTAssertTrue(app.images["Foto 1 von 2"].waitForExistence(timeout: 2))
        // Gezoomt verschiebt Wischen das Foto, statt zu blättern. Die
        // beiden Fotos haben verschiedene Aufnahmedaten: bleibt der Titel
        // gleich, ist das erste Foto noch zu sehen.
        let title = app.descendants(matching: .any)["photoViewerTitle"]
        let firstTitle = title.label
        let firstChipLabel = chip.label
        first.pinch(withScale: 3, velocity: 2)
        first.swipeLeft()
        XCTAssertEqual(title.label, firstTitle, "Gezoomt darf nicht geblättert werden")
        first.doubleTap()

        first.swipeLeft()
        let second = app.images["Foto 2 von 2"]
        XCTAssertTrue(second.waitForExistence(timeout: 5), "Links wischen blättert nicht weiter")
        // Am Ende auch nicht weiter vor.
        second.swipeLeft()
        XCTAssertTrue(app.images["Foto 2 von 2"].waitForExistence(timeout: 2))

        // Den Filmstreifen nach rechts ziehen wählt wieder das erste Foto
        // (der Streifen liegt über der Werkzeugleiste; für VoiceOver ist
        // er ausgeblendet, daher über Koordinaten).
        let stripY = app.buttons["Details"].frame.minY - 32
        let stripStart = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: app.frame.midX, dy: stripY))
        stripStart.press(forDuration: 0.05, thenDragTo: stripStart.withOffset(CGVector(dx: 120, dy: 0)))
        let backToFirst = expectation(for: NSPredicate(format: "label == %@", firstChipLabel), evaluatedWith: chip)
        wait(for: [backToFirst], timeout: 3)
        first.swipeLeft()
        XCTAssertTrue(second.waitForExistence(timeout: 5))

        // Einfacher Tap blendet die Leisten und den Chip aus.
        second.tap()
        XCTAssertTrue(chip.waitForNonExistence(timeout: 3), "Tap blendet den Chip nicht aus")
        attachScreenshot(app, "viewer-chrome-hidden")
        second.tap()
        XCTAssertTrue(chip.waitForExistence(timeout: 3), "Zweiter Tap blendet den Chip nicht wieder ein")

        checkLinkClosingAndDelete(app, tile: tile, chip: chip)
    }

    /// Chip öffnet die Probe; nach unten wischen und zusammenkneifen
    /// schließen den Viewer; löschen mit Rückfrage.
    @MainActor
    private func checkLinkClosingAndDelete(_ app: XCUIApplication, tile: XCUIElement, chip: XCUIElement) {
        let first = app.images["Foto 1 von 2"]
        let second = app.images["Foto 2 von 2"]

        // Der Chip schließt den Viewer und öffnet die Probe; zurück geht
        // es in die Fotoliste.
        chip.tap()
        XCTAssertTrue(app.textFields["Sample-Code"].waitForExistence(timeout: 5), "Chip öffnet die Probe nicht")
        app.buttons["Zurück"].tap()
        XCTAssertTrue(tile.waitForExistence(timeout: 5), "Zurück führt nicht in die Fotoliste")

        // Nach dem Blättern schließt Wischen nach unten zur Fotoliste.
        tile.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.swipeLeft()
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        second.swipeDown()
        XCTAssertTrue(second.waitForNonExistence(timeout: 5), "Viewer schließt nicht")
        // Danach ist die Liste wieder bedienbar: der Viewer geht erneut
        // auf, „Zurück“ schließt ihn.
        tile.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 5), "Fotoliste reagiert nach dem Schließen nicht")
        app.buttons["Zurück"].tap()
        XCTAssertTrue(first.waitForNonExistence(timeout: 5), "„Zurück“ schließt den Viewer nicht")

        // Gezoomt schließt „Zurück“ ebenso; der Flug startet am Ausschnitt.
        tile.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.pinch(withScale: 3, velocity: 2)
        app.buttons["Zurück"].tap()
        XCTAssertTrue(first.waitForNonExistence(timeout: 5), "„Zurück“ schließt den gezoomten Viewer nicht")

        // Zusammenkneifen schließt wie Wischen nach unten.
        tile.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.pinch(withScale: 0.4, velocity: -2)
        XCTAssertTrue(first.waitForNonExistence(timeout: 5), "Zusammenkneifen schließt den Viewer nicht")

        // Löschen mit Rückfrage: es bleibt das andere Foto.
        tile.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        app.buttons["Löschen"].tap()
        let confirm = app.sheets.buttons["Löschen"].exists
            ? app.sheets.buttons["Löschen"]
            : app.buttons.matching(NSPredicate(format: "label == 'Löschen'")).element(boundBy: 1)
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Rückfrage zum Löschen fehlt")
        confirm.tap()
        XCTAssertTrue(app.images["Foto 1 von 1"].waitForExistence(timeout: 5), "Gelöschtes Foto bleibt im Viewer")
    }

    // MARK: - helpers

    private func waitForSelection(_ element: XCUIElement, _ selected: Bool) -> Bool {
        let predicate = NSPredicate(format: "isSelected == %@", NSNumber(value: selected))
        return XCTWaiter().wait(for: [expectation(for: predicate, evaluatedWith: element)], timeout: 5) == .completed
    }

    private func waitForHittable(_ element: XCUIElement) -> Bool {
        let predicate = NSPredicate(format: "isHittable == true")
        return XCTWaiter().wait(for: [expectation(for: predicate, evaluatedWith: element)], timeout: 5) == .completed
    }

    /// „Probe nachtragen → Aus Foto“ mit einem Foto der Mediathek; endet
    /// im Sample-Editor der neuen Probe.
    @MainActor
    private func addRetrospectiveSample(_ app: XCUIApplication, photoIndex: Int) {
        let retro = app.buttons["Probe nachtragen"]
        XCTAssertTrue(retro.waitForExistence(timeout: 10), "„Probe nachtragen“ fehlt")
        retro.tap()
        let fromPhoto = app.buttons["Aus Foto"]
        XCTAssertTrue(fromPhoto.waitForExistence(timeout: 5))
        fromPhoto.tap()
        let images = app.images
            .matching(NSPredicate(format: "label BEGINSWITH 'Photo' OR label BEGINSWITH 'Foto'"))
        // Bei großer Schrift füllt der Hinweis zum privaten Zugriff den
        // Picker; die Fotos liegen darunter.
        for _ in 0 ..< 3 where !images.firstMatch.waitForExistence(timeout: 4) {
            app.swipeUp()
        }
        XCTAssertTrue(images.firstMatch.waitForExistence(timeout: 10), "Mediathek zeigt keine Fotos")
        // Die Zellen des Pickers gelten als nicht „hittable“, ein Tap auf
        // ihre Mitte wählt trotzdem.
        images.element(boundBy: photoIndex)
            .coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .tap()
        XCTAssertTrue(
            app.textFields["Sample-Code"].waitForExistence(timeout: 30),
            "Nachgetragene Probe öffnet nicht"
        )
    }

    @MainActor
    private func attachScreenshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
