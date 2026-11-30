import SwiftUI
import UIKit

/// Cross-sample photo gallery. Three columns at default Dynamic Type;
/// `LazyVGrid` adapts down to two at larger sizes. Tapping a tile
/// opens the photo viewer with all photos of the gallery; the viewer
/// links to each photo's sample.
struct PhotosGalleryView: View {
    var body: some View {
        NavigationStack {
            PhotosGalleryScreen()
        }
    }
}

struct PhotosGalleryScreen: View {
    @EnvironmentObject var container: AppContainer
    @State private var stack = PhotoStack(origin: .all, items: [])
    @State private var viewerRequest: PhotoViewerRequest?

    @ScaledMetric(relativeTo: .body) private var tile: CGFloat = 110

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: tile, maximum: tile * 1.4), spacing: AppSpacing.xs)]
    }

    var body: some View {
        ScrollViewReader { proxy in
            Group {
                if stack.items.isEmpty {
                    ContentUnavailableView {
                        Label("Noch keine Fotos", systemImage: "photo.on.rectangle")
                    } description: {
                        Text(
                            "Fotos zu Proben tauchen automatisch hier auf, sobald du beim Anlegen einer Probe ein Bild aufnimmst."
                        )
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: AppSpacing.xs) {
                            ForEach(stack.items) { item in
                                Button {
                                    viewerRequest = PhotoViewerRequest(stack: stack, startPhotoID: item.id)
                                } label: {
                                    GalleryTile(photo: item.photo, tile: tile)
                                }
                                .buttonStyle(.plain)
                                .id(item.id)
                                .accessibilityLabel(accessibilityLabel(for: item))
                            }
                        }
                        .padding(AppSpacing.xs)
                    }
                }
            }
            .photoViewer($viewerRequest) { id in
                // Keep the photo on screen in the viewer visible in the
                // grid, so closing flies back into its tile.
                proxy.scrollTo(id, anchor: .center)
            } onDelete: { item in
                delete(item)
            }
        }
        .navigationTitle("Fotos")
        .task { reload() }
    }

    /// Deletes a photo from the viewer (`PhotoDeletion`) and reloads.
    private func delete(_ item: PhotoStackItem) -> Bool {
        do {
            try PhotoDeletion(photos: container.photos, samples: container.store)
                .delete(photoID: item.id, sampleID: item.photo.sampleId)
        } catch {
            Log.persistence.error("photo delete failed: \(error.localizedDescription)")
            return false
        }
        reload()
        container.sync.kick()
        return true
    }

    private func reload() {
        stack = PhotoStackBuilder(
            photos: container.photos,
            samples: container.store,
            fieldtrips: container.fieldtrips
        ).all()
    }

    private func accessibilityLabel(for item: PhotoStackItem) -> Text {
        // The sample code is best-effort; without the parent sample we
        // just say "Foto".
        if let code = item.sampleCode {
            return Text("Foto zu Probe \(code)")
        }
        return Text("Foto")
    }
}

/// One thumbnail in the gallery grid. Lazy-loads a downsampled preview
/// to keep the scroll smooth when there are dozens of tiles.
private struct GalleryTile: View {
    let photo: LocalPhoto
    let tile: CGFloat

    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle().fill(AppColor.surfaceSecondary)
            }
            if photo.syncStatus != .synced {
                VStack {
                    Spacer()
                    HStack(spacing: AppSpacing.xxs) {
                        Spacer()
                        Image(systemName: photo.syncStatus == .failed
                            ? "exclamationmark.triangle.fill"
                            : "arrow.triangle.2.circlepath")
                            .font(AppFont.caption2)
                            .padding(AppSpacing.xs)
                            .background(.thinMaterial, in: Circle())
                            .padding(AppSpacing.xs)
                    }
                }
            }
        }
        .frame(width: tile, height: tile)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.md))
        .contentShape(Rectangle())
        // Decorative: the button around the tile carries the label.
        .accessibilityHidden(true)
        .photoViewerSource(id: photo.id, image: image, cornerRadius: AppRadius.md)
        .task(id: photo.id) { await load() }
    }

    private func load() async {
        guard image == nil else { return }
        let path = photo.localPath
        let pixels = tile * displayScale
        image = await Task.detached(priority: .userInitiated) {
            PhotoStorage.thumbnail(relativePath: path, maxPixel: pixels)
        }.value
    }
}

#Preview {
    PhotosGalleryView()
        .environmentObject(AppContainer())
}
