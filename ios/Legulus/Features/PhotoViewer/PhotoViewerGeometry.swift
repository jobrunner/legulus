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

    /// The photo on the stage, as in Apple Photos: fitted into `room`
    /// (the part the bars leave free) and as close to the middle of
    /// `bounds` (the whole screen) as the room allows. The bars take more
    /// at the bottom than at the top, so centring in the room itself
    /// would push the photo up.
    ///
    /// The one place that decides where the photo sits: the pager, the
    /// flights and the link on the photo all go through here.
    static func placed(_ imageSize: CGSize, in room: CGRect, centredIn bounds: CGRect) -> CGRect {
        let fit = fitted(imageSize, in: room)
        let top = placedTop(height: fit.height, in: room, centredIn: bounds)
        return CGRect(x: fit.minX, y: top, width: fit.width, height: fit.height)
    }

    /// Top of something `height` tall that fits into `room`: centred in
    /// `bounds`, moved just enough to stay inside `room`.
    static func placedTop(height: CGFloat, in room: CGRect, centredIn bounds: CGRect) -> CGFloat {
        min(max(bounds.midY - height / 2, room.minY), room.maxY - height)
    }

    /// Top of the photo in the zoomable view, `height` tall (fitted or
    /// zoomed in): by `placedTop` while it fits `room`, centred in
    /// `bounds` once it is larger.
    ///
    /// A photo fitted to the room's height (a narrow portrait) comes out
    /// a rounding error taller than the room for some sizes
    /// (`h * (room / h)`); it still fits. Compared exactly it was centred
    /// on the screen and reached into the filmstrip.
    static func contentTop(height: CGFloat, in room: CGRect, centredIn bounds: CGRect) -> CGFloat {
        if height <= room.height + fitTolerance {
            placedTop(height: height, in: room, centredIn: bounds)
        } else {
            max(bounds.minY, bounds.midY - height / 2)
        }
    }

    /// Far above rounding errors, far below a device pixel.
    private static let fitTolerance: CGFloat = 0.01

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

    /// The photo above the info panel: `frame` is the part on screen,
    /// `image` where the whole photo is drawn (clipped to `frame`).
    struct Pinned: Equatable {
        let frame: CGRect
        let image: CGRect
    }

    /// The photo above the info panel, pinned to both screen edges as in
    /// Apple Photos: full `width`, at its natural height for that width.
    ///
    /// While it fits between `visibleTop` (below the status bar) and
    /// `panelTop` it is shown whole, sitting right on the panel. With less room its
    /// middle stays in the middle of that visible part: the top may reach
    /// under the notch, the bottom goes behind the panel, so the middle
    /// stays in sight as long as possible. Once the visible part is down
    /// to 60 % of the width, the photo keeps that crop and moves up and
    /// out with the panel.
    static func pinned(_ imageSize: CGSize, width: CGFloat, visibleTop: CGFloat, panelTop: CGFloat) -> Pinned {
        guard imageSize.width > 0, imageSize.height > 0, width > 0 else {
            let rect = CGRect(x: 0, y: visibleTop, width: width, height: max(panelTop - visibleTop, 0))
            return Pinned(frame: rect, image: rect)
        }
        let natural = width * imageSize.height / imageSize.width
        let minimum = min(natural, width * 0.6)
        let space = panelTop - visibleTop
        if space >= natural {
            let rect = CGRect(x: 0, y: panelTop - natural, width: width, height: natural)
            return Pinned(frame: rect, image: rect)
        }
        // Below the minimum the crop at the minimum moves up with the panel.
        let shift = max(minimum - space, 0)
        let croppedSpace = max(space, minimum)
        let imageTop = visibleTop + croppedSpace / 2 - natural / 2 - shift
        let frameTop = max(imageTop, -shift)
        return Pinned(
            frame: CGRect(x: 0, y: frameTop, width: width, height: panelTop - frameTop),
            image: CGRect(x: 0, y: imageTop, width: width, height: natural)
        )
    }

    /// Zoom the photo viewer allows at least, relative to the fitted photo.
    static let zoomFloor: CGFloat = 4
    /// At full zoom one pixel of the photo file covers this many device
    /// pixels. Matched against Apple Photos on an iPhone 14 Pro with the
    /// same photo at full zoom: there the subject came out twice as large
    /// as with 3.
    static let devicePixelsPerSourcePixel: CGFloat = 6

    /// How far the viewer zooms into a photo, relative to its fitted
    /// size: until one pixel of the file covers
    /// `devicePixelsPerSourcePixel` device pixels, never less than
    /// `zoomFloor`. A fixed limit cut large photos short.
    static func maximumZoom(sourceLongEdge: CGFloat?, fittedLongEdge: CGFloat, displayScale: CGFloat) -> CGFloat {
        guard let sourceLongEdge, fittedLongEdge > 0, displayScale > 0 else { return zoomFloor }
        let zoom = sourceLongEdge * devicePixelsPerSourcePixel / (fittedLongEdge * displayScale)
        return max(zoom, zoomFloor)
    }

    /// Factor for widths laid out side by side so they fit `available`:
    /// 1 while they fit, smaller once large text makes them wider.
    static func fittingScale(content: CGFloat, available: CGFloat) -> CGFloat {
        guard content > 0 else { return 1 }
        return min(1, max(available, 0) / content)
    }

    /// Two pictures of the same photo at different resolutions: the same
    /// aspect within a pixel's rounding.
    static func sameShape(_ lhs: CGSize, _ rhs: CGSize) -> Bool {
        guard lhs.width > 0, lhs.height > 0, rhs.width > 0, rhs.height > 0 else { return false }
        return abs(lhs.width / lhs.height - rhs.width / rhs.height) < 0.01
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
