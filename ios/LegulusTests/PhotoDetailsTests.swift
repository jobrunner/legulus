import CoreLocation
import ImageIO
@testable import Legulus
import UIKit
import UniformTypeIdentifiers
import XCTest

/// Der Metadaten-Bereich des Foto-Viewers zeigt, was in der Datei steht,
/// und nur das.
final class PhotoDetailsTests: XCTestCase {
    func testRead_PlainJPEG_HasOnlyPixelSize() throws {
        let details = try PhotoDetails.read(data: PhotoStorageTests.jpeg(width: 64, height: 48))
        XCTAssertEqual(details.pixelWidth, 64)
        XCTAssertEqual(details.pixelHeight, 48)
        XCTAssertNil(details.capturedAt)
        XCTAssertNil(details.cameraModel)
        XCTAssertNil(details.coordinate)
        XCTAssertNil(details.fNumber)
    }

    func testRead_Orientation6_SwapsDimensions() throws {
        let details = try PhotoDetails.read(data: PhotoStorageTests.jpeg(width: 64, height: 48, orientation: 6))
        XCTAssertEqual(details.pixelWidth, 48)
        XCTAssertEqual(details.pixelHeight, 64)
    }

    func testRead_GPSAndExif() throws {
        let location = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: 49.791234, longitude: 9.953456),
            altitude: 180,
            horizontalAccuracy: 5,
            verticalAccuracy: 3,
            timestamp: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let data = try Self.jpeg(properties: [
            kCGImagePropertyGPSDictionary: PhotoGPSMetadata.dictionary(for: location),
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifFNumber: 2.8,
                kCGImagePropertyExifISOSpeedRatings: [100],
                kCGImagePropertyExifExposureTime: 0.004,
                kCGImagePropertyExifFocalLength: 6.9,
                kCGImagePropertyExifLensModel: "Back Camera",
                kCGImagePropertyExifDateTimeOriginal: "2026:11:27 14:05:00",
                kCGImagePropertyExifOffsetTimeOriginal: "+01:00"
            ],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFModel: "iPhone"]
        ])

        let details = PhotoDetails.read(data: data)

        XCTAssertEqual(details.cameraModel, "iPhone")
        XCTAssertEqual(details.lensModel, "Back Camera")
        XCTAssertEqual(try XCTUnwrap(details.fNumber), 2.8, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(details.exposureTime), 0.004, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(details.focalLength), 6.9, accuracy: 0.01)
        XCTAssertEqual(details.iso, 100)
        XCTAssertEqual(details.capturedAt, Date(timeIntervalSince1970: 1_795_784_700))
        let coordinate = try XCTUnwrap(details.coordinate)
        XCTAssertEqual(coordinate.latitude, 49.791234, accuracy: 0.000001)
        XCTAssertEqual(coordinate.longitude, 9.953456, accuracy: 0.000001)
        XCTAssertEqual(try XCTUnwrap(coordinate.altitude), 180, accuracy: 0.1)
    }

    func testRead_MissingFile_IsEmpty() {
        XCTAssertEqual(PhotoDetails.read(relativePath: "photos/nope/nope.jpg"), PhotoDetails())
    }

    private static func jpeg(properties: [CFString: Any]) throws -> Data {
        let plain = try PhotoStorageTests.jpeg(width: 32, height: 32)
        let source = try XCTUnwrap(CGImageSourceCreateWithData(plain as CFData, nil))
        let data = NSMutableData()
        let dest = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImageFromSource(dest, source, 0, properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return data as Data
    }
}
