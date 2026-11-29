import SwiftUI

// MARK: - gestures

extension PhotoViewerScreen {
    func handleTap() {
        if infoShown {
            closeInfo()
        } else {
            immersive.toggle()
        }
    }

    func toggleInfo() {
        if infoShown {
            closeInfo()
        } else {
            openInfo(animation(AppMotion.base))
        }
    }

    /// Photo up, panel in; once at rest both become one scrolling page.
    func openInfo(_ anim: Animation?) {
        withAnimation(anim) {
            infoShown = true
            drag = .zero
        } completion: {
            if infoShown { infoSettled = true }
        }
    }

    func closeInfo() {
        infoSettled = false
        withAnimation(animation(AppMotion.base)) {
            infoShown = false
            drag = .zero
        }
    }

    func handlePanEnded(_ translation: CGSize, _ velocity: CGPoint, layout: PhotoViewerLayout) {
        let anim = animation(AppMotion.spring)
        if infoShown {
            if translation.height > Threshold.closeInfo || velocity.y > Threshold.velocity {
                closeInfo()
            } else {
                openInfo(anim)
            }
            return
        }
        if translation.height > Threshold.dismiss || velocity.y > Threshold.velocity {
            close(opening: nil, layout: layout)
            return
        }
        if translation.height < -Threshold.openInfo || velocity.y < -Threshold.velocity {
            openInfo(anim)
        } else {
            withAnimation(anim) { drag = .zero }
        }
    }

    func step(by delta: Int) {
        guard let current = currentItem,
              let index = stack.items.firstIndex(of: current)
        else { return }
        let target = index + delta
        guard stack.items.indices.contains(target) else { return }
        withAnimation(animation(AppMotion.base)) { currentID = stack.items[target].id }
    }

    func animation(_ base: Animation) -> Animation? {
        AppMotion.respecting(base, reduceMotion: reduceMotion)
    }

    /// Swipe distances and speeds that complete a gesture on release.
    enum Threshold {
        static let openInfo: CGFloat = 60
        static let closeInfo: CGFloat = 60
        static let dismiss: CGFloat = 120
        static let velocity: CGFloat = 600
    }
}

// MARK: - geometry

extension PhotoViewerScreen {
    /// How far the photo is on its way out, 0 … 1: by a swipe down, or by
    /// pinching it in (down to half its size is all the way).
    func dismissProgress(_ layout: PhotoViewerLayout) -> CGFloat {
        let pinch = min(max((1 - pinchScale) * 2, 0), 1)
        guard !infoShown else { return pinch }
        let swipe = PhotoViewerGeometry.dismissProgress(dragHeight: drag.height, screenHeight: layout.size.height)
        return max(swipe, pinch)
    }

    /// How far the info panel is in, 0 … 1: following a swipe up (or a
    /// swipe down while it is open), all the way after one panel height.
    func infoProgress(_ layout: PhotoViewerLayout) -> CGFloat {
        let distance = max(layout.panelHeight, 1)
        if infoShown {
            return 1 - min(max(drag.height, 0) / distance, 1)
        }
        return min(max(-drag.height, 0) / distance, 1)
    }

    /// The photo fitted into the area above the info panel; nil while no
    /// picture of it is decoded.
    func infoPhotoRect(_ layout: PhotoViewerLayout) -> CGRect? {
        currentImage.map { PhotoViewerGeometry.fitted($0.size, in: layout.infoRegion) }
    }

    /// The pager's scale: shrinking to 70 % on a swipe down, and towards
    /// the size above the info panel as the panel comes in.
    func pagerScale(_ layout: PhotoViewerLayout) -> CGFloat {
        let swipe = infoShown ? 0 : PhotoViewerGeometry.dismissProgress(
            dragHeight: drag.height,
            screenHeight: layout.size.height
        )
        var scale = 1 - swipe * 0.3
        let progress = infoProgress(layout)
        if progress > 0, let image = currentImage, let target = infoPhotoRect(layout) {
            let full = PhotoViewerGeometry.fitted(image.size, in: layout.bounds)
            if full.width > 0 {
                scale *= 1 + (target.width / full.width - 1) * progress
            }
        }
        return scale
    }

    /// Sideways travel follows the finger only while swiping down.
    var dragX: CGFloat {
        !infoShown && drag.height > 0 ? drag.width : 0
    }

    /// The pager's vertical position: following a swipe down, or moving
    /// the photo into the area above the info panel as the panel comes in.
    func photoOffset(_ layout: PhotoViewerLayout) -> CGFloat {
        if !infoShown, drag.height > 0 {
            return drag.height
        }
        let targetMidY = infoPhotoRect(layout)?.midY ?? layout.infoRegion.midY
        return (targetMidY - layout.bounds.midY) * infoProgress(layout)
    }

    /// The panel slides in from the bottom with the progress.
    func panelOffset(_ layout: PhotoViewerLayout) -> CGFloat {
        layout.size.height - layout.panelHeight * infoProgress(layout)
    }
}
