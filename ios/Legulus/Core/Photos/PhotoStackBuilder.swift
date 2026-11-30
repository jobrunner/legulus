import Foundation

/// Builds `PhotoStack`s from the local stores and resolves sample code
/// and fieldtrip for each photo: two reads per stack (all samples, then
/// all fieldtrips involved), however many samples the photos come from.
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
        let sampleList = (try? samples.fetchByIds(Set(photos.map(\.sampleId)))) ?? []
        let samplesByID = Dictionary(sampleList.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let fieldtripList = (try? fieldtrips.fetchByIds(Set(sampleList.compactMap(\.fieldtrip)))) ?? []
        let fieldtripsByID = Dictionary(fieldtripList.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return photos.map { photo in
            let sample = samplesByID[photo.sampleId]
            let fieldtrip = sample?.fieldtrip.flatMap { fieldtripsByID[$0] }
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
