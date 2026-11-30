import SwiftUI
import UIKit

// MARK: - opening and closing

extension PhotoViewerScreen {
    /// The thumbnail's picture flies from its frame to full screen, the
    /// backdrop and the bars fade in alongside. Without a visible
    /// thumbnail (or with Reduce Motion) the viewer just appears.
    func open(_ layout: PhotoViewerLayout) {
        guard let item = currentItem,
              let image = presenter.images[item.id],
              let source = presenter.frames[item.id].map(layout.local),
              layout.bounds.intersects(source),
              let anim = animation(AppMotion.photoZoom)
        else {
            backdropOpacity = 1
            barsShown = true
            isOpen = true
            return
        }
        flight = Flight(image: image, rect: source, cornerRadius: presenter.cornerRadii[item.id] ?? 0)
        withAnimation(anim) {
            flight?.rect = fittedPhoto(image, layout)
            flight?.cornerRadius = 0
            backdropOpacity = 1
            barsShown = true
        } completion: {
            isOpen = true
            flight = nil
        }
    }

    /// The photo on screen flies back into its thumbnail, from where it
    /// is right now (moved, shrunk, shifted up by the info panel), and
    /// takes on the thumbnail's corner radius on the way. If the
    /// thumbnail is out of sight the photo shrinks and fades in place.
    func close(opening link: PhotoContextLink?, layout: PhotoViewerLayout) {
        guard isOpen, let item = currentItem,
              let image = pageImages[item.id] ?? presenter.images[item.id],
              let anim = animation(AppMotion.photoZoomBack)
        else {
            onClose(link)
            return
        }
        let start: CGRect
        if infoInvolved {
            start = infoPhoto(layout)?.frame ?? .zero
        } else if zoomed, let frame = zoomedPhoto.frame {
            // Zoomed in: from the crop on screen, not from the whole photo.
            start = layout.local(frame)
        } else {
            // Pinched in and shrunk by the swipe, both around the middle of
            // the screen, then moved by the swipe.
            start = PhotoViewerGeometry.displayed(
                fittedPhoto(image, layout),
                scale: pagerScale(layout) * pinchScale,
                around: CGPoint(x: layout.bounds.midX, y: layout.bounds.midY),
                offset: CGSize(width: dragX, height: photoOffset(layout))
            )
        }
        // Freeze what is on screen, then animate from there. Bars a swipe
        // or pinch has already hidden stay hidden: resetting the drag
        // below would otherwise bring them back for the fade.
        if dismissing {
            barsShown = false
        }
        backdropOpacity *= 1 - dismissProgress(layout)
        drag = .zero
        pinchScale = 1
        infoShown = false
        infoSettled = false
        infoAnimating = false
        isOpen = false
        flight = Flight(image: image, rect: start, cornerRadius: 0)
        let target = presenter.frames[item.id]
            .map(layout.local)
            .flatMap { layout.bounds.intersects($0) ? $0 : nil }
        withAnimation(anim) {
            if let target {
                flight?.rect = target
                flight?.cornerRadius = presenter.cornerRadii[item.id] ?? 0
            } else {
                flight?.rect = start.insetBy(dx: start.width * 0.2, dy: start.height * 0.2)
                flight?.opacity = 0
            }
            backdropOpacity = 0
            barsShown = false
        } completion: {
            onClose(link)
        }
    }

    /// Deletes `item` (asked before; the photo on screen when the trash
    /// was tapped, not the one on screen now) and shows the next one, or
    /// the previous one at the end; the last photo closes the viewer.
    func delete(_ item: PhotoStackItem) {
        guard let index = stack.items.firstIndex(of: item), onDelete(item) else { return }
        let rest = stack.removing(item.id)
        guard !rest.items.isEmpty else {
            onClose(nil)
            return
        }
        // The photo on screen stays, unless it is the one deleted.
        let currentStays = item.id != currentID && rest.items.contains { $0.id == currentID }
        let next = currentStays ? currentID : rest.items[min(index, rest.items.count - 1)].id
        withAnimation(animation(AppMotion.base)) {
            stack = rest
            currentID = next
        }
    }
}
