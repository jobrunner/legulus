import SwiftUI

/// The info panel as a page that scrolls as a whole, as in Apple Photos:
/// the panel does not scroll by itself. The photo is not part of the
/// page; the viewer draws it behind, pinned to the screen edges, and
/// fits it to the panel's top edge (`onScroll` reports the offset):
/// cropped top and bottom as the panel rises, then moving up and out.
///
/// Starts exactly where the swipe-up transition ends (panel top at the
/// same height), so the switch is invisible. Pulling down past the top,
/// or a tap above the panel (on the photo), closes the info.
struct PhotoInfoPage<Panel: View>: View {
    /// Room above the panel at rest; clear, the photo shows through.
    let spacerHeight: CGFloat
    /// Height the panel fills at least (down to the bottom of the screen).
    let panelMinHeight: CGFloat
    /// Room below the panel's content for the toolbar floating over it.
    let bottomInset: CGFloat
    @ViewBuilder let panel: Panel
    /// Scroll offset, positive = panel moved up.
    let onScroll: (CGFloat) -> Void
    let onClose: () -> Void

    /// Pull past the top that closes on release.
    private static var closeDistance: CGFloat {
        60
    }

    @State private var offset: CGFloat = 0

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: 0) {
                Color.clear
                    .frame(height: spacerHeight)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onClose)
                    .accessibilityHidden(true)

                // Square top edge: it meets the photo's lower edge flush.
                panel
                    .padding(.bottom, bottomInset)
                    .frame(minHeight: panelMinHeight, alignment: .top)
                    .background(AppColor.surfaceGrouped)
            }
        }
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top
        } action: { _, newOffset in
            offset = newOffset
            onScroll(newOffset)
        }
        .onScrollPhaseChange { old, _ in
            if old == .interacting, offset < -Self.closeDistance { onClose() }
        }
        .accessibilityAddTraits(.isModal)
    }
}
