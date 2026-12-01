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
            openInfo(animation(AppMotion.slow))
        }
    }

    /// Photo up, panel in; once at rest both become one scrolling page.
    /// From the button the info layers first appear in their starting
    /// position (same picture as the pager), then animate up.
    func openInfo(_ anim: Animation?) {
        let animateIn = {
            withAnimation(anim) {
                infoShown = true
                drag = .zero
            } completion: {
                infoAnimating = false
                if infoShown {
                    infoScroll = 0
                    infoSettled = true
                }
            }
        }
        if infoInvolved {
            animateIn()
        } else {
            infoAnimating = true
            NextFrame.run(animateIn)
        }
    }

    /// From wherever the page is scrolled or pulled: the layers take over
    /// the panel's position exactly (scrolled up as drag, pulled down as
    /// `infoPull`), then panel and photo animate back. After a pull the
    /// animation carries on at its speed (`velocity`, points per second).
    func closeInfo(velocity: CGFloat = 0, layout: PhotoViewerLayout? = nil) {
        let anim: Animation? = if velocity > 0, let layout {
            animation(AppMotion.swipeFinish(initialVelocity: velocity / closeDistance(layout)))
        } else {
            animation(AppMotion.slow)
        }
        let animateOut = {
            withAnimation(anim) {
                infoShown = false
                drag = .zero
                infoPull = 0
            } completion: {
                if !infoShown { infoAnimating = false }
            }
        }
        // The layers stay until the panel is out and the photo back in place.
        infoAnimating = true
        if infoSettled {
            // The page gives way to the layers, which show the same picture.
            if infoScroll < 0 {
                infoPull = -infoScroll
            } else {
                drag = CGSize(width: 0, height: -infoScroll)
            }
            infoScroll = 0
            infoSettled = false
            infoScrollPosition.scrollTo(edge: .top)
            NextFrame.run(animateOut)
        } else {
            animateOut()
        }
    }

    /// Distance the panel's top edge still travels when the info closes:
    /// from where it is down to the photo's lower edge in the pager.
    private func closeDistance(_ layout: PhotoViewerLayout) -> CGFloat {
        guard let image = currentImage else { return layout.panelHeight }
        return max(fittedPhoto(image, layout).maxY - panelTop(layout), 1)
    }

    func handlePanEnded(_ translation: CGSize, _ velocity: CGPoint, layout: PhotoViewerLayout) {
        // The finish continues at the finger's speed, relative to the
        // distance still to go; positive towards the target.
        let remainingUp = max(panelTop(layout) - layout.infoPanelTop, 1)
        let finishOpen = animation(AppMotion.swipeFinish(initialVelocity: -velocity.y / remainingUp))
        if infoShown {
            if translation.height > Threshold.closeInfo || velocity.y > Threshold.velocity {
                closeInfo(velocity: velocity.y, layout: layout)
            } else {
                openInfo(finishOpen)
            }
            return
        }
        if translation.height > Threshold.dismiss || velocity.y > Threshold.velocity {
            close(opening: nil, layout: layout)
            return
        }
        if translation.height < -Threshold.openInfo || velocity.y < -Threshold.velocity {
            openInfo(finishOpen)
        } else if drag.height < 0 {
            // Let go too early: photo and panel slide back, their layers
            // stay until they are home.
            infoAnimating = true
            withAnimation(animation(AppMotion.swipeFinish(initialVelocity: velocity.y / max(-drag.height, 1)))) {
                drag = .zero
            } completion: {
                if !infoShown { infoAnimating = false }
            }
        } else {
            withAnimation(animation(AppMotion.swipeFinish(initialVelocity: -velocity.y / max(drag.height, 1)))) {
                drag = .zero
            }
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
        infoShown || drag.height < 0 || infoAnimating
    }

    /// The info is on its way in from the button: the filmstrip leaves.
    var infoOpening: Bool {
        infoAnimating && infoShown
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

    /// Top of the info panel at rest or beyond (scrolled up, or closing
    /// from there).
    private func restingPanelTop(_ layout: PhotoViewerLayout) -> CGFloat {
        if infoSettled {
            return layout.infoPanelTop - infoScroll
        }
        return layout.size.height - layout.panelHeight * max(infoProgress(layout), 1) + infoPull
    }

    /// Where the top of the info panel is right now: while it slides in
    /// or out, right under the photo.
    func panelTop(_ layout: PhotoViewerLayout) -> CGFloat {
        if !infoSettled, infoProgress(layout) < 1, let photo = infoPhoto(layout) {
            return photo.frame.maxY
        }
        return restingPanelTop(layout)
    }

    /// The photo with the info panel: pinned to the edges above the panel
    /// with its middle kept in sight (`PhotoViewerGeometry.pinned`); while
    /// the panel slides in, on its way there from the photo as the pager
    /// shows it.
    func infoPhoto(_ layout: PhotoViewerLayout) -> PhotoViewerGeometry.Pinned? {
        guard let image = currentImage else { return nil }
        let pinned = PhotoViewerGeometry.pinned(
            shape(of: image),
            width: layout.size.width,
            visibleTop: safeTop,
            panelTop: restingPanelTop(layout)
        )
        let progress = infoSettled ? 1 : infoProgress(layout)
        guard progress < 1 else { return pinned }
        let fitted = fittedPhoto(image, layout)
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

    /// The room the photo is fitted into, the same in both looks (a tap
    /// only changes the backdrop, never the photo): between the back
    /// button and the filmstrip. A 3:4 photo fills the width; a taller
    /// one keeps clear of the bars with narrow side margins.
    func photoRegion(_ layout: PhotoViewerLayout) -> CGRect {
        let top = safeTop + backButtonSize + PhotoViewerMetrics.photoToBars
        let bottom = safeBottom + toolbarHeight + PhotoViewerMetrics.stripToToolbar + filmstripHeight
            + PhotoViewerMetrics.photoToBars
        return CGRect(
            x: 0,
            y: top,
            width: layout.size.width,
            height: max(layout.size.height - top - bottom, 1)
        )
    }

    /// The photo on screen: in `photoRegion`, as close to the middle of
    /// the screen as it allows (`PhotoViewerGeometry.placed`).
    func fittedPhoto(_ image: UIImage, _ layout: PhotoViewerLayout) -> CGRect {
        PhotoViewerGeometry.placed(shape(of: image), in: photoRegion(layout), centredIn: layout.bounds)
    }

    /// The shape of the photo on screen, shown as `image`: from its file
    /// once its page has read it, as the page fits it; until then from
    /// the picture, as the page does too.
    func shape(of image: UIImage) -> CGSize {
        currentItem.flatMap { sourceSizes[$0.id] } ?? image.size
    }

    func fitInsets(_ layout: PhotoViewerLayout) -> UIEdgeInsets {
        let region = photoRegion(layout)
        return UIEdgeInsets(top: region.minY, left: 0, bottom: layout.size.height - region.maxY, right: 0)
    }
}

/// Runs a block once the next frame is on screen.
///
/// Building the info panel takes a few frames (text layout, about 45 ms
/// on an iPhone 14 Pro). An animation started in the same run-loop turn
/// already runs while that frame is being built and then jumps ahead.
/// So the layers first appear in their starting position, which looks
/// the same as before, and the animation starts after that frame.
@MainActor
private final class NextFrame {
    private let body: () -> Void
    private var link: CADisplayLink?
    /// Keeps itself alive until the frame has come.
    private var retainedSelf: NextFrame?

    private init(_ body: @escaping () -> Void) {
        self.body = body
    }

    static func run(_ body: @escaping () -> Void) {
        let next = NextFrame(body)
        next.retainedSelf = next
        let link = CADisplayLink(target: next, selector: #selector(fire))
        next.link = link
        link.add(to: .main, forMode: .common)
    }

    @objc private func fire() {
        link?.invalidate()
        link = nil
        retainedSelf = nil
        body()
    }
}
