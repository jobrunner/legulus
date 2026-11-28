import SwiftUI
import UIKit

/// The stack as a strip of small thumbnails under the photo, as in Apple
/// Photos: scroll it to move through the photos, the current one is
/// wider and set apart from its neighbours. Every change of photo ticks
/// (selection haptic).
///
/// The strip and the pager share `currentID`. The strip only hands on a
/// photo while the user scrolls it; when the pager moves, the strip just
/// follows, so the two never chase each other.
struct PhotoFilmstrip: View {
    let items: [PhotoStackItem]
    @Binding var currentID: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 40
    @State private var stripID: String?
    @State private var userScrolling = false

    /// Width of a photo that is not the current one.
    private var narrowWidth: CGFloat {
        height * 0.75
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView(.horizontal) {
                LazyHStack(spacing: AppSpacing.xxs) {
                    ForEach(items) { item in
                        PhotoFilmstripCell(
                            item: item,
                            height: height,
                            narrowWidth: narrowWidth,
                            isCurrent: item.id == currentID
                        ) {
                            withAnimation(animation) { currentID = item.id }
                        }
                        .id(item.id)
                    }
                }
                .scrollTargetLayout()
            }
            // A thumbnail snaps to the middle; the margins let the first
            // and last one get there.
            .contentMargins(.horizontal, max(0, geo.size.width / 2 - narrowWidth / 2), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $stripID, anchor: .center)
            .scrollIndicators(.hidden)
            .onScrollPhaseChange { _, phase in
                userScrolling = phase == .interacting || phase == .decelerating
            }
        }
        .frame(height: height)
        .sensoryFeedback(.selection, trigger: currentID)
        .onAppear { stripID = currentID }
        .onChange(of: stripID) { _, id in
            if userScrolling, let id, id != currentID { currentID = id }
        }
        .onChange(of: currentID) { _, id in
            guard !userScrolling, id != stripID else { return }
            withAnimation(animation) { stripID = id }
        }
        // VoiceOver pages with the photo itself (adjustable action).
        .accessibilityHidden(true)
    }

    private var animation: Animation? {
        AppMotion.respecting(AppMotion.base, reduceMotion: reduceMotion)
    }
}

/// One thumbnail of the strip; the current one in the photo's own
/// aspect (within limits), the others narrow.
private struct PhotoFilmstripCell: View {
    let item: PhotoStackItem
    let height: CGFloat
    let narrowWidth: CGFloat
    let isCurrent: Bool
    let action: () -> Void

    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?

    private var width: CGFloat {
        guard isCurrent else { return narrowWidth }
        guard let size = image?.size, size.height > 0 else { return height }
        return min(max(height * size.width / size.height, narrowWidth), height * 2)
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                AppColor.surfaceSecondary
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.sm))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, isCurrent ? AppSpacing.sm : 0)
        .task(id: item.id) { await load() }
    }

    private func load() async {
        guard image == nil else { return }
        let path = item.photo.localPath
        let pixels = height * 2 * displayScale
        image = await Task.detached(priority: .utility) {
            PhotoStorage.thumbnail(relativePath: path, maxPixel: pixels)
        }.value
    }
}
