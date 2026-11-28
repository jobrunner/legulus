import SwiftUI

// MARK: - gestures

extension PhotoViewerScreen {
    func handleTap() {
        if infoShown {
            withAnimation(animation(AppMotion.base)) { infoShown = false }
        } else {
            immersive.toggle()
        }
    }

    func toggleInfo() {
        withAnimation(animation(AppMotion.base)) { infoShown.toggle() }
    }

    func handlePanEnded(_ translation: CGSize, _ velocity: CGPoint, layout: PhotoViewerLayout) {
        let anim = animation(AppMotion.spring)
        if infoShown {
            withAnimation(anim) {
                if translation.height > Threshold.closeInfo || velocity.y > Threshold.velocity {
                    infoShown = false
                }
                drag = .zero
            }
            return
        }
        if translation.height > Threshold.dismiss || velocity.y > Threshold.velocity {
            close(opening: nil, layout: layout)
            return
        }
        withAnimation(anim) {
            if translation.height < -Threshold.openInfo || velocity.y < -Threshold.velocity {
                infoShown = true
            }
            drag = .zero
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

    /// A photo swiped down shrinks to 70 % on its way out.
    func dragScale(_ layout: PhotoViewerLayout) -> CGFloat {
        guard !infoShown else { return 1 }
        let swipe = PhotoViewerGeometry.dismissProgress(dragHeight: drag.height, screenHeight: layout.size.height)
        return 1 - swipe * 0.3
    }

    /// Sideways travel follows the finger only while swiping down.
    var dragX: CGFloat {
        !infoShown && drag.height > 0 ? drag.width : 0
    }

    /// The photo's vertical position: shifted up while the panel is open,
    /// following the finger during a swipe. Travel past the open panel is
    /// damped.
    func photoOffset(_ layout: PhotoViewerLayout) -> CGFloat {
        if infoShown {
            let travel = drag.height < 0 ? drag.height * 0.2 : min(drag.height, layout.photoShift)
            return -layout.photoShift + travel
        }
        return max(drag.height, -layout.photoShift)
    }

    /// The panel follows the photo: hidden below the screen when the
    /// photo is in place, fully up when the photo is shifted.
    func panelOffset(_ layout: PhotoViewerLayout) -> CGFloat {
        let progress = min(max(-photoOffset(layout) / layout.photoShift, 0), 1)
        return layout.size.height - layout.panelHeight * progress
    }
}
