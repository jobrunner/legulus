import SwiftUI
import UIKit

/// Shows the photos of a `PhotoStack` one at a time, the way Apple
/// Photos does: black backdrop, swipe sideways to page (no wrap-around),
/// pinch or double-tap to zoom, tap to hide the bars, swipe down to
/// close, swipe up to reveal the info panel below the photo.
///
/// Lies over the entry screen (`photoViewer(_:onCurrentChange:)`) and
/// animates itself: on open the thumbnail's picture flies from its frame
/// to full screen, on close the photo on screen flies back into its
/// thumbnail. Swiping down moves and shrinks the photo with the finger
/// while the backdrop fades and the list shows through.
struct PhotoViewerScreen: View {
    let stack: PhotoStack
    let presenter: PhotoViewerPresenter
    /// Appearance of the screen underneath: the info panel follows it,
    /// the rest of the viewer is dark.
    let panelColorScheme: ColorScheme
    var onCurrentChange: (String) -> Void
    /// Ends the presentation; with a link the caller opens it afterwards.
    var onClose: (PhotoContextLink?) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    @State private var currentID: String?
    /// The pager and the bars are up; false during the flights.
    @State private var isOpen = false
    @State private var chromeHidden = false
    @State private var infoShown = false
    @State private var zoomed = false
    /// Finger travel of the running vertical swipe, negative height = up.
    @State private var drag: CGSize = .zero
    @State private var backdropOpacity: Double = 0
    @State private var flight: Flight?
    @State private var details: [String: PhotoDetails] = [:]
    /// Large pictures the pages have decoded, for the flight back.
    @State private var pageImages: [String: UIImage] = [:]

    /// A picture moving between thumbnail and full screen.
    private struct Flight {
        let image: UIImage
        var rect: CGRect
        var opacity: Double = 1
    }

    /// Swipe distances and speeds that complete a gesture on release.
    private enum Threshold {
        static let openInfo: CGFloat = 60
        static let closeInfo: CGFloat = 60
        static let dismiss: CGFloat = 120
        static let velocity: CGFloat = 600
    }

    init(
        stack: PhotoStack,
        startPhotoID: String,
        presenter: PhotoViewerPresenter,
        panelColorScheme: ColorScheme,
        onCurrentChange: @escaping (String) -> Void,
        onClose: @escaping (PhotoContextLink?) -> Void
    ) {
        self.stack = stack
        self.presenter = presenter
        self.panelColorScheme = panelColorScheme
        self.onCurrentChange = onCurrentChange
        self.onClose = onClose
        let start = stack.items.isEmpty ? nil : stack.items[stack.index(of: startPhotoID)].id
        _currentID = State(initialValue: start)
    }

    /// A swipe down is under way: the bars make room, as in Apple Photos.
    private var swipingAway: Bool {
        !infoShown && drag.height > 0
    }

    private var currentItem: PhotoStackItem? {
        stack.items.first { $0.id == currentID } ?? stack.items.first
    }

    var body: some View {
        ZStack {
            GeometryReader { geo in
                stage(PhotoViewerLayout(frame: geo.frame(in: .global)))
            }
            .ignoresSafeArea()

            if isOpen, !chromeHidden, !swipingAway, let item = currentItem {
                PhotoViewerChrome(
                    item: item,
                    takenAt: details[item.id]?.capturedAt ?? item.photo.createdAt,
                    showsTitle: !infoShown,
                    link: infoShown || drag != .zero ? nil : stack.overlayLink(for: item),
                    onClose: { close(opening: $0) }
                )
                .transition(.opacity)
            }
        }
        .statusBarHidden(chromeHidden || !isOpen)
        .preferredColorScheme(.dark)
        .animation(animation(AppMotion.fast), value: chromeHidden)
        .task(id: currentID) { await loadDetails() }
        .onChange(of: currentID) { _, id in
            if let id { onCurrentChange(id) }
        }
        .accessibilityAction(.escape) { close() }
    }

    // MARK: - stage

    /// Backdrop, pager, flight and info panel, in full-screen coordinates.
    private func stage(_ layout: PhotoViewerLayout) -> some View {
        ZStack(alignment: .top) {
            AppColor.photoViewerBackdrop
                .opacity(backdropOpacity * (1 - dismissProgress(layout)))

            pager(layout)
                .scaleEffect(dragScale(layout))
                .offset(x: dragX, y: photoOffset(layout))
                .opacity(isOpen ? 1 : 0)
                .allowsHitTesting(isOpen)

            if let flight {
                Image(uiImage: flight.image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: flight.rect.width, height: flight.rect.height)
                    .clipped()
                    .position(x: flight.rect.midX, y: flight.rect.midY)
                    .opacity(flight.opacity)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            if isOpen, let item = currentItem, infoShown || drag.height < 0 {
                PhotoInfoPanel(item: item, details: details[item.id]) { link in
                    close(opening: link, layout: layout)
                }
                .environment(\.colorScheme, panelColorScheme)
                .frame(height: layout.panelHeight)
                .clipShape(UnevenRoundedRectangle(
                    topLeadingRadius: AppRadius.xl,
                    topTrailingRadius: AppRadius.xl
                ))
                .offset(y: panelOffset(layout))
                .accessibilityAddTraits(.isModal)
            }
        }
        .onAppear { open(layout) }
        .onChange(of: closeRequest) { _, request in
            if request != nil { close(opening: request?.link, layout: layout) }
        }
    }

    // MARK: - chrome

    /// A close from outside the stage (back button, chip, escape): the
    /// stage knows the geometry and runs the flight.
    @State private var closeRequest: CloseRequest?

    private struct CloseRequest: Equatable {
        let id = UUID()
        let link: PhotoContextLink?
    }

    private func close(opening link: PhotoContextLink? = nil) {
        closeRequest = CloseRequest(link: link)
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
            onLoaded: { pageImages[item.id] = $0 },
            onZoomChange: { zoomed = $0 },
            onSingleTap: handleTap,
            onVerticalPan: { drag = $0 },
            onVerticalPanEnded: { translation, velocity in
                handlePanEnded(translation, velocity, layout: layout)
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
        .accessibilityAction(named: infoShown ? Text("Details ausblenden") : Text("Details anzeigen")) {
            withAnimation(animation(AppMotion.base)) { infoShown.toggle() }
        }
    }

    // MARK: - opening and closing

    /// The thumbnail's picture flies from its frame to full screen. Without
    /// a known thumbnail (or with Reduce Motion) the viewer just appears.
    private func open(_ layout: PhotoViewerLayout) {
        guard let item = currentItem,
              let image = presenter.images[item.id],
              let source = presenter.frames[item.id].map(layout.local),
              layout.bounds.intersects(source),
              let anim = animation(AppMotion.photoZoom)
        else {
            backdropOpacity = 1
            isOpen = true
            return
        }
        flight = Flight(image: image, rect: source)
        withAnimation(anim) {
            flight?.rect = PhotoViewerGeometry.fitted(image.size, in: layout.bounds)
            backdropOpacity = 1
        } completion: {
            isOpen = true
            flight = nil
        }
    }

    /// The photo on screen flies back into its thumbnail, from where it
    /// is right now (moved, shrunk, shifted up by the info panel). If its
    /// thumbnail is out of sight it shrinks and fades in place.
    private func close(opening link: PhotoContextLink?, layout: PhotoViewerLayout) {
        guard isOpen, let item = currentItem,
              let image = pageImages[item.id] ?? presenter.images[item.id],
              let anim = animation(AppMotion.photoZoom)
        else {
            onClose(link)
            return
        }
        let start = PhotoViewerGeometry.displayed(
            PhotoViewerGeometry.fitted(image.size, in: layout.bounds),
            scale: dragScale(layout),
            around: CGPoint(x: layout.bounds.midX, y: layout.bounds.midY),
            offset: CGSize(width: dragX, height: photoOffset(layout))
        )
        // Freeze what is on screen, then animate from there.
        backdropOpacity *= 1 - dismissProgress(layout)
        drag = .zero
        infoShown = false
        isOpen = false
        flight = Flight(image: image, rect: start)
        let target = presenter.frames[item.id]
            .map(layout.local)
            .flatMap { layout.bounds.intersects($0) ? $0 : nil }
        withAnimation(anim) {
            if let target {
                flight?.rect = target
            } else {
                flight?.rect = start.insetBy(dx: start.width * 0.2, dy: start.height * 0.2)
                flight?.opacity = 0
            }
            backdropOpacity = 0
        } completion: {
            onClose(link)
        }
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

// MARK: - gestures

extension PhotoViewerScreen {
    private func handleTap() {
        if infoShown {
            withAnimation(animation(AppMotion.base)) { infoShown = false }
        } else {
            chromeHidden.toggle()
        }
    }

    private func handlePanEnded(_ translation: CGSize, _ velocity: CGPoint, layout: PhotoViewerLayout) {
        let anim = animation(AppMotion.spring)
        if infoShown {
            withAnimation(anim) {
                if translation.height > Threshold.closeInfo || velocity.y > Threshold.velocity {
                    infoShown = false
                }
                drag = .zero
            }
            return
        }
        if translation.height > Threshold.dismiss || velocity.y > Threshold.velocity {
            close(opening: nil, layout: layout)
            return
        }
        withAnimation(anim) {
            if translation.height < -Threshold.openInfo || velocity.y < -Threshold.velocity {
                infoShown = true
            }
            drag = .zero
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
}

// MARK: - geometry

extension PhotoViewerScreen {
    private func dismissProgress(_ layout: PhotoViewerLayout) -> CGFloat {
        guard !infoShown else { return 0 }
        return PhotoViewerGeometry.dismissProgress(dragHeight: drag.height, screenHeight: layout.size.height)
    }

    /// A photo swiped down shrinks to 70 % on its way out.
    private func dragScale(_ layout: PhotoViewerLayout) -> CGFloat {
        1 - dismissProgress(layout) * 0.3
    }

    /// Sideways travel follows the finger only while swiping down.
    private var dragX: CGFloat {
        !infoShown && drag.height > 0 ? drag.width : 0
    }

    /// The photo's vertical position: shifted up while the panel is open,
    /// following the finger during a swipe. Travel past the open panel is
    /// damped.
    private func photoOffset(_ layout: PhotoViewerLayout) -> CGFloat {
        if infoShown {
            let travel = drag.height < 0 ? drag.height * 0.2 : min(drag.height, layout.photoShift)
            return -layout.photoShift + travel
        }
        return max(drag.height, -layout.photoShift)
    }

    /// The panel follows the photo: hidden below the screen when the
    /// photo is in place, fully up when the photo is shifted.
    private func panelOffset(_ layout: PhotoViewerLayout) -> CGFloat {
        let progress = min(max(-photoOffset(layout) / layout.photoShift, 0), 1)
        return layout.size.height - layout.panelHeight * progress
    }
}
