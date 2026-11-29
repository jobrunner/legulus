import SwiftUI
import UIKit

/// Shows the photos of a `PhotoStack` one at a time, the way Apple
/// Photos does.
///
/// Two looks: with bars (system background, date at the top, filmstrip
/// and toolbar at the bottom), and, after a tap on the photo, the photo
/// alone on black. Swipe sideways to page (no wrap-around), pinch or
/// double-tap to zoom, swipe up for the info panel. Swipe down or pinch
/// in to close.
///
/// Lies over the entry screen (`photoViewer(_:onCurrentChange:onDelete:)`)
/// and animates itself: on open the thumbnail's picture flies from its
/// frame to full screen while the bars fade in; on close the photo on
/// screen flies back into its thumbnail, rounding its corners on the
/// way. While a photo is swiped down or pinched in, the backdrop fades
/// and the list shows through.
struct PhotoViewerScreen: View {
    let presenter: PhotoViewerPresenter
    let onDelete: (PhotoStackItem) -> Bool
    var onCurrentChange: (String) -> Void
    /// Ends the presentation; with a link the caller opens it afterwards.
    var onClose: (PhotoContextLink?) -> Void

    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.displayScale) private var displayScale
    /// Room below the info panel's content for the toolbar pills.
    @ScaledMetric(relativeTo: .title2) private var toolbarClearance: CGFloat = 96
    @ScaledMetric(relativeTo: .title2) var toolbarHeight = PhotoViewerMetrics.toolbarHeight
    @ScaledMetric(relativeTo: .body) var filmstripHeight = PhotoViewerMetrics.filmstripHeight

    /// The photos; shrinks when one is deleted here.
    @State var stack: PhotoStack
    @State var currentID: String?
    /// The pager is up; false during the flights.
    @State var isOpen = false
    /// The bars are wanted (they fade in with the opening flight and out
    /// with the closing one).
    @State var barsShown = false
    /// After a tap: the photo alone on black.
    @State var immersive = false
    @State var infoShown = false
    /// The info panel has come to rest: photo and panel are now one page
    /// that scrolls as a whole (`PhotoInfoPage`).
    @State var infoSettled = false
    /// Scroll offset of the settled info page, positive = panel up.
    @State var infoScroll: CGFloat = 0
    /// Top safe-area inset: the photo above the info panel starts below it.
    @State var safeTop: CGFloat = 0
    @State var safeBottom: CGFloat = 0
    /// The info panel animates in from the button or out again: its
    /// layers stay until the animation has finished.
    @State var infoAnimating = false
    @State var zoomed = false
    /// Finger travel of the running vertical swipe, negative height = up.
    @State var drag: CGSize = .zero
    /// Size relative to the fitted photo while pinched in below it.
    @State var pinchScale: CGFloat = 1
    @State var backdropOpacity: Double = 0
    @State var flight: Flight?
    @State var confirmingDelete = false
    @State private var details: [String: PhotoDetails] = [:]
    /// Large pictures the pages have decoded, for the flight back.
    @State var pageImages: [String: UIImage] = [:]
    /// A close asked for from outside the stage (bars, escape): the stage
    /// knows the geometry and runs the flight.
    @State private var closeRequest: CloseRequest?

    /// A picture moving between thumbnail and full screen.
    struct Flight {
        let image: UIImage
        var rect: CGRect
        var cornerRadius: CGFloat
        var opacity: Double = 1
    }

    private struct CloseRequest: Equatable {
        let id = UUID()
        let link: PhotoContextLink?
    }

    init(
        stack: PhotoStack,
        startPhotoID: String,
        presenter: PhotoViewerPresenter,
        onDelete: @escaping (PhotoStackItem) -> Bool,
        onCurrentChange: @escaping (String) -> Void,
        onClose: @escaping (PhotoContextLink?) -> Void
    ) {
        self.presenter = presenter
        self.onDelete = onDelete
        self.onCurrentChange = onCurrentChange
        self.onClose = onClose
        _stack = State(initialValue: stack)
        let start = stack.items.isEmpty ? nil : stack.items[stack.index(of: startPhotoID)].id
        _currentID = State(initialValue: start)
    }

    var currentItem: PhotoStackItem? {
        stack.items.first { $0.id == currentID } ?? stack.items.first
    }

    /// The link on the photo shows with the bars, while nothing moves.
    private var showsLink: Bool {
        barsShown && !immersive && !infoInvolved && !dismissing && !zoomed && drag == .zero
    }

    /// The photo is being swiped down or pinched in: the bars make room.
    private var dismissing: Bool {
        (!infoShown && drag.height > 0) || pinchScale < 1
    }

    var body: some View {
        ZStack {
            GeometryReader { geo in
                stage(PhotoViewerLayout(frame: geo.frame(in: .global)))
            }
            .ignoresSafeArea()

            if barsShown, !immersive, !dismissing, let item = currentItem {
                PhotoViewerChrome(
                    items: stack.items,
                    currentID: $currentID,
                    takenAt: details[item.id]?.capturedAt ?? item.photo.createdAt,
                    showsTitle: !infoShown,
                    showsStrip: !infoShown && drag.height >= 0 && !infoOpening,
                    infoShown: infoShown,
                    onClose: { closeRequest = CloseRequest(link: $0) },
                    onToggleInfo: toggleInfo,
                    onDelete: { confirmingDelete = true }
                )
                // The filmstrip leaves quickly as soon as the info moves.
                .animation(animation(AppMotion.fast), value: infoInvolved)
                .transition(.opacity)
            }
        }
        .onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { insets in
            safeTop = insets.top
            safeBottom = insets.bottom
        }
        .statusBarHidden(immersive || !barsShown)
        .animation(animation(AppMotion.fast), value: immersive)
        .animation(animation(AppMotion.fast), value: infoShown)
        .task(id: currentID) { await loadDetails() }
        .onChange(of: currentID) { _, id in
            if let id { onCurrentChange(id) }
        }
        .confirmationDialog("Foto löschen?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Löschen", role: .destructive, action: deleteCurrent)
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Das Foto wird vom Gerät und, falls schon hochgeladen, vom Server entfernt.")
        }
        .accessibilityAction(.escape) { closeRequest = CloseRequest(link: nil) }
    }

    // MARK: - stage

    /// Backdrop, pager, flight and info panel, in full-screen coordinates.
    private func stage(_ layout: PhotoViewerLayout) -> some View {
        ZStack(alignment: .top) {
            (immersive ? AppColor.photoViewerBackdrop : AppColor.surface)
                .opacity(backdropOpacity * (1 - dismissProgress(layout)))

            pager(layout)
                .scaleEffect(pagerScale(layout))
                .offset(x: dragX, y: photoOffset(layout))
                .opacity(isOpen && !infoInvolved ? 1 : 0)
                .allowsHitTesting(!infoSettled)

            // With the info panel the photo is drawn here, pinned to the
            // edges and cropped to the room above the panel.
            if isOpen, infoInvolved, let image = currentImage, let photo = infoPhoto(layout) {
                Image(uiImage: image)
                    .resizable()
                    .frame(width: photo.image.width, height: photo.image.height)
                    .position(x: photo.image.midX, y: photo.image.midY)
                    .mask {
                        Rectangle()
                            .frame(width: photo.frame.width, height: photo.frame.height)
                            .position(x: photo.frame.midX, y: photo.frame.midY)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            if let flight {
                Image(uiImage: flight.image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: flight.rect.width, height: flight.rect.height)
                    .clipShape(RoundedRectangle(cornerRadius: flight.cornerRadius))
                    .position(x: flight.rect.midX, y: flight.rect.midY)
                    .opacity(flight.opacity)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            // During a flight touches end here, whole. Switching the pager's
            // hit testing on mid-touch instead would hand it half a gesture
            // and leave it stuck between two pages.
            if !isOpen {
                Color.clear
                    .contentShape(Rectangle())
                    .accessibilityHidden(true)
            }

            if isOpen, let item = currentItem {
                infoLayer(item, layout: layout)
            }
        }
        .onAppear { open(layout) }
        .onChange(of: closeRequest) { _, request in
            if let request { close(opening: request.link, layout: layout) }
        }
    }

    /// The info panel: one scrolling page once at rest, otherwise the
    /// top of the panel sliding in or out with the photo.
    @ViewBuilder
    private func infoLayer(_ item: PhotoStackItem, layout: PhotoViewerLayout) -> some View {
        if infoSettled {
            PhotoInfoPage(
                spacerHeight: layout.infoPanelTop,
                panelMinHeight: layout.panelHeight,
                bottomInset: toolbarClearance,
                panel: { infoPanel(item, layout: layout) },
                onScroll: { infoScroll = $0 },
                onClose: closeInfo
            )
        } else if infoInvolved {
            // On its way in or out: the panel from its top edge down to the
            // bottom of the screen, as the settled page shows it.
            infoPanel(item, layout: layout)
                .frame(height: max(layout.size.height - panelTop(layout), 0), alignment: .top)
                .background(AppColor.surfaceGrouped)
                .offset(y: panelTop(layout))
                // Attached under the photo from the first move; fades in
                // over the first stretch so it does not pop up.
                .opacity(min(infoProgress(layout) * 4, 1))
                .allowsHitTesting(false)
        }
    }

    private func infoPanel(_ item: PhotoStackItem, layout: PhotoViewerLayout) -> some View {
        PhotoInfoPanel(item: item, details: details[item.id]) { link in
            close(opening: link, layout: layout)
        }
    }

    /// The best picture of the photo on screen so far.
    var currentImage: UIImage? {
        guard let item = currentItem else { return nil }
        return pageImages[item.id] ?? presenter.images[item.id]
    }

    // MARK: - pager

    private func pager(_ layout: PhotoViewerLayout) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(stack.items.enumerated()), id: \.element.id) { index, item in
                    page(item, index: index, layout: layout)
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
    }

    private func page(_ item: PhotoStackItem, index: Int, layout: PhotoViewerLayout) -> some View {
        PhotoViewerPage(
            item: item,
            placeholder: presenter.images[item.id],
            maxPixel: min(max(layout.size.width, layout.size.height) * displayScale * 2, 3072),
            fitInsets: fitInsets(layout),
            link: stack.overlayLink(for: item),
            showsLink: showsLink,
            onLink: { closeRequest = CloseRequest(link: $0) },
            onLoaded: { pageImages[item.id] = $0 },
            onZoomChange: { zoomed = $0 },
            onSingleTap: handleTap,
            onVerticalPan: { drag = $0 },
            onVerticalPanEnded: { translation, velocity in
                handlePanEnded(translation, velocity, layout: layout)
            },
            onPinchShrink: { scale in
                if isOpen { pinchScale = scale }
            },
            onPinchClose: { _ in
                close(opening: nil, layout: layout)
            }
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
        .accessibilityAction(named: infoShown ? Text("Details ausblenden") : Text("Details anzeigen"), toggleInfo)
        .accessibilityAction(named: Text("Löschen")) { confirmingDelete = true }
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
