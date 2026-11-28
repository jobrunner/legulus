import SwiftUI
import UIKit

/// Shows the photos of a `PhotoStack` one at a time, the way Apple
/// Photos does: black backdrop, swipe sideways to page (no wrap-around),
/// pinch or double-tap to zoom, tap to hide the bars, swipe down to
/// close, swipe up to reveal the info panel below the photo.
///
/// Swipe down: the photo follows the finger and shrinks, the backdrop
/// fades; on release the viewer pops and the zoom transition shrinks it
/// back into its thumbnail. `ZoomDismissGate` keeps the transition's own
/// drag-to-close gesture from reacting to sideways swipes (a swipe right
/// on the first photo bounces), to pans while zoomed and to swipes with
/// the info panel open.
///
/// Pushed onto the NavigationStack, normally with the zoom transition
/// from the tapped thumbnail (`photoViewerDestination`).
struct PhotoViewerScreen: View {
    let stack: PhotoStack
    /// The photo now on screen, so the caller can zoom back to its
    /// thumbnail and scroll it into view.
    var onCurrentChange: (String) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    @State private var currentID: String?
    @State private var chromeHidden = false
    @State private var infoShown = false
    @State private var zoomed = false
    /// Finger travel of the running vertical swipe, negative = up.
    @State private var dragOffset: CGFloat = 0
    @State private var details: [String: PhotoDetails] = [:]

    /// Swipe distances and speeds that complete a gesture on release.
    private enum Threshold {
        static let openInfo: CGFloat = 60
        static let closeInfo: CGFloat = 60
        static let dismiss: CGFloat = 120
        static let velocity: CGFloat = 600
    }

    init(stack: PhotoStack, startPhotoID: String, onCurrentChange: @escaping (String) -> Void = { _ in }) {
        self.stack = stack
        self.onCurrentChange = onCurrentChange
        let start = stack.items.isEmpty ? nil : stack.items[stack.index(of: startPhotoID)].id
        _currentID = State(initialValue: start)
    }

    /// The chip on the photo: hidden with the bars, with the info panel
    /// and during a swipe.
    private var showsOverlay: Bool {
        !chromeHidden && !infoShown && dragOffset == 0
    }

    private var currentItem: PhotoStackItem? {
        stack.items.first { $0.id == currentID } ?? stack.items.first
    }

    var body: some View {
        GeometryReader { geo in
            let layout = Layout(size: geo.size)
            ZStack(alignment: .top) {
                AppColor.photoViewerBackdrop
                    .opacity(1 - dismissProgress(layout))
                    .ignoresSafeArea()

                pager(pageSize: geo.size)
                    .offset(y: photoOffset(layout))
                    .scaleEffect(1 - dismissProgress(layout) * 0.3)
                    .frame(width: geo.size.width, height: geo.size.height)

                if let item = currentItem, infoShown || dragOffset < 0 {
                    PhotoInfoPanel(item: item, details: details[item.id])
                        .frame(height: layout.panelHeight)
                        .clipShape(UnevenRoundedRectangle(
                            topLeadingRadius: AppRadius.xl,
                            topTrailingRadius: AppRadius.xl
                        ))
                        .offset(y: panelOffset(layout))
                        .transition(.move(edge: .bottom))
                        .accessibilityAddTraits(.isModal)
                }

                if let item = currentItem, let link = stack.overlayLink(for: item), showsOverlay {
                    PhotoContextChip(link: link)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, AppSpacing.lg)
                        .transition(.opacity)
                }
            }
        }
        .background(ZoomDismissGate { velocity in
            zoomed || infoShown || abs(velocity.x) > abs(velocity.y)
        })
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { title }
        }
        .toolbar(chromeHidden || infoShown ? .hidden : .visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .statusBarHidden(chromeHidden)
        .animation(animation(AppMotion.fast), value: chromeHidden)
        .task(id: currentID) { await loadDetails() }
        .onChange(of: currentID) { _, id in
            if let id { onCurrentChange(id) }
        }
    }

    // MARK: - pager

    private func pager(pageSize: CGSize) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(stack.items.enumerated()), id: \.element.id) { index, item in
                    page(item, index: index, pageSize: pageSize)
                        .containerRelativeFrame([.horizontal, .vertical])
                        .id(item.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $currentID)
        .scrollIndicators(.hidden)
        .scrollDisabled(zoomed || infoShown)
        .ignoresSafeArea()
    }

    private func page(_ item: PhotoStackItem, index: Int, pageSize: CGSize) -> some View {
        PhotoViewerPage(
            item: item,
            maxPixel: maxPixel(for: pageSize),
            onZoomChange: { zoomed = $0 },
            onSingleTap: handleTap,
            onVerticalPan: { dragOffset = $0 },
            onVerticalPanEnded: handlePanEnded
        )
        .accessibilityElement()
        .accessibilityLabel(Text("Foto \(index + 1) von \(stack.items.count)"))
        .accessibilityAddTraits(.isImage)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(by: 1)
            case .decrement: step(by: -1)
            @unknown default: break
            }
        }
        .accessibilityAction(named: infoShown ? Text("Details ausblenden") : Text("Details anzeigen")) {
            withAnimation(animation(AppMotion.base)) { infoShown.toggle() }
        }
    }

    /// Long edge of the decoded photo: twice the screen, enough for the
    /// double-tap zoom without holding full-resolution bitmaps.
    private func maxPixel(for size: CGSize) -> CGFloat {
        min(max(size.width, size.height) * displayScale * 2, 3072)
    }

    @ViewBuilder
    private var title: some View {
        if let item = currentItem, !infoShown {
            let date = details[item.id]?.capturedAt ?? item.photo.createdAt
            VStack(spacing: 0) {
                Text(date.formatted(.dateTime.day().month(.wide).year()))
                    .font(AppFont.bodyEmphasized)
                Text(date.formatted(.dateTime.hour().minute()))
                    .font(AppFont.caption)
            }
            .foregroundStyle(AppColor.photoViewerText)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - gestures

    private func handleTap() {
        if infoShown {
            withAnimation(animation(AppMotion.base)) { infoShown = false }
        } else {
            chromeHidden.toggle()
        }
    }

    private func handlePanEnded(_ translation: CGFloat, _ velocity: CGFloat) {
        let anim = animation(AppMotion.spring)
        if infoShown {
            withAnimation(anim) {
                if translation > Threshold.closeInfo || velocity > Threshold.velocity {
                    infoShown = false
                }
                dragOffset = 0
            }
            return
        }
        if translation > Threshold.dismiss || velocity > Threshold.velocity {
            dismiss()
            return
        }
        withAnimation(anim) {
            if translation < -Threshold.openInfo || velocity < -Threshold.velocity {
                infoShown = true
            }
            dragOffset = 0
        }
    }

    private func step(by delta: Int) {
        guard let current = currentItem,
              let index = stack.items.firstIndex(of: current)
        else { return }
        let target = index + delta
        guard stack.items.indices.contains(target) else { return }
        withAnimation(animation(AppMotion.base)) { currentID = stack.items[target].id }
    }

    private func animation(_ base: Animation) -> Animation? {
        AppMotion.respecting(base, reduceMotion: reduceMotion)
    }

    // MARK: - geometry

    /// Sizes that depend on the screen.
    private struct Layout {
        let size: CGSize
        /// Height of the info panel when open.
        var panelHeight: CGFloat {
            size.height * 0.55
        }

        /// How far the photo moves up when the panel opens.
        var photoShift: CGFloat {
            size.height * 0.3
        }
    }

    /// The photo's vertical position: shifted up while the panel is open,
    /// following the finger during a swipe. Travel past the open panel is
    /// damped.
    private func photoOffset(_ layout: Layout) -> CGFloat {
        if infoShown {
            let travel = dragOffset < 0 ? dragOffset * 0.2 : min(dragOffset, layout.photoShift)
            return -layout.photoShift + travel
        }
        return max(dragOffset, -layout.photoShift)
    }

    /// Progress of a swipe down towards closing, 0 … 1.
    private func dismissProgress(_ layout: Layout) -> CGFloat {
        guard !infoShown, dragOffset > 0 else { return 0 }
        return min(dragOffset / (layout.size.height * 0.5), 1)
    }

    /// The panel follows the photo: hidden below the screen when the
    /// photo is in place, fully up when the photo is shifted.
    private func panelOffset(_ layout: Layout) -> CGFloat {
        let progress = min(max(-photoOffset(layout) / layout.photoShift, 0), 1)
        return layout.size.height - layout.panelHeight * progress
    }

    // MARK: - loading

    private func loadDetails() async {
        guard let item = currentItem, details[item.id] == nil else { return }
        let path = item.photo.localPath
        let read = await Task.detached(priority: .userInitiated) {
            PhotoDetails.read(relativePath: path)
        }.value
        details[item.id] = read
    }
}

/// One photo, decoded off the main thread, inside the zoomable view.
private struct PhotoViewerPage: View {
    let item: PhotoStackItem
    let maxPixel: CGFloat
    var onZoomChange: (Bool) -> Void
    var onSingleTap: () -> Void
    var onVerticalPan: (CGFloat) -> Void
    var onVerticalPanEnded: (CGFloat, CGFloat) -> Void

    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            ZoomablePhotoView(
                image: image,
                onZoomChange: onZoomChange,
                onSingleTap: onSingleTap,
                onVerticalPan: onVerticalPan,
                onVerticalPanEnded: onVerticalPanEnded
            )
            if image == nil {
                if failed {
                    VStack(spacing: AppSpacing.sm) {
                        Image(systemName: "photo")
                            .font(AppFont.valueLarge)
                            .accessibilityHidden(true)
                        Text("Foto nicht verfügbar")
                            .font(AppFont.subhead)
                    }
                    .foregroundStyle(AppColor.photoViewerTextSecondary)
                    .allowsHitTesting(false)
                } else {
                    ProgressView()
                        .tint(AppColor.photoViewerText)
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
        } else {
            failed = true
            Log.ui.warning("photo viewer: image not readable for \(item.id, privacy: .public)")
        }
    }
}

/// The link on the photo itself: „Probe 261127/3“. One of the two ways
/// to the owner being tried out (the other: the rows in the info panel).
private struct PhotoContextChip: View {
    let link: PhotoContextLink

    var body: some View {
        NavigationLink {
            PhotoContextLinkDestination(link: link)
        } label: {
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: PhotoContextLinkStyle.systemImage(for: link))
                    .accessibilityHidden(true)
                Text(PhotoContextLinkStyle.kind(for: link))
                    .font(AppFont.captionEmphasized)
                Text(PhotoContextLinkStyle.name(for: link))
                    .font(AppFont.caption.monospacedDigit())
            }
            .foregroundStyle(AppColor.photoViewerText)
            .padding(.horizontal, AppSpacing.md)
            .frame(minHeight: AppSpacing.xxl + AppSpacing.md)
            .background(.ultraThinMaterial, in: Capsule())
            .environment(\.colorScheme, .dark)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Öffnet die Zuordnung des Fotos"))
    }
}
