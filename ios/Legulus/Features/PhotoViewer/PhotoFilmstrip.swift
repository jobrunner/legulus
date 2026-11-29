import SwiftUI
import UIKit

/// The stack as a strip of small thumbnails under the photo, as in Apple
/// Photos: scroll it to move through the photos. At rest the current one
/// is wider and set apart from its neighbours; while the strip is being
/// scrolled it shrinks to the others' width and the gaps close, so the
/// strip glides evenly. On release it opens up again around the photo
/// that snapped to the middle. Every change of photo ticks (selection
/// haptic). Portrait and landscape photos look the same: square crops,
/// the current one a wider crop.
///
/// Layout trick: every thumbnail takes the same narrow slot, so the
/// view-aligned snapping centres the current one exactly. Its extra width
/// and the wider gaps are drawn, not laid out: the current thumbnail
/// overhangs its slot on both sides and its neighbours are moved outward.
///
/// The strip and the pager share `currentID`. The strip only hands on a
/// photo while the user scrolls it; when the pager moves, the strip just
/// follows, so the two never chase each other.
struct PhotoFilmstrip: View {
    let items: [PhotoStackItem]
    @Binding var currentID: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var height = PhotoViewerMetrics.filmstripHeight
    @State private var stripID: String?
    @State private var userScrolling = false
    /// At rest: the current photo is wide and set apart.
    @State private var expanded = true

    /// Width of every slot, and of a thumbnail that is not the current one.
    private var narrowWidth: CGFloat {
        height * 0.75
    }

    /// Width of the current thumbnail at rest.
    private var wideWidth: CGFloat {
        height * 1.5
    }

    private let gap = AppSpacing.xxs

    /// How far each neighbour moves outward at rest: half the current
    /// one's extra width, plus a third more gap than the plain one
    /// between the current photo and its neighbours.
    private var spread: CGFloat {
        (wideWidth - narrowWidth) / 2 + AppSpacing.sm * 4 / 3
    }

    private var currentIndex: Int? {
        items.firstIndex { $0.id == currentID }
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView(.horizontal) {
                LazyHStack(spacing: gap) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        cell(item, index: index)
                    }
                }
                .scrollTargetLayout()
            }
            // A slot snaps to the middle; the margins let the first and
            // last one get there.
            .contentMargins(.horizontal, max(0, geo.size.width / 2 - narrowWidth / 2), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $stripID, anchor: .center)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .onScrollPhaseChange { _, phase in
                // Only the user's own scrolling closes the strip up; when it
                // just follows the pager it stays open.
                let scrolling = phase == .interacting || phase == .decelerating
                userScrolling = scrolling
                withAnimation(animation) { expanded = !scrolling }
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
        .animation(animation, value: currentID)
        // VoiceOver pages with the photo itself (adjustable action).
        .accessibilityHidden(true)
    }

    private func cell(_ item: PhotoStackItem, index: Int) -> some View {
        let isCurrent = item.id == currentID
        let wide = isCurrent && expanded
        return PhotoFilmstripCell(item: item, width: wide ? wideWidth : narrowWidth, height: height) {
            withAnimation(animation) { currentID = item.id }
        }
        // The slot stays narrow; a wide thumbnail overhangs it evenly.
        .frame(width: narrowWidth)
        .offset(x: offset(for: index))
        .zIndex(isCurrent ? 1 : 0)
        .id(item.id)
    }

    private func offset(for index: Int) -> CGFloat {
        guard expanded, let current = currentIndex, index != current else { return 0 }
        return index < current ? -spread : spread
    }

    private var animation: Animation? {
        AppMotion.respecting(AppMotion.base, reduceMotion: reduceMotion)
    }
}

/// One thumbnail of the strip, a centred crop of the photo.
private struct PhotoFilmstripCell: View {
    let item: PhotoStackItem
    let width: CGFloat
    let height: CGFloat
    let action: () -> Void

    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?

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
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
