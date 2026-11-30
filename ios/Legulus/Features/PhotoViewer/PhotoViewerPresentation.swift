import SwiftUI
import UIKit

/// What an entry screen opens: a stack and the photo to start with.
struct PhotoViewerRequest: Identifiable, Equatable {
    let id = UUID()
    let stack: PhotoStack
    let startPhotoID: String

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id
    }
}

/// Shared by an entry screen's thumbnails and the viewer it opens. The
/// thumbnails report where they are and the picture they already show;
/// the viewer flies the photo out of that frame and back into it.
@Observable
final class PhotoViewerPresenter {
    /// The thumbnail of the photo in the viewer is hidden, so the photo
    /// looks lifted out of the list rather than copied.
    var hiddenPhotoID: String?
    /// Window frames of the thumbnails, by photo id (last known; check
    /// that one is on screen before flying to it).
    @ObservationIgnored var frames: [String: CGRect] = [:]
    /// The decoded thumbnails, by photo id: the opening flight starts
    /// with them while the viewer decodes the large picture.
    @ObservationIgnored var images: [String: UIImage] = [:]
    /// Corner radius of each thumbnail: the flight rounds its corners
    /// on the way into it, so nothing snaps on landing.
    @ObservationIgnored var cornerRadii: [String: CGFloat] = [:]
}

extension EnvironmentValues {
    /// Set by `photoViewer(_:onCurrentChange:onDelete:)`, read by
    /// `photoViewerSource(id:image:cornerRadius:)`.
    @Entry var photoViewerPresenter: PhotoViewerPresenter?
}

/// Opens `PhotoViewerScreen` over the entry screen.
///
/// Not a navigation push and not a modal cover: the viewer gets a clear
/// window of its own above the app's window (`PhotoViewerWindow`), so
/// the list stays visible behind it and nothing of the system's
/// presentation machinery is left over afterwards. The viewer animates
/// itself (from the thumbnail to full screen and back), and while a
/// photo is swiped down the real list shows through. A link from the
/// viewer (chip, info panel) closes it and is then pushed onto the
/// entry screen's NavigationStack; a link to the sample the stack comes
/// from only closes it.
private struct PhotoViewerPresentation: ViewModifier {
    @Binding var request: PhotoViewerRequest?
    let onCurrentChange: (String) -> Void
    let onDelete: (PhotoStackItem) -> Bool
    @State private var presenter = PhotoViewerPresenter()
    @State private var window = PhotoViewerWindow()
    @State private var isPresented = false
    @State private var linkTarget: PhotoContextLink?

    /// A few frames: long enough for the list to show the thumbnail again.
    private static let windowRemovalDelay: TimeInterval = 0.05

    func body(content: Content) -> some View {
        content
            .environment(\.photoViewerPresenter, presenter)
            .background(WindowSceneReader { window.scene = $0 })
            .onChange(of: request) { _, new in
                guard let new, !isPresented else { return }
                present(new)
            }
            .navigationDestination(item: $linkTarget) { link in
                PhotoContextLinkDestination(link: link)
            }
    }

    private func present(_ request: PhotoViewerRequest) {
        presenter.hiddenPhotoID = request.startPhotoID
        isPresented = window.show(
            PhotoViewerScreen(
                stack: request.stack,
                startPhotoID: request.startPhotoID,
                presenter: presenter,
                onDelete: onDelete,
                onCurrentChange: { id in
                    presenter.hiddenPhotoID = id
                    onCurrentChange(id)
                },
                onClose: { link in close(request, opening: link) }
            )
        )
        if !isPresented {
            Log.ui.error("photo viewer: no window scene to present in")
            self.request = nil
            presenter.hiddenPhotoID = nil
        }
    }

    private func close(_ request: PhotoViewerRequest, opening link: PhotoContextLink?) {
        // The thumbnail comes back first; the list redraws it a frame
        // later. Until then the landed photo covers it exactly, so the
        // window goes a moment after instead of leaving a gap for a frame.
        presenter.hiddenPhotoID = nil
        window.hide(after: Self.windowRemovalDelay)
        isPresented = false
        self.request = nil
        if let link, !request.stack.isOrigin(link) {
            linkTarget = link
        }
    }
}

/// Reports a thumbnail's frame and picture to the photo viewer and hides
/// it while its photo is in the viewer.
private struct PhotoViewerSource: ViewModifier {
    let id: String
    let image: UIImage?
    let cornerRadius: CGFloat

    @Environment(\.photoViewerPresenter) private var presenter

    func body(content: Content) -> some View {
        content
            .opacity(presenter?.hiddenPhotoID == id ? 0 : 1)
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { frame in
                presenter?.frames[id] = frame
            }
            .onChange(of: image, initial: true) { _, image in
                presenter?.images[id] = image
                presenter?.cornerRadii[id] = cornerRadius
            }
        // Frames are not dropped on disappear: opening the cover reports
        // the list as disappeared without moving it. A frame left over
        // from a cell scrolled away lies off screen, and the viewer only
        // flies to frames it can see.
    }
}

extension View {
    /// Opens the photo viewer for `request`; see `PhotoViewerPresentation`.
    /// `onCurrentChange` gets the photo on screen, so the caller can
    /// scroll its thumbnail into view for the flight back.
    /// `onDelete` deletes a photo from the viewer's trash button (after
    /// the viewer asked) and refreshes the caller; false when it failed.
    func photoViewer(
        _ request: Binding<PhotoViewerRequest?>,
        onCurrentChange: @escaping (String) -> Void = { _ in },
        onDelete: @escaping (PhotoStackItem) -> Bool
    ) -> some View {
        modifier(PhotoViewerPresentation(request: request, onCurrentChange: onCurrentChange, onDelete: onDelete))
    }

    /// Marks a thumbnail the photo viewer flies from and back to;
    /// `cornerRadius` is the thumbnail's, for a seamless landing.
    func photoViewerSource(id: String, image: UIImage?, cornerRadius: CGFloat) -> some View {
        modifier(PhotoViewerSource(id: id, image: image, cornerRadius: cornerRadius))
    }
}
