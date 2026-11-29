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

    /// The area above the open info panel, where the photo sits then.
    var infoRegion: CGRect {
        CGRect(x: 0, y: 0, width: size.width, height: size.height - panelHeight)
    }

    /// A window frame (a thumbnail's) in stage coordinates.
    func local(_ windowFrame: CGRect) -> CGRect {
        windowFrame.offsetBy(dx: -frame.minX, dy: -frame.minY)
    }
}
