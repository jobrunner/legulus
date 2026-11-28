import SwiftUI
import UIKit

/// Keeps the zoom transition's „drag to close“ gesture away from the
/// photo viewer's own gestures.
///
/// With `.navigationTransition(.zoom)` iOS lets the user drag the pushed
/// view away sideways. In the photo viewer a swipe right on the first
/// photo must bounce, not close; while zoomed, a pan moves the photo;
/// with the info panel open, nothing but the panel may move. Closing by
/// swipe down is the viewer's own gesture.
///
/// How: a pan recognizer of our own on the view that carries the
/// system's content-swipe recognizer. It recognizes exactly the drags
/// the system must not get (`blocks`), and the system recognizer is
/// made to wait for it to fail. It cancels no touches, so paging and
/// zooming are unaffected.
///
/// The system recognizer is private UIKit (`_UIContentSwipeDismiss…`),
/// found by class name. If a future iOS renames it, the gate does
/// nothing and the viewer behaves as without it.
struct ZoomDismissGate: UIViewRepresentable {
    /// Velocity at the start of a drag → true = the system must not
    /// close for this drag.
    var blocks: (CGPoint) -> Bool

    func makeUIView(context _: Context) -> GateView {
        let view = GateView()
        view.blocks = blocks
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: GateView, context _: Context) {
        view.blocks = blocks
    }

    final class GateView: UIView {
        var blocks: (CGPoint) -> Bool {
            get { blockerDelegate.blocks }
            set { blockerDelegate.blocks = newValue }
        }

        private let blockerDelegate = BlockerDelegate()
        private lazy var blocker: UIPanGestureRecognizer = {
            let pan = UIPanGestureRecognizer()
            pan.cancelsTouchesInView = false
            pan.delaysTouchesBegan = false
            pan.delaysTouchesEnded = false
            pan.delegate = blockerDelegate
            return pan
        }()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            blocker.view?.removeGestureRecognizer(blocker)
            guard window != nil else { return }
            // The hosting view gets its recognizers once the push has
            // set up the transition, after this view is in the window.
            DispatchQueue.main.async { [weak self] in self?.install() }
        }

        private func install() {
            var view: UIView? = superview
            while let current = view {
                if let dismiss = current.gestureRecognizers?.first(where: {
                    String(describing: type(of: $0)).contains("ContentSwipeDismiss")
                }) {
                    current.addGestureRecognizer(blocker)
                    dismiss.require(toFail: blocker)
                    return
                }
                view = current.superview
            }
            Log.ui.debug("photo viewer: zoom dismiss recognizer not found, gate inactive")
        }
    }

    /// Delegate of the blocking recognizer (a UIView subclass cannot be
    /// it: UIView already has `gestureRecognizerShouldBegin(_:)`).
    final class BlockerDelegate: NSObject, UIGestureRecognizerDelegate {
        var blocks: (CGPoint) -> Bool = { _ in false }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            return blocks(pan.velocity(in: pan.view))
        }

        /// Paging, zooming and our vertical swipe run alongside.
        func gestureRecognizer(
            _: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith _: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }
}
