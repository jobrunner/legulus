import SwiftUI
import UIKit

/// The photo with its info panel as one page that scrolls as a whole,
/// as in Apple Photos: the panel does not scroll by itself, the photo
/// moves up and out of sight as the page scrolls, so the panel can grow
/// without getting cramped.
///
/// Starts exactly where the swipe-up transition ends (photo fitted above
/// the panel, panel top at the same height), so the switch from the
/// transition to this page is invisible. Pulling down past the top, or a
/// tap on the photo, closes the info again.
struct PhotoInfoPage<Panel: View>: View {
    let image: UIImage?
    /// The photo's rect in the area above the panel.
    let photoRect: CGRect
    /// Height of the area above the panel.
    let regionHeight: CGFloat
    /// Height the panel fills at least (down to the bottom of the screen).
    let panelMinHeight: CGFloat
    @ViewBuilder let panel: Panel
    let onClose: () -> Void

    /// Pull past the top that closes on release.
    private static var closeDistance: CGFloat {
        60
    }

    @State private var pull: CGFloat = 0

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: 0) {
                ZStack {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(width: photoRect.width, height: photoRect.height)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: regionHeight)
                .contentShape(Rectangle())
                .onTapGesture(perform: onClose)
                .accessibilityHidden(true)

                panel
                    .frame(minHeight: panelMinHeight, alignment: .top)
                    .background(AppColor.surfaceGrouped)
                    .clipShape(UnevenRoundedRectangle(
                        topLeadingRadius: AppRadius.xl,
                        topTrailingRadius: AppRadius.xl
                    ))
            }
        }
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top
        } action: { _, offset in
            pull = offset
        }
        .onScrollPhaseChange { old, _ in
            if old == .interacting, pull < -Self.closeDistance { onClose() }
        }
        .accessibilityAddTraits(.isModal)
    }
}
