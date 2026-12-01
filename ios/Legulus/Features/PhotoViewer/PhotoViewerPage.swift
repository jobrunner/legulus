import SwiftUI
import UIKit

/// One photo inside the zoomable view: the thumbnail's picture right
/// away, the large one once it is decoded (off the main thread). The
/// link to the photo's owner sits in its lower right corner, so it moves
/// with the photo when paging.
struct PhotoViewerPage: View {
    let item: PhotoStackItem
    let placeholder: UIImage?
    let maxPixel: CGFloat
    /// The photo is fitted into the page less these insets.
    let fitInsets: UIEdgeInsets
    /// The owner this photo leads to (`PhotoStack.overlayLink`).
    let link: PhotoContextLink?
    /// The link is wanted now (bars up, nothing moving).
    let showsLink: Bool
    /// The pager shows this photo; any other page drops its zoom.
    let isCurrent: Bool
    /// This photo or one next to it is on screen. Only then the page
    /// holds its large picture: `LazyHStack` keeps the state of pages it
    /// has shown, so pictures kept everywhere added up to hundreds of MB.
    let nearCurrent: Bool
    var onLink: (PhotoContextLink) -> Void
    var onLoaded: (UIImage) -> Void
    /// The photo's pixel size from its file (`PhotoStorage.pixelSize`):
    /// the screen fits the flights with the same shape as the page.
    var onSourceSize: (CGSize) -> Void
    var onZoomChange: (Bool) -> Void
    var onZoomedFrame: (CGRect?) -> Void
    var onSingleTap: () -> Void
    var onVerticalPan: (CGSize) -> Void
    var onVerticalPanEnded: (CGSize, CGPoint) -> Void
    var onPinchShrink: (CGFloat) -> Void
    var onPinchClose: (CGFloat) -> Void
    /// What VoiceOver says and does on the photo. Set on the photo
    /// itself, not on the page: the link button lies over the photo and
    /// has to stay an element of its own.
    let photoAccessibility: PhotoAccessibility

    struct PhotoAccessibility {
        let label: Text
        let infoActionName: Text
        /// Swipe up or down on the photo: +1 next photo, -1 previous.
        let onStep: (Int) -> Void
        let onToggleInfo: () -> Void
        let onDelete: () -> Void
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var image: UIImage?
    @State private var failed = false
    /// Pixel size of the photo file, upright: the shape the photo is
    /// fitted with, whichever picture is shown.
    @State private var sourceSize: CGSize?
    /// The photo at (nearly) full resolution, only while zoomed in.
    @State private var detail: UIImage?
    @State private var detailTask: Task<Void, Never>?
    /// Counts detail loads; a load only finishes its own, never a newer
    /// one started after a zoom out and back in.
    @State private var detailGeneration = 0
    /// The photo is zoomed in right now: a zoom that starts before the
    /// first picture is decoded gets its detail once that is there.
    @State private var isZoomed = false

    /// Long edge of the picture loaded for zooming in. Covers a 12 MP
    /// photo (4032 px) whole; a 48 MP photo comes in at about 16 MP
    /// (64 MB decoded) instead of 190 MB.
    private static let detailMaxPixel: CGFloat = 4608

    var body: some View {
        ZStack {
            ZoomablePhotoView(
                image: image ?? placeholder,
                fitInsets: fitInsets,
                detailImage: detail,
                sourceSize: sourceSize,
                isCurrent: isCurrent,
                onZoomedFrame: onZoomedFrame,
                onZoomChange: { zoomed in
                    onZoomChange(zoomed)
                    isZoomed = zoomed
                    if zoomed { loadDetail() } else { dropDetail() }
                },
                onSingleTap: onSingleTap,
                onVerticalPan: onVerticalPan,
                onVerticalPanEnded: onVerticalPanEnded,
                onPinchShrink: onPinchShrink,
                onPinchClose: onPinchClose
            )
            .accessibilityElement()
            .accessibilityLabel(photoAccessibility.label)
            .accessibilityAddTraits(.isImage)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: photoAccessibility.onStep(1)
                case .decrement: photoAccessibility.onStep(-1)
                @unknown default: break
                }
            }
            .accessibilityAction(named: photoAccessibility.infoActionName, photoAccessibility.onToggleInfo)
            .accessibilityAction(named: Text("Löschen"), photoAccessibility.onDelete)
            if image == nil, placeholder == nil {
                if failed {
                    VStack(spacing: AppSpacing.sm) {
                        Image(systemName: "photo")
                            .font(AppFont.valueLarge)
                            .accessibilityHidden(true)
                        Text("Foto nicht verfügbar")
                            .font(AppFont.subhead)
                    }
                    .foregroundStyle(AppColor.textSecondary)
                    .allowsHitTesting(false)
                } else {
                    ProgressView()
                        .allowsHitTesting(false)
                }
            }
        }
        .overlay { linkButton }
        .animation(AppMotion.respecting(AppMotion.fast, reduceMotion: reduceMotion), value: showsLink)
        .task(id: LoadKey(id: item.id, near: nearCurrent)) {
            if nearCurrent {
                await load()
            } else {
                release()
            }
        }
        // The viewer keeps large pictures only near the photo on screen;
        // a page coming back into view reports its picture again.
        .onAppear { if let image { onLoaded(image) } }
    }

    /// In the photo's lower right corner, inside the photo.
    @ViewBuilder
    private var linkButton: some View {
        if let link, let size = sourceSize ?? (image ?? placeholder)?.size {
            GeometryReader { geo in
                let bounds = CGRect(origin: .zero, size: geo.size)
                let rect = PhotoViewerGeometry.placed(size, in: bounds.inset(by: fitInsets), centredIn: bounds)
                if showsLink {
                    PhotoContextLinkButton(link: link) { onLink(link) }
                        .padding(AppSpacing.md)
                        .frame(width: rect.width, height: rect.height, alignment: .bottomTrailing)
                        .position(x: rect.midX, y: rect.midY)
                        .transition(.opacity)
                }
            }
        }
    }

    private struct LoadKey: Equatable {
        let id: String
        let near: Bool
    }

    /// Far from the photo on screen: the large pictures go, the
    /// thumbnail (`placeholder`) stays for a quick look when paging back.
    private func release() {
        image = nil
        dropDetail()
    }

    private func load() async {
        guard image == nil else { return }
        let path = item.photo.localPath
        // The header first: it takes no decoding, so the photo has its
        // exact shape long before the large picture is there.
        if sourceSize == nil {
            let size = await Task.detached(priority: .userInitiated) {
                PhotoStorage.pixelSize(relativePath: path)
            }.value
            guard !Task.isCancelled else { return }
            if let size {
                sourceSize = size
                onSourceSize(size)
            }
        }
        let pixels = maxPixel
        let loaded = await Task.detached(priority: .userInitiated) {
            PhotoStorage.thumbnail(relativePath: path, maxPixel: pixels)
        }.value
        // The page may have moved away while decoding (`release` ran in
        // the meantime): a late picture must not come back in.
        guard !Task.isCancelled else { return }
        if let loaded {
            image = loaded
            onLoaded(loaded)
            // Zoomed in already while decoding: the zoom stays (same
            // photo), so no zoom change will ask for the detail.
            if isZoomed { loadDetail() }
        } else {
            failed = true
            Log.ui.warning("photo viewer: image not readable for \(item.id, privacy: .public)")
        }
    }

    /// Zoomed in: the photo at full resolution (up to `detailMaxPixel`)
    /// once, if the file has more than the picture on screen.
    private func loadDetail() {
        guard detail == nil, detailTask == nil, let sourceSize, let image else { return }
        let target = min(max(sourceSize.width, sourceSize.height), Self.detailMaxPixel)
        guard target > max(image.size.width, image.size.height) * image.scale else { return }
        let path = item.photo.localPath
        detailGeneration += 1
        let generation = detailGeneration
        detailTask = Task {
            let loaded = await Task.detached(priority: .userInitiated) {
                PhotoStorage.thumbnail(relativePath: path, maxPixel: target)
            }.value
            guard generation == detailGeneration, !Task.isCancelled else { return }
            detail = loaded
            detailTask = nil
        }
    }

    /// Back to the fitted photo: the large picture goes.
    private func dropDetail() {
        detailTask?.cancel()
        detailTask = nil
        detailGeneration += 1
        detail = nil
    }
}

/// The link to the photo's owner, round and translucent on the photo
/// like the camera's controls: a test tube for a sample, a calendar for
/// a fieldtrip. VoiceOver reads the owner („Probe 261127/3“).
struct PhotoContextLinkButton: View {
    let link: PhotoContextLink
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 44
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 22
    private let hairline: CGFloat = 1
    @Environment(\.colorSchemeContrast) private var contrast

    private var scrim: Color {
        contrast == .increased ? AppColor.photoOverlayScrimIncreased : AppColor.photoOverlayScrim
    }

    var body: some View {
        Button(action: action) {
            icon
                .foregroundStyle(AppColor.photoOverlaySymbol)
                .frame(width: size, height: size)
                .background {
                    Circle()
                        .fill(.ultraThinMaterial)
                        .overlay(Circle().fill(scrim))
                        .environment(\.colorScheme, .dark)
                }
                .overlay(Circle().strokeBorder(AppColor.photoOverlayRing, lineWidth: hairline))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityHint(Text("Öffnet die Zuordnung des Fotos"))
        .accessibilityIdentifier("photoContextLink")
    }

    @ViewBuilder
    private var icon: some View {
        switch link {
        case .sample:
            TestTubeIcon()
                .frame(width: iconSize, height: iconSize)
        case .fieldtrip:
            Image(systemName: PhotoContextLinkStyle.systemImage(for: link))
                .font(AppFont.headline)
        }
    }

    private var label: Text {
        switch link {
        case let .sample(_, code): Text("Probe \(code)")
        case let .fieldtrip(_, title): Text("Exkursion \(title)")
        }
    }
}
