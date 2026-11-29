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
    var onLink: (PhotoContextLink) -> Void
    var onLoaded: (UIImage) -> Void
    var onZoomChange: (Bool) -> Void
    var onSingleTap: () -> Void
    var onVerticalPan: (CGSize) -> Void
    var onVerticalPanEnded: (CGSize, CGPoint) -> Void
    var onPinchShrink: (CGFloat) -> Void
    var onPinchClose: (CGFloat) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
        .overlay { linkButton }
        .animation(AppMotion.respecting(AppMotion.fast, reduceMotion: reduceMotion), value: showsLink)
        .task(id: item.id) { await load() }
    }

    /// In the photo's lower right corner, inside the photo.
    @ViewBuilder
    private var linkButton: some View {
        if let link, let size = (image ?? placeholder)?.size {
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
