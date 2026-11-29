import SwiftUI

/// The photo viewer's bars, laid out in the safe area over the
/// full-screen stage: back button and capture date at the top; the
/// link chip, the filmstrip and the toolbar (share, favourite, info,
/// delete) at the bottom.
///
/// Share and favourite are placeholders for now (disabled): sharing and
/// storing a favourite come with requirements of their own.
struct PhotoViewerChrome: View {
    let items: [PhotoStackItem]
    @Binding var currentID: String?
    let takenAt: Date?
    /// The date is hidden while the info panel shows it.
    let showsTitle: Bool
    /// Chip, filmstrip and toolbar; hidden while the info panel is up.
    let showsBottom: Bool
    /// The chip's link; nil hides the chip.
    let link: PhotoContextLink?
    let infoShown: Bool
    /// Closes the viewer; with a link the entry screen opens it.
    let onClose: (PhotoContextLink?) -> Void
    let onToggleInfo: () -> Void
    let onDelete: () -> Void

    /// Back button and toolbar buttons: a little larger than the minimum
    /// tap target, like the system's floating bar buttons.
    @ScaledMetric(relativeTo: .title3) private var barButtonSize: CGFloat = 48

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Spacer()
            if showsBottom {
                bottomBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    // MARK: - top

    private var topBar: some View {
        ZStack {
            if showsTitle, let takenAt {
                title(takenAt)
                    .padding(.horizontal, barButtonSize + AppSpacing.lg)
            }
            HStack {
                Button {
                    onClose(nil)
                } label: {
                    Image(systemName: "chevron.backward")
                        .font(AppFont.barIcon)
                        .frame(minWidth: barButtonSize, minHeight: barButtonSize)
                        .background(.regularMaterial, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Zurück")
                Spacer()
            }
        }
        .padding(.horizontal, AppSpacing.lg)
        .foregroundStyle(AppColor.textPrimary)
    }

    private func title(_ date: Date) -> some View {
        VStack(spacing: 0) {
            Text(date.formatted(.dateTime.day().month(.wide).year()))
                .font(AppFont.bodyEmphasized)
            Text(date.formatted(.dateTime.hour().minute()))
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: - bottom

    private var bottomBar: some View {
        VStack(spacing: AppSpacing.sm) {
            if let link {
                PhotoContextChip(link: link) { onClose(link) }
            }
            PhotoFilmstrip(items: items, currentID: $currentID)
            toolbar
        }
        .padding(.top, AppSpacing.sm)
        .background(.bar)
    }

    /// Grouped as in Apple Photos: share on its own, favourite and info
    /// together, delete on its own; each as tall as the back button.
    private var toolbar: some View {
        HStack {
            toolButton("square.and.arrow.up", label: "Teilen", action: {})
                .disabled(true)
                .background(.regularMaterial, in: Capsule())
            Spacer()
            HStack(spacing: 0) {
                toolButton("heart", label: "Favorit", action: {})
                    .disabled(true)
                toolButton(infoShown ? "info.circle.fill" : "info.circle", label: "Details", action: onToggleInfo)
                    .accessibilityValue(infoShown ? Text("eingeblendet") : Text("ausgeblendet"))
            }
            .padding(.horizontal, AppSpacing.xs)
            .background(.regularMaterial, in: Capsule())
            Spacer()
            toolButton("trash", label: "Löschen", action: onDelete)
                .background(.regularMaterial, in: Capsule())
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.bottom, AppSpacing.xs)
    }

    private func toolButton(
        _ systemImage: String,
        label: LocalizedStringKey,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(AppFont.barIcon)
                .frame(minWidth: barButtonSize, minHeight: barButtonSize)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(label))
    }
}
