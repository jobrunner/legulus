import SwiftUI

/// The photo viewer's bars: back button and capture date at the top,
/// the link chip at the bottom. Laid out in the safe area, over the
/// full-screen stage.
struct PhotoViewerChrome: View {
    let item: PhotoStackItem
    let takenAt: Date
    /// The date is hidden while the info panel shows it.
    let showsTitle: Bool
    /// The chip's link; nil hides the chip.
    let link: PhotoContextLink?
    /// Closes the viewer; with a link the entry screen opens it.
    let onClose: (PhotoContextLink?) -> Void

    private let minTapTarget: CGFloat = 44

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                if showsTitle {
                    title
                        .padding(.horizontal, minTapTarget + AppSpacing.lg)
                }
                HStack {
                    Button {
                        onClose(nil)
                    } label: {
                        Image(systemName: "chevron.backward")
                            .font(AppFont.bodyEmphasized)
                            .frame(minWidth: minTapTarget, minHeight: minTapTarget)
                            .background(.ultraThinMaterial, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Zurück")
                    Spacer()
                }
            }
            .padding(.horizontal, AppSpacing.lg)
            .foregroundStyle(AppColor.photoViewerText)

            Spacer()

            if let link {
                PhotoContextChip(link: link) { onClose(link) }
                    .padding(.bottom, AppSpacing.lg)
                    .transition(.opacity)
            }
        }
    }

    private var title: some View {
        VStack(spacing: 0) {
            Text(takenAt.formatted(.dateTime.day().month(.wide).year()))
                .font(AppFont.bodyEmphasized)
            Text(takenAt.formatted(.dateTime.hour().minute()))
                .font(AppFont.caption)
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
