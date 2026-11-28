import SwiftUI

/// What the caller pushes: a stack and the photo to start with.
struct PhotoViewerRequest: Hashable, Identifiable {
    let id = UUID()
    let stack: PhotoStack
    let startPhotoID: String

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

/// Pushes `PhotoViewerScreen` for a request with the zoom transition
/// from the thumbnail marked `.matchedTransitionSource(id: photo.id,
/// in: namespace)`. Paging in the viewer moves the transition's source
/// along, so closing zooms back into the thumbnail of the photo on
/// screen.
private struct PhotoViewerDestination: ViewModifier {
    @Binding var request: PhotoViewerRequest?
    let namespace: Namespace.ID
    let onCurrentChange: (String) -> Void

    @State private var zoomSourceID: String?

    func body(content: Content) -> some View {
        content
            .navigationDestination(item: $request) { request in
                PhotoViewerScreen(stack: request.stack, startPhotoID: request.startPhotoID) { id in
                    zoomSourceID = id
                    onCurrentChange(id)
                }
                .navigationTransition(.zoom(sourceID: zoomSourceID ?? request.startPhotoID, in: namespace))
            }
            .onChange(of: request) { _, new in
                zoomSourceID = new?.startPhotoID
            }
    }
}

extension View {
    /// See `PhotoViewerDestination`.
    func photoViewerDestination(
        _ request: Binding<PhotoViewerRequest?>,
        namespace: Namespace.ID,
        onCurrentChange: @escaping (String) -> Void = { _ in }
    ) -> some View {
        modifier(PhotoViewerDestination(request: request, namespace: namespace, onCurrentChange: onCurrentChange))
    }
}
