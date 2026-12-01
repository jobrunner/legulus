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
    @ScaledMetric(relativeTo: .title3) var backButtonSize = PhotoViewerMetrics.backButton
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
    /// How far the info page was pulled down past its top when closing
    /// started: the sliding layers take it over, so the hand-over from
    /// the page shows exactly the same picture.
    @State var infoPull: CGFloat = 0
    /// Scroll position of the info page: back to the top whenever it
    /// gives way to the sliding layers, so it starts there next time.
    @State var infoScrollPosition = ScrollPosition(edge: .top)
    /// The photo whose info panel is built ahead, hidden: set once the
    /// pager has come to rest on it (`prepareInfo`).
    @State private var preparedInfoID: String?
    /// Top safe-area inset: the photo above the info panel starts below it.
    @State var safeTop: CGFloat = 0
    @State var safeBottom: CGFloat = 0
    /// The info panel animates in from the button or out again: its
    /// layers stay until the animation has finished.
    @State var infoAnimating = false
    /// The photo on screen is zoomed in (reported by its page only).
    @State var zoomed = false
    /// Where the zoomed photo lies right now, so the flight back starts
    /// from the visible crop. A plain box, not observed: it changes with
    /// every frame of a pan and must not re-render the viewer.
    @State var zoomedPhoto = ZoomedPhotoFrame()

    final class ZoomedPhotoFrame {
        /// Window coordinates; nil while the photo is at its fitted size.
        var frame: CGRect?
    }

    /// Finger travel of the running vertical swipe, negative height = up.
    @State var drag: CGSize = .zero
    /// Size relative to the fitted photo while pinched in below it.
    @State var pinchScale: CGFloat = 1
    @State var backdropOpacity: Double = 0
    @State var flight: Flight?
    /// The photo the trash was tapped for: the question and the deletion
    /// stay with it even if the filmstrip is still rolling to another.
    @State var deleteTarget: PhotoStackItem?
    @State private var details: [String: PhotoDetails] = [:]
    /// Large pictures the pages have decoded, for the flight back and the
    /// photo above the info panel: only the photo on screen and its two
    /// neighbours (`keepImagesNearCurrent`). Each one is about 27 MB
    /// decoded; kept for every photo visited they added up to hundreds of
    /// MB in a large stack.
    @State var pageImages: [String: UIImage] = [:]
    /// Pixel sizes of the photo files, as the pages read them: flights,
    /// info photo and pages fit the photo with the same, exact shape.
    @State var sourceSizes: [String: CGSize] = [:]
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

    /// The bars are on screen.
    private var chromeShown: Bool {
        barsShown && !immersive && !dismissing
    }

    /// The photo is being swiped down or pinched in: the bars make room.
    var dismissing: Bool {
        (!infoShown && drag.height > 0) || pinchScale < 1
    }

    var body: some View {
        ZStack {
            GeometryReader { geo in
                stage(PhotoViewerLayout(frame: geo.frame(in: .global)))
            }
            .ignoresSafeArea()

            if let item = currentItem {
                // Always in the hierarchy, shown and hidden by opacity only:
                // a removal transition dropped the bars for a frame at the
                // start of the closing flight and then faded a ghost of them.
                PhotoViewerChrome(
                    items: stack.items,
                    currentID: $currentID,
                    takenAt: details[item.id]?.capturedAt ?? item.photo.createdAt,
                    showsTitle: !infoShown,
                    showsStrip: !infoShown && drag.height >= 0 && !infoOpening,
                    infoShown: infoShown,
                    onClose: { closeRequest = CloseRequest(link: $0) },
                    onToggleInfo: toggleInfo,
                    onDelete: { deleteTarget = currentItem }
                )
                // The filmstrip leaves quickly as soon as the info moves.
                .animation(animation(AppMotion.fast), value: infoInvolved)
                .opacity(chromeShown ? 1 : 0)
                .allowsHitTesting(chromeShown)
                .accessibilityHidden(!chromeShown)
            }
        }
        .onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { insets in
            safeTop = insets.top
            safeBottom = insets.bottom
        }
        // Only on black: as in Apple Photos the status bar stays through
        // the flights.
        .statusBarHidden(immersive)
        .animation(animation(AppMotion.fast), value: immersive)
        .animation(animation(AppMotion.fast), value: infoShown)
        .task(id: currentID) {
            await loadDetails()
            await prepareInfo()
        }
        .onChange(of: currentID) { _, id in
            if let id { onCurrentChange(id) }
            keepImagesNearCurrent()
            // The new photo starts unzoomed; the old page drops its zoom.
            zoomed = false
        }
        .confirmationDialog(
            "Foto löschen?",
            isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }),
            titleVisibility: .visible,
            presenting: deleteTarget
        ) { item in
            Button("Löschen", role: .destructive) { delete(item) }
            Button("Abbrechen", role: .cancel) {}
        } message: { _ in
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

    /// The info panel in its two forms: the sliding layer (on its way in
    /// or out, following a swipe) and the scrolling page (at rest).
    ///
    /// Both stay built while the viewer rests on a photo, hidden; switching
    /// between them and the plain photo only changes their visibility.
    /// Building the panel takes 40-60 ms on an iPhone 14 Pro (text
    /// layout); done on demand it froze the start of every swipe up and
    /// every switch between layer and page.
    @ViewBuilder
    private func infoLayer(_ item: PhotoStackItem, layout: PhotoViewerLayout) -> some View {
        let needed = infoInvolved || infoSettled
        if let panelItem = needed ? item : stack.items.first(where: { $0.id == preparedInfoID }) {
            ZStack(alignment: .top) {
                PhotoInfoPage(
                    spacerHeight: layout.infoPanelTop,
                    panelMinHeight: layout.panelHeight,
                    bottomInset: toolbarClearance,
                    position: $infoScrollPosition,
                    panel: { infoPanel(panelItem, accessible: infoSettled) },
                    onScroll: { if infoSettled { infoScroll = $0 } },
                    onClose: { velocity in closeInfo(velocity: velocity, layout: layout) }
                )
                .opacity(infoSettled ? 1 : 0)
                .allowsHitTesting(infoSettled)
                .accessibilityHidden(!infoSettled)

                // On its way in or out: the panel laid out exactly as the
                // page lays it out (its natural height, at least the panel
                // height, room for the toolbar), so the switch moves nothing.
                // The overlay keeps the tall panel from growing the stage.
                Color.clear
                    .overlay(alignment: .top) {
                        infoPanel(panelItem, accessible: false)
                            .padding(.bottom, toolbarClearance)
                            .frame(minHeight: layout.panelHeight, alignment: .top)
                            .fixedSize(horizontal: false, vertical: true)
                            .background(AppColor.surfaceGrouped)
                            .offset(y: panelTop(layout))
                    }
                    // Attached under the photo from the first move; fades in
                    // over the first stretch so it does not pop up.
                    .opacity(!infoSettled && infoInvolved ? min(infoProgress(layout) * 4, 1) : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    /// Equatable, so a swipe (which changes the viewer's state every
    /// frame) does not evaluate the panel again. Hidden from VoiceOver
    /// while it is not on screen.
    private func infoPanel(_ item: PhotoStackItem, accessible: Bool) -> some View {
        PhotoInfoPanel(
            item: item,
            details: details[item.id],
            links: item.links.filter { !stack.isOrigin($0) }
        ) { link in
            closeRequest = CloseRequest(link: link)
        }
        .equatable()
        .accessibilityHidden(!accessible)
    }

    /// Builds the info panel of the photo on screen ahead, once the pager
    /// has rested on it for a moment: building it while paging would
    /// make the paging stutter. Cancelled when the photo changes first.
    private func prepareInfo() async {
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        preparedInfoID = currentID
    }

    /// The best picture of the photo on screen so far.
    var currentImage: UIImage? {
        guard let item = currentItem else { return nil }
        return pageImages[item.id] ?? presenter.images[item.id]
    }

    // MARK: - pager

    private func pager(_ layout: PhotoViewerLayout) -> some View {
        let currentIndex = currentItem.flatMap { stack.items.firstIndex(of: $0) } ?? 0
        return ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(stack.items.enumerated()), id: \.element.id) { index, item in
                    page(item, index: index, nearCurrent: abs(index - currentIndex) <= 1, layout: layout)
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

    private func page(_ item: PhotoStackItem, index: Int, nearCurrent: Bool, layout: PhotoViewerLayout) -> some View {
        PhotoViewerPage(
            item: item,
            placeholder: presenter.images[item.id],
            maxPixel: min(max(layout.size.width, layout.size.height) * displayScale * 2, 3072),
            fitInsets: fitInsets(layout),
            link: stack.overlayLink(for: item),
            // Only on the photo on screen: as an element of its own the link
            // of a neighbouring page would be reachable off screen.
            showsLink: showsLink && item.id == currentItem?.id,
            isCurrent: item.id == currentItem?.id,
            nearCurrent: nearCurrent,
            onLink: { closeRequest = CloseRequest(link: $0) },
            onLoaded: { image in
                pageImages[item.id] = image
                keepImagesNearCurrent()
            },
            onSourceSize: { sourceSizes[item.id] = $0 },
            // Only the photo on screen decides: a page left zoomed must not
            // lock paging for the next one.
            onZoomChange: { if item.id == currentItem?.id { zoomed = $0 } },
            onZoomedFrame: { if item.id == currentItem?.id { zoomedPhoto.frame = $0 } },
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
            },
            photoAccessibility: PhotoViewerPage.PhotoAccessibility(
                label: Text("Foto \(index + 1) von \(stack.items.count)"),
                infoActionName: infoShown ? Text("Details ausblenden") : Text("Details anzeigen"),
                onStep: step(by:),
                onToggleInfo: toggleInfo
            ) { deleteTarget = item }
        )
    }

    // MARK: - loading

    /// Drops the large pictures of photos more than one page away.
    private func keepImagesNearCurrent() {
        guard let current = currentItem, let index = stack.items.firstIndex(of: current) else { return }
        let near = Set(stack.items[max(index - 1, 0) ... min(index + 1, stack.items.count - 1)].map(\.id))
        pageImages = pageImages.filter { near.contains($0.key) }
    }

    private func loadDetails() async {
        guard let item = currentItem, details[item.id] == nil else { return }
        let path = item.photo.localPath
        let read = await Task.detached(priority: .userInitiated) {
            PhotoDetails.read(relativePath: path)
        }.value
        details[item.id] = read
    }
}
