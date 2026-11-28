import Foundation
import ImageIO

/// Position from a photo's GPS block, WGS84, signed.
struct PhotoCoordinate: Equatable {
    let latitude: Double
    let longitude: Double
    /// Metres above sea level; nil when the photo has none.
    let altitude: Double?
}

/// What the photo viewer's info panel shows about one photo, read from
/// the file itself (EXIF, TIFF, GPS). Every field is optional: imported
/// photos and Simulator pictures often carry next to nothing.
///
/// How photo metadata is stored on the sample is a separate feature;
/// this only reads what is already in the file.
struct PhotoDetails: Equatable {
    var capturedAt: Date?
    /// Upright size, i.e. after the EXIF orientation is applied.
    var pixelWidth: Int?
    var pixelHeight: Int?
    var fileSize: Int64?
    var cameraModel: String?
    var lensModel: String?
    /// Millimetres.
    var focalLength: Double?
    var fNumber: Double?
    /// Seconds.
    var exposureTime: Double?
    var iso: Int?
    var coordinate: PhotoCoordinate?

    /// Reads a stored photo (path relative to Documents). Empty when the
    /// file is missing or unreadable.
    static func read(relativePath: String) -> PhotoDetails {
        guard let url = PhotoStorage.absoluteURL(forRelative: relativePath),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe)
        else { return PhotoDetails() }
        var details = read(data: data)
        details.fileSize = Int64(data.count)
        return details
    }

    static func read(data: Data) -> PhotoDetails {
        var details = PhotoDetails()
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return details }

        let width = properties[kCGImagePropertyPixelWidth] as? Int
        let height = properties[kCGImagePropertyPixelHeight] as? Int
        // Orientations 5–8 are rotated by 90°: width and height swap.
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        if (5 ... 8).contains(orientation) {
            details.pixelWidth = height
            details.pixelHeight = width
        } else {
            details.pixelWidth = width
            details.pixelHeight = height
        }

        let metadata = PhotoMetadataReader.read(data, fallbackZone: .current)
        details.capturedAt = metadata.capturedAt
        if let coordinate = metadata.coordinate {
            let gps = properties[kCGImagePropertyGPSDictionary] as? [CFString: Any]
            details.coordinate = PhotoCoordinate(
                latitude: coordinate.lat,
                longitude: coordinate.lon,
                altitude: gps.flatMap(altitude)
            )
        }

        if let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            details.cameraModel = nonEmpty(tiff[kCGImagePropertyTIFFModel])
        }
        if let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            details.lensModel = nonEmpty(exif[kCGImagePropertyExifLensModel])
            details.focalLength = number(exif[kCGImagePropertyExifFocalLength])
            details.fNumber = number(exif[kCGImagePropertyExifFNumber])
            details.exposureTime = number(exif[kCGImagePropertyExifExposureTime])
            details.iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber])?.first?.intValue
        }
        return details
    }

    // MARK: - private

    private static func altitude(from gps: [CFString: Any]) -> Double? {
        guard let value = number(gps[kCGImagePropertyGPSAltitude]) else { return nil }
        let belowSeaLevel = number(gps[kCGImagePropertyGPSAltitudeRef]) == 1
        return belowSeaLevel ? -abs(value) : value
    }

    private static func number(_ value: Any?) -> Double? {
        switch value {
        case let number as NSNumber: number.doubleValue
        case let text as String: Double(text)
        default: nil
        }
    }

    private static func nonEmpty(_ value: Any?) -> String? {
        guard let text = (value as? String)?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
        return text
    }
}
