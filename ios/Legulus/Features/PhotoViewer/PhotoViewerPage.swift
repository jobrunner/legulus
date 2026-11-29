import SwiftUI
import UIKit

/// One photo inside the zoomable view: the thumbnail's picture right
/// away, the large one once it is decoded (off the main thread).
struct PhotoViewerPage: View {
    let item: PhotoStackItem
    let placeholder: UIImage?
    let maxPixel: CGFloat
    let fitInsets: UIEdgeInsets
    var onLoaded: (UIImage) -> Void
    var onZoomChange: (Bool) -> Void
    var onSingleTap: () -> Void
    var onVerticalPan: (CGSize) -> Void
    var onVerticalPanEnded: (CGSize, CGPoint) -> Void
    var onPinchShrink: (CGFloat) -> Void
    var onPinchClose: (CGFloat) -> Void

    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            ZoomablePhotoView(
                image: image ?? placeholder,
                fitInsets: fitInsets,
                onZoomChange: onZoomChange,
                onSingleTap: onSingleTap,
                onVerticalPan: onVerticalPan,
                onVerticalPanEnded: onVerticalPanEnded,
                onPinchShrink: onPinchShrink,
                onPinchClose: onPinchClose
            )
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
        .task(id: item.id) { await load() }
    }

    private func load() async {
        guard image == nil else { return }
        let path = item.photo.localPath
        let pixels = maxPixel
        let loaded = await Task.detached(priority: .userInitiated) {
            PhotoStorage.thumbnail(relativePath: path, maxPixel: pixels)
        }.value
        if let loaded {
            image = loaded
            onLoaded(loaded)
        } else {
            failed = true
            Log.ui.warning("photo viewer: image not readable for \(item.id, privacy: .public)")
        }
    }
}

/// The link above the filmstrip: „Probe 261127/3“. One of the two ways
/// to the owner being tried out (the other: the rows in the info panel).
struct PhotoContextChip: View {
    let link: PhotoContextLink
    let action: () -> Void

    private let minTapTarget: CGFloat = 44

    var body: some View {
        Button(action: action) {
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: PhotoContextLinkStyle.systemImage(for: link))
                    .accessibilityHidden(true)
                Text(PhotoContextLinkStyle.kind(for: link))
                    .font(AppFont.captionEmphasized)
                Text(PhotoContextLinkStyle.name(for: link))
                    .font(AppFont.caption.monospacedDigit())
            }
            .foregroundStyle(AppColor.textPrimary)
            .frame(minHeight: minTapTarget)
            .appChipStyle(fill: AppColor.surfaceSecondary)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Öffnet die Zuordnung des Fotos"))
    }
}
