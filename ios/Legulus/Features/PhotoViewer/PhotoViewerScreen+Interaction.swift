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
            if infoShown {
                infoScroll = 0
                infoSettled = true
            }
        }
    }

    /// From wherever the page is scrolled: the drag takes over the
    /// panel's position, then panel and photo animate back.
    func closeInfo() {
        if infoSettled {
            drag = CGSize(width: 0, height: -infoScroll)
            infoScroll = 0
            infoSettled = false
        }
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

    /// The info panel or the photo above it is on screen.
    var infoInvolved: Bool {
        infoShown || drag.height < 0
    }

    /// How far the info panel is in: 0 … 1 while it slides in or out,
    /// above 1 when closing starts from a page scrolled up.
    func infoProgress(_ layout: PhotoViewerLayout) -> CGFloat {
        let distance = max(layout.panelHeight, 1)
        if infoShown {
            return max(1 - drag.height / distance, 0)
        }
        return min(max(-drag.height, 0) / distance, 1)
    }

    /// Where the top of the info panel is right now.
    func panelTop(_ layout: PhotoViewerLayout) -> CGFloat {
        if infoSettled {
            return layout.infoPanelTop - infoScroll
        }
        return layout.size.height - layout.panelHeight * infoProgress(layout)
    }

    /// The photo with the info panel: pinned to the edges above the panel
    /// with its middle kept in sight (`PhotoViewerGeometry.pinned`); while
    /// the panel slides in, on its way there from the fitted full-screen
    /// photo.
    func infoPhoto(_ layout: PhotoViewerLayout) -> PhotoViewerGeometry.Pinned? {
        guard let image = currentImage else { return nil }
        let pinned = PhotoViewerGeometry.pinned(
            image.size,
            width: layout.size.width,
            visibleTop: safeTop,
            panelTop: panelTop(layout)
        )
        let progress = infoSettled ? 1 : infoProgress(layout)
        guard progress < 1 else { return pinned }
        let fitted = PhotoViewerGeometry.fitted(image.size, in: layout.bounds)
        return PhotoViewerGeometry.Pinned(
            frame: PhotoViewerGeometry.interpolate(fitted, pinned.frame, progress),
            image: PhotoViewerGeometry.interpolate(fitted, pinned.image, progress)
        )
    }

    /// The pager shrinks to 70 % on a swipe down.
    func pagerScale(_ layout: PhotoViewerLayout) -> CGFloat {
        guard !infoShown else { return 1 }
        let swipe = PhotoViewerGeometry.dismissProgress(dragHeight: drag.height, screenHeight: layout.size.height)
        return 1 - swipe * 0.3
    }

    /// Sideways travel follows the finger only while swiping down.
    var dragX: CGFloat {
        !infoShown && drag.height > 0 ? drag.width : 0
    }

    /// The pager follows a swipe down.
    func photoOffset(_: PhotoViewerLayout) -> CGFloat {
        !infoShown && drag.height > 0 ? drag.height : 0
    }
}
