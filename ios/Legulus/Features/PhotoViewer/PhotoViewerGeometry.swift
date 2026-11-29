import CoreGraphics

/// Rectangles of the photo viewer's flight between thumbnail and full
/// screen. Pure, so start and landing of the animation are testable.
enum PhotoViewerGeometry {
    /// The photo fitted into `bounds`, keeping its aspect, centred.
    static func fitted(_ imageSize: CGSize, in bounds: CGRect) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0, bounds.width > 0, bounds.height > 0 else {
            return bounds
        }
        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: bounds.midX - size.width / 2,
            y: bounds.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }

    /// Where `rect` ends up after `.scaleEffect(scale)` around `center`
    /// followed by `.offset(offset)`: the photo as it is on screen
    /// during a swipe.
    static func displayed(_ rect: CGRect, scale: CGFloat, around center: CGPoint, offset: CGSize) -> CGRect {
        CGRect(
            x: center.x + (rect.minX - center.x) * scale + offset.width,
            y: center.y + (rect.minY - center.y) * scale + offset.height,
            width: rect.width * scale,
            height: rect.height * scale
        )
    }

    /// The photo above the info panel, pinned to both screen edges as in
    /// Apple Photos: full `width`, at most as tall as the photo is at that
    /// width, between `top` and `panelTop`. While the panel rises the
    /// frame loses height (the photo, filled in, is cropped top and
    /// bottom) down to a minimum of 60 % of the width; beyond that it
    /// keeps that height and moves up and out with the panel.
    static func pinned(_ imageSize: CGSize, width: CGFloat, top: CGFloat, panelTop: CGFloat) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0, width > 0 else {
            return CGRect(x: 0, y: top, width: width, height: max(panelTop - top, 0))
        }
        let natural = width * imageSize.height / imageSize.width
        let minimum = min(natural, width * 0.6)
        let space = panelTop - top
        if space < minimum {
            return CGRect(x: 0, y: panelTop - minimum, width: width, height: minimum)
        }
        let height = min(natural, space)
        return CGRect(x: 0, y: top + (space - height) / 2, width: width, height: height)
    }

    /// A rect `fraction` of the way from `start` to `end`.
    static func interpolate(_ start: CGRect, _ end: CGRect, _ fraction: CGFloat) -> CGRect {
        CGRect(
            x: start.minX + (end.minX - start.minX) * fraction,
            y: start.minY + (end.minY - start.minY) * fraction,
            width: start.width + (end.width - start.width) * fraction,
            height: start.height + (end.height - start.height) * fraction
        )
    }

    /// How far a swipe down has gone towards closing, 0 … 1: half the
    /// screen height is all the way.
    static func dismissProgress(dragHeight: CGFloat, screenHeight: CGFloat) -> CGFloat {
        guard dragHeight > 0, screenHeight > 0 else { return 0 }
        return min(dragHeight / (screenHeight / 2), 1)
    }
}

/// The viewer's stage: its frame in the window and the sizes that
/// follow from it.
struct PhotoViewerLayout {
    let frame: CGRect

    var size: CGSize {
        frame.size
    }

    var bounds: CGRect {
        CGRect(origin: .zero, size: frame.size)
    }

    /// Height of the info panel when open.
    var panelHeight: CGFloat {
        size.height * 0.55
    }

    /// Top of the info panel when it has just come to rest.
    var infoPanelTop: CGFloat {
        size.height - panelHeight
    }

    /// A window frame (a thumbnail's) in stage coordinates.
    func local(_ windowFrame: CGRect) -> CGRect {
        windowFrame.offsetBy(dx: -frame.minX, dy: -frame.minY)
    }
}
