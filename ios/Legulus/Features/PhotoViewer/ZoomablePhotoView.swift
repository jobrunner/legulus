import SwiftUI
import UIKit

/// One page of the photo viewer: the photo fitted to the page, with
/// pinch and double-tap zoom, panning while zoomed, a single tap and a
/// vertical swipe reported to the screen.
///
/// UIKit because `UIScrollView` brings the zoom physics of Apple Photos
/// (rubber band, centring, panning to the edges); in SwiftUI that is a
/// lot of hand-made gesture code that fights the paging `ScrollView`.
///
/// Gestures:
/// - double tap zooms in around the tapped point, or back out;
/// - single tap (waits for the double tap to fail) → `onSingleTap`;
/// - vertical swipe, only unzoomed and only when it starts mostly
///   vertical → `onVerticalPan`/`onVerticalPanEnded`, reported with
///   both axes so a photo being swiped away can follow the finger. A
///   horizontal swipe is left to the paging `ScrollView`;
/// - pinching in below the fitted size shrinks the photo
///   (`onPinchShrink`, relative size) and, released small enough,
///   closes the viewer (`onPinchClose`), as a swipe down does.
struct ZoomablePhotoView: UIViewRepresentable {
    let image: UIImage?
    /// Room the fitted photo keeps clear of at the edges (status bar,
    /// filmstrip and toolbar); a change animates the photo to its new
    /// size.
    var fitInsets: UIEdgeInsets = .zero
    /// The same photo sharper, for zooming in: shown instead of `image`
    /// without touching the zoom; nil goes back to `image`.
    var detailImage: UIImage?
    /// Pixel size of the photo file, upright (`PhotoStorage.pixelSize`):
    /// its shape decides the fit, its long edge how far it zooms
    /// (`PhotoViewerGeometry.maximumZoom`). Until it is known the fit
    /// goes by `image`, whose shape is a little off (whole pixels).
    var sourceSize: CGSize?
    /// False once the pager shows another photo: this one goes back to
    /// its fitted size, as in Apple Photos.
    var isCurrent = true
    /// Where the zoomed photo lies, in window coordinates, after every
    /// zoom or pan; nil once it is back at its fitted size.
    var onZoomedFrame: (CGRect?) -> Void = { _ in }
    /// Called when the zoom crosses the unzoomed state, true = zoomed.
    var onZoomChange: (Bool) -> Void = { _ in }
    var onSingleTap: () -> Void = {}
    /// Translation in points since the swipe began, negative height = up.
    var onVerticalPan: (CGSize) -> Void = { _ in }
    /// Translation and velocity (points per second) at the end.
    var onVerticalPanEnded: (CGSize, CGPoint) -> Void = { _, _ in }
    /// Size relative to the fitted photo while pinched in below it; 1
    /// once it is back.
    var onPinchShrink: (CGFloat) -> Void = { _ in }
    /// Pinch released below `ZoomingImageScrollView.closingScale`, with
    /// the relative size at that moment.
    var onPinchClose: (CGFloat) -> Void = { _ in }

    func makeUIView(context: Context) -> ZoomingImageScrollView {
        let view = ZoomingImageScrollView()
        view.callbacks = self
        return view
    }

    func updateUIView(_ view: ZoomingImageScrollView, context: Context) {
        view.callbacks = self
        if view.image !== image {
            view.image = image
        }
        if view.detailImage !== detailImage {
            view.detailImage = detailImage
        }
        if view.sourceSize != sourceSize {
            view.sourceSize = sourceSize
        }
        view.fitInsets = fitInsets
        if !isCurrent {
            view.resetZoom()
        }
    }
}

/// The scroll view behind `ZoomablePhotoView`.
final class ZoomingImageScrollView: UIScrollView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    /// Zoom a double tap goes to, relative to the fitted size.
    private static let doubleTapScale: CGFloat = 2.5
    /// A pinch released below this size (relative to fitted) closes.
    static let closingScale: CGFloat = 0.85

    var callbacks: ZoomablePhotoView?

    /// Always the same photo (a page per photo), sharper or blurrier:
    /// zoom and viewport stay, a pinch already under way included.
    var image: UIImage? {
        didSet {
            imageView.image = detailImage ?? image
            refitIfShapeChanged()
        }
    }

    var detailImage: UIImage? {
        didSet {
            imageView.image = detailImage ?? image
        }
    }

    var sourceSize: CGSize? {
        didSet {
            updateMaximumZoom()
            refitIfShapeChanged()
        }
    }

    var fitInsets: UIEdgeInsets = .zero {
        didSet {
            guard fitInsets != oldValue else { return }
            refit(animated: window != nil)
        }
    }

    private let imageView = UIImageView()
    private var needsFit = true
    /// The shape the photo was last fitted with.
    private var fittedShape: CGSize?
    private var lastBoundsSize: CGSize = .zero
    private var reportedZoomed = false
    private var reportedShrink = false
    private lazy var verticalPan = UIPanGestureRecognizer(target: self, action: #selector(handleVerticalPan(_:)))

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        backgroundColor = .clear
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        decelerationRate = .fast
        minimumZoomScale = 1
        maximumZoomScale = PhotoViewerGeometry.zoomFloor
        bouncesZoom = true
        // Unzoomed there is nothing to scroll; the pan would only steal
        // the horizontal swipe from the paging ScrollView around us.
        isScrollEnabled = false

        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        addSubview(imageView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)

        let singleTap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap))
        singleTap.require(toFail: doubleTap)
        addGestureRecognizer(singleTap)

        verticalPan.delegate = self
        addGestureRecognizer(verticalPan)

        // Own selector name: UIScrollView has a private `handlePinch:` of
        // its own, and an @objc method of that name would silently replace
        // it and switch zooming off.
        pinchGestureRecognizer?.addTarget(self, action: #selector(reportPinch(_:)))
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != lastBoundsSize {
            lastBoundsSize = bounds.size
            // Size changed (rotation): start over unzoomed.
            setZoomScale(minimumZoomScale, animated: false)
            needsFit = true
        }
        if needsFit, zoomScale == minimumZoomScale {
            needsFit = false
            let fitted = fittedSize()
            fittedShape = shape
            imageView.frame = CGRect(origin: .zero, size: fitted)
            contentSize = fitted
            updateMaximumZoom()
        }
        centerContent()
    }

    // MARK: - UIScrollViewDelegate

    func viewForZooming(in _: UIScrollView) -> UIView? {
        imageView
    }

    func scrollViewDidZoom(_: UIScrollView) {
        centerContent()
        let zoomed = zoomScale > minimumZoomScale + 0.01
        isScrollEnabled = zoomed
        if zoomed != reportedZoomed {
            reportedZoomed = zoomed
            callbacks?.onZoomChange(zoomed)
        }
        reportZoomedFrame()
    }

    func scrollViewDidScroll(_: UIScrollView) {
        reportZoomedFrame()
    }

    private func reportZoomedFrame() {
        guard reportedZoomed else {
            callbacks?.onZoomedFrame(nil)
            return
        }
        callbacks?.onZoomedFrame(imageView.convert(imageView.bounds, to: nil))
    }

    // MARK: - UIGestureRecognizerDelegate

    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard recognizer === verticalPan else {
            return super.gestureRecognizerShouldBegin(recognizer)
        }
        guard zoomScale <= minimumZoomScale + 0.01 else { return false }
        let velocity = verticalPan.velocity(in: self)
        return abs(velocity.y) > abs(velocity.x)
    }

    // MARK: - gestures

    @objc private func handleSingleTap() {
        callbacks?.onSingleTap()
    }

    @objc private func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
        if zoomScale > minimumZoomScale + 0.01 {
            setZoomScale(minimumZoomScale, animated: true)
            return
        }
        let point = recognizer.location(in: imageView)
        let scale = min(Self.doubleTapScale, maximumZoomScale)
        let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
        let rect = CGRect(
            x: point.x - size.width / 2,
            y: point.y - size.height / 2,
            width: size.width,
            height: size.height
        )
        zoom(to: rect, animated: true)
    }

    /// Pinching in below the fitted size (UIKit's rubber band) is
    /// reported only from the finger gesture itself, never from zoom
    /// changes UIKit makes on its own.
    @objc private func reportPinch(_ recognizer: UIPinchGestureRecognizer) {
        let relative = zoomScale / minimumZoomScale
        switch recognizer.state {
        case .changed where relative < 1:
            reportedShrink = true
            callbacks?.onPinchShrink(relative)
        case .ended where relative < Self.closingScale:
            reportedShrink = false
            callbacks?.onPinchClose(relative)
        case .ended, .cancelled, .failed:
            if reportedShrink {
                reportedShrink = false
                callbacks?.onPinchShrink(1)
            }
        default:
            break
        }
    }

    @objc private func handleVerticalPan(_ recognizer: UIPanGestureRecognizer) {
        let point = recognizer.translation(in: self)
        let translation = CGSize(width: point.x, height: point.y)
        switch recognizer.state {
        case .changed:
            callbacks?.onVerticalPan(translation)
        case .ended:
            callbacks?.onVerticalPanEnded(translation, recognizer.velocity(in: self))
        case .cancelled, .failed:
            callbacks?.onVerticalPanEnded(.zero, .zero)
        default:
            break
        }
    }

    // MARK: - layout

    /// Back to the fitted photo at once (a page the pager has left).
    func resetZoom() {
        guard zoomScale > minimumZoomScale + 0.01 else { return }
        setZoomScale(minimumZoomScale, animated: false)
    }

    /// Fits the photo to new insets; unzoomed only, zoomed it follows
    /// when the zoom returns.
    private func refit(animated: Bool) {
        needsFit = true
        guard zoomScale <= minimumZoomScale + 0.01 else { return }
        let apply = {
            self.setNeedsLayout()
            self.layoutIfNeeded()
        }
        if animated, !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseInOut], animations: apply)
        } else {
            apply()
        }
    }

    /// The photo's shape: from the file, else from the picture shown.
    private var shape: CGSize? {
        sourceSize ?? image?.size
    }

    /// The file's shape has arrived (the picture's was a little off), or
    /// the first picture: fitted anew, unzoomed at once, zoomed once the
    /// zoom returns (`layoutSubviews`).
    private func refitIfShapeChanged() {
        guard shape != fittedShape else { return }
        needsFit = true
        setNeedsLayout()
    }

    private func updateMaximumZoom() {
        let fitted = fittedSize()
        maximumZoomScale = PhotoViewerGeometry.maximumZoom(
            sourceLongEdge: sourceSize.map { max($0.width, $0.height) },
            fittedLongEdge: max(fitted.width, fitted.height),
            displayScale: traitCollection.displayScale
        )
    }

    /// The room for the fitted photo: the view's size less the insets.
    /// Not `bounds` itself: in a scroll view its origin is the scroll
    /// offset, which `centerContent` sets from this very area.
    private var fitArea: CGRect {
        CGRect(origin: .zero, size: bounds.size).inset(by: fitInsets)
    }

    /// The photo's size fitted into the fit area, keeping its shape.
    private func fittedSize() -> CGSize {
        let area = fitArea
        guard let shape, area.width > 0, area.height > 0 else { return area.size }
        return PhotoViewerGeometry.fitted(shape, in: area).size
    }

    /// Places the image while it fits the fit area (also slightly zoomed)
    /// by the rule of the flights and the link on the photo; centred in
    /// the bounds while it is larger than the area but smaller than the
    /// bounds (`PhotoViewerGeometry.contentTop`).
    private func centerContent() {
        let area = fitArea
        let horizontal = max(0, (bounds.width - contentSize.width) / 2)
        let top = PhotoViewerGeometry.contentTop(
            height: contentSize.height,
            in: area,
            centredIn: CGRect(origin: .zero, size: bounds.size)
        )
        let bottom = max(0, bounds.height - top - contentSize.height)
        contentInset = UIEdgeInsets(top: top, left: horizontal, bottom: bottom, right: horizontal)
        // A change of insets leaves the offset alone; unzoomed the photo
        // has to sit exactly in its place.
        if zoomScale <= minimumZoomScale + 0.01 {
            contentOffset = CGPoint(x: -horizontal, y: -top)
        }
    }
}
