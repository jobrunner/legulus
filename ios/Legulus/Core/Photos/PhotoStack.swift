import Foundation

/// Where a photo stack comes from. Decides which links a photo in the
/// viewer still needs: inside a sample, a link back to that sample is
/// pointless.
enum PhotoStackOrigin: Equatable {
    /// The photos of one sample (`LocalSample.id`).
    case sample(id: String)
    /// All photos, as in the photo list.
    case all
}

/// A place a photo belongs to and the viewer can jump to.
enum PhotoContextLink: Equatable, Hashable {
    /// `id` is `LocalSample.id`, `code` the sample code („261127/3“).
    case sample(id: String, code: String)
    /// `id` is the backend fieldtrip id.
    case fieldtrip(id: String, title: String)
}

/// One photo of a stack with what the viewer shows around it.
struct PhotoStackItem: Identifiable, Equatable {
    let photo: LocalPhoto
    /// Code of the owning sample; nil when the sample is gone.
    let sampleCode: String?
    let fieldtripID: String?
    let fieldtripTitle: String?

    var id: String {
        photo.id
    }

    /// Sample first, then fieldtrip; only what could be resolved.
    var links: [PhotoContextLink] {
        var result: [PhotoContextLink] = []
        if let sampleCode {
            result.append(.sample(id: photo.sampleId, code: sampleCode))
        }
        if let fieldtripID, let fieldtripTitle {
            result.append(.fieldtrip(id: fieldtripID, title: fieldtripTitle))
        }
        return result
    }
}

/// The ordered photos the viewer pages through: all photos of a sample,
/// all photos of the list, later those of a fieldtrip, specimen or
/// locality. The viewer knows the stack, not where it came from.
struct PhotoStack: Equatable {
    let origin: PhotoStackOrigin
    let items: [PhotoStackItem]

    /// Position of a photo; 0 when it is not (or no longer) in the stack.
    func index(of photoID: String) -> Int {
        items.firstIndex { $0.id == photoID } ?? 0
    }

    /// The link shown on the photo itself: its sample, unless the stack
    /// is that sample.
    func overlayLink(for item: PhotoStackItem) -> PhotoContextLink? {
        guard let link = item.links.first, !isOrigin(link) else { return nil }
        return link
    }

    /// The stack without one photo (deleted in the viewer).
    func removing(_ photoID: String) -> PhotoStack {
        PhotoStack(origin: origin, items: items.filter { $0.id != photoID })
    }

    /// The link leads to where the stack comes from (the sample whose
    /// photos these are): following it only means going back.
    func isOrigin(_ link: PhotoContextLink) -> Bool {
        if case let .sample(id, _) = link {
            return origin == .sample(id: id)
        }
        return false
    }
}
