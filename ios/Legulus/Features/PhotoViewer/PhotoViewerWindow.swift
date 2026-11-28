import SwiftUI
import UIKit

/// The photo viewer's own window: clear, above the app's window, alive
/// only while the viewer is open.
///
/// A window of its own instead of a modal cover: the list underneath
/// stays rendered and visible, and closing removes the window entirely,
/// so no invisible presentation container is left catching taps.
@MainActor
final class PhotoViewerWindow {
    /// The scene of the entry screen (`WindowSceneReader`).
    weak var scene: UIWindowScene?

    private var window: UIWindow?
    private weak var previousKeyWindow: UIWindow?

    /// Shows `content` full screen above the app. False without a scene.
    func show(_ content: some View) -> Bool {
        guard let scene else { return false }
        let host = UIHostingController(rootView: content)
        host.view.backgroundColor = .clear

        let window = UIWindow(windowScene: scene)
        window.backgroundColor = .clear
        window.windowLevel = .normal + 1
        window.rootViewController = host
        previousKeyWindow = scene.keyWindow
        // VoiceOver stays inside the viewer: the app's window underneath,
        // navigation bar included, is out of reach while it is open.
        previousKeyWindow?.accessibilityElementsHidden = true
        window.makeKeyAndVisible()
        self.window = window
        return true
    }

    func hide() {
        window?.isHidden = true
        window = nil
        previousKeyWindow?.accessibilityElementsHidden = false
        previousKeyWindow?.makeKey()
    }
}

/// Hands over the window scene a SwiftUI view lives in.
struct WindowSceneReader: UIViewRepresentable {
    let onChange: (UIWindowScene?) -> Void

    func makeUIView(context _: Context) -> SceneView {
        let view = SceneView()
        view.onChange = onChange
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: SceneView, context _: Context) {
        view.onChange = onChange
    }

    final class SceneView: UIView {
        var onChange: (UIWindowScene?) -> Void = { _ in }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            onChange(window?.windowScene)
        }
    }
}
