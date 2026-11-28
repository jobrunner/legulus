import Foundation

/// Builds `PhotoStack`s from the local stores and resolves sample code
/// and fieldtrip for each photo. Lookups are cached per call, so a list
/// of photos from a handful of samples costs a handful of reads.
struct PhotoStackBuilder {
    let photos: LocalPhotoStore
    let samples: LocalSampleStore
    let fieldtrips: LocalFieldtripStore

    /// All photos, newest first (the photo list).
    func all() -> PhotoStack {
        PhotoStack(origin: .all, items: items(for: (try? photos.fetchAll()) ?? []))
    }

    /// The photos of one sample, oldest first (the editor's strip).
    func sample(_ id: String) -> PhotoStack {
        PhotoStack(origin: .sample(id: id), items: items(for: (try? photos.fetchBySample(id)) ?? []))
    }

    private func items(for photos: [LocalPhoto]) -> [PhotoStackItem] {
        var sampleCache: [String: LocalSample?] = [:]
        var fieldtripCache: [String: LocalFieldtrip?] = [:]
        return photos.map { photo in
            let sample: LocalSample?
            if let cached = sampleCache[photo.sampleId] {
                sample = cached
            } else {
                sample = try? samples.fetchById(photo.sampleId)
                sampleCache[photo.sampleId] = sample
            }
            var fieldtrip: LocalFieldtrip?
            if let fieldtripID = sample?.fieldtrip {
                if let cached = fieldtripCache[fieldtripID] {
                    fieldtrip = cached
                } else {
                    fieldtrip = try? fieldtrips.fetchById(fieldtripID)
                    fieldtripCache[fieldtripID] = fieldtrip
                }
            }
            return PhotoStackItem(
                photo: photo,
                sampleCode: sample?.sampleID,
                fieldtripID: fieldtrip?.id,
                fieldtripTitle: fieldtrip.map(Self.title(of:))
            )
        }
    }

    /// The fieldtrip's title, or its collecting day as a date in the
    /// device locale when it has none.
    static func title(of fieldtrip: LocalFieldtrip) -> String {
        guard fieldtrip.title.isEmpty else { return fieldtrip.title }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let day = parser.date(from: fieldtrip.collectingDay) else { return fieldtrip.collectingDay }
        return day.formatted(.dateTime.day().month().year())
    }
}
