@testable import Legulus
import XCTest

/// Der Foto-Stack ordnet Fotos für den Viewer und entscheidet, welche
/// Zuordnungs-Links ein Foto bekommt.
final class PhotoStackTests: XCTestCase {
    private var database: Database!
    private var builder: PhotoStackBuilder!
    private var samples: LocalSampleStore!
    private var photos: LocalPhotoStore!
    // swiftlint:disable:next force_unwrapping
    private let berlin = TimeZone(identifier: "Europe/Berlin")!

    override func setUpWithError() throws {
        try super.setUpWithError()
        database = try Database(inMemory: ())
        samples = LocalSampleStore(
            database: database,
            userId: "user-a",
            timeZone: berlin,
            settings: { SampleIDSettings(cutoffHour: 5) }
        )
        photos = LocalPhotoStore(database: database)
        builder = PhotoStackBuilder(
            photos: photos,
            samples: samples,
            fieldtrips: LocalFieldtripStore(database: database)
        )
    }

    override func tearDownWithError() throws {
        builder = nil
        samples = nil
        photos = nil
        database = nil
        try super.tearDownWithError()
    }

    // MARK: - PhotoStack

    func testIndex_UnknownPhotoFallsBackToZero() {
        let stack = PhotoStack(origin: .all, items: [item("a"), item("b")])
        XCTAssertEqual(stack.index(of: "b"), 1)
        XCTAssertEqual(stack.index(of: "gone"), 0)
    }

    func testOverlayLink_HiddenInsideOwnSample() {
        let photo = item("a", sampleID: "s1", code: "261127/3")
        let stack = PhotoStack(origin: .sample(id: "s1"), items: [photo])
        XCTAssertNil(stack.overlayLink(for: photo))
    }

    func testOverlayLink_ShownInAllStack() {
        let photo = item("a", sampleID: "s1", code: "261127/3")
        let stack = PhotoStack(origin: .all, items: [photo])
        XCTAssertEqual(stack.overlayLink(for: photo), .sample(id: "s1", code: "261127/3"))
    }

    func testIsOrigin_OnlyTheStacksOwnSample() {
        let stack = PhotoStack(origin: .sample(id: "s1"), items: [])
        XCTAssertTrue(stack.isOrigin(.sample(id: "s1", code: "261127/3")))
        XCTAssertFalse(stack.isOrigin(.sample(id: "s2", code: "261127/4")))
        XCTAssertFalse(stack.isOrigin(.fieldtrip(id: "s1", title: "Main")))
        XCTAssertFalse(PhotoStack(origin: .all, items: []).isOrigin(.sample(id: "s1", code: "261127/3")))
    }

    func testRemoving_KeepsOrderAndOrigin() {
        let stack = PhotoStack(origin: .sample(id: "s1"), items: [item("a"), item("b"), item("c")])
        let rest = stack.removing("b")
        XCTAssertEqual(rest.items.map(\.id), ["a", "c"])
        XCTAssertEqual(rest.origin, .sample(id: "s1"))
        XCTAssertEqual(stack.removing("gone").items.count, 3)
    }

    func testLinks_OrderSampleThenFieldtrip() {
        let photo = item("a", sampleID: "s1", code: "261127/3", fieldtripID: "f1", fieldtripTitle: "Main")
        XCTAssertEqual(photo.links, [
            .sample(id: "s1", code: "261127/3"),
            .fieldtrip(id: "f1", title: "Main")
        ])
    }

    func testLinks_WithoutResolvedSampleOrFieldtrip_AreEmpty() {
        XCTAssertEqual(item("a").links, [])
    }

    // MARK: - PhotoStackBuilder

    func testBuilder_SampleStackResolvesCode() throws {
        let sample = try samples.createLocal(lat: 49.79, lon: 9.94, collectedFrom: Date())
        try photos.insert(photo("p1", sampleID: sample.id, createdAt: Date(timeIntervalSince1970: 10)))
        try photos.insert(photo("p2", sampleID: sample.id, createdAt: Date(timeIntervalSince1970: 20)))

        let stack = builder.sample(sample.id)

        XCTAssertEqual(stack.origin, .sample(id: sample.id))
        XCTAssertEqual(stack.items.map(\.id), ["p1", "p2"])
        XCTAssertEqual(stack.items.first?.sampleCode, sample.sampleID)
    }

    func testBuilder_AllStackIsNewestFirst() throws {
        let sample = try samples.createLocal(lat: 49.79, lon: 9.94, collectedFrom: Date())
        try photos.insert(photo("old", sampleID: sample.id, createdAt: Date(timeIntervalSince1970: 10)))
        try photos.insert(photo("new", sampleID: sample.id, createdAt: Date(timeIntervalSince1970: 20)))

        XCTAssertEqual(builder.all().items.map(\.id), ["new", "old"])
    }

    func testBuilder_AllStackResolvesEverySample() throws {
        let first = try samples.createLocal(lat: 49.79, lon: 9.94, collectedFrom: Date(timeIntervalSince1970: 1000))
        let second = try samples.createLocal(lat: 49.80, lon: 9.95, collectedFrom: Date(timeIntervalSince1970: 2000))
        try photos.insert(photo("a", sampleID: first.id, createdAt: Date(timeIntervalSince1970: 10)))
        try photos.insert(photo("b", sampleID: second.id, createdAt: Date(timeIntervalSince1970: 20)))
        try photos.insert(photo("c", sampleID: "gelöscht", createdAt: Date(timeIntervalSince1970: 30)))

        let codes = Dictionary(uniqueKeysWithValues: builder.all().items.map { ($0.id, $0.sampleCode) })

        XCTAssertEqual(codes["a"], first.sampleID)
        XCTAssertEqual(codes["b"], second.sampleID)
        XCTAssertEqual(codes["c"], .some(nil), "Foto ohne Probe bleibt ohne Code")
    }

    func testBuilder_EmptyStack() {
        XCTAssertTrue(builder.all().items.isEmpty)
        XCTAssertTrue(builder.sample("nope").items.isEmpty)
    }

    // MARK: - helpers

    private func photo(_ id: String, sampleID: String, createdAt: Date = Date()) -> LocalPhoto {
        LocalPhoto(
            id: id,
            sampleId: sampleID,
            localPath: "photos/\(sampleID)/\(id).jpg",
            backendId: nil,
            syncStatus: .pending,
            syncError: nil,
            clientUuid: id,
            clientUpdatedAt: createdAt,
            createdAt: createdAt
        )
    }

    private func item(
        _ id: String,
        sampleID: String = "s",
        code: String? = nil,
        fieldtripID: String? = nil,
        fieldtripTitle: String? = nil
    ) -> PhotoStackItem {
        PhotoStackItem(
            photo: photo(id, sampleID: sampleID),
            sampleCode: code,
            fieldtripID: fieldtripID,
            fieldtripTitle: fieldtripTitle
        )
    }
}
