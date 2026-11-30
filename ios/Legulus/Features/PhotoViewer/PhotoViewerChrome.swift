import SwiftUI

/// The photo viewer's bars, laid out in the safe area over the
/// full-screen stage: back button and capture date at the top; the
/// filmstrip and the toolbar at the bottom. (The link to the photo's
/// owner sits on the photo itself, `PhotoContextLinkButton`.)
///
/// The toolbar is a row of floating pills as in Apple Photos: share and
/// delete as round buttons at the edges, favourite and info together in
/// a capsule in the middle. It stays on screen with the info panel; the
/// info button then shows as selected.
///
/// Share and favourite are placeholders for now (disabled): sharing and
/// storing a favourite come with requirements of their own.
struct PhotoViewerChrome: View {
    let items: [PhotoStackItem]
    @Binding var currentID: String?
    let takenAt: Date?
    /// The date is hidden while the info panel shows it.
    let showsTitle: Bool
    /// The filmstrip; hidden while the info panel is up (the toolbar
    /// stays).
    let showsStrip: Bool
    let infoShown: Bool
    /// Closes the viewer; with a link the entry screen opens it.
    let onClose: (PhotoContextLink?) -> Void
    let onToggleInfo: () -> Void
    let onDelete: () -> Void

    /// Back button and toolbar buttons: a little larger than the minimum
    /// tap target, like the system's floating bar buttons.
    @ScaledMetric(relativeTo: .title3) private var barButtonSize = PhotoViewerMetrics.backButton
    /// Height of the toolbar pills, and width of the round ones.
    @ScaledMetric(relativeTo: .title2) private var toolbarButtonSize = PhotoViewerMetrics.toolbarHeight
    /// Width of one symbol inside the middle pill.
    @ScaledMetric(relativeTo: .title2) private var pillSlotWidth = PhotoViewerMetrics.pillSlotWidth
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func stripAnimation(_ base: Animation) -> Animation? {
        AppMotion.respecting(base, reduceMotion: reduceMotion)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Spacer()
            bottomBar
        }
    }

    // MARK: - top

    private var topBar: some View {
        ZStack {
            // At accessibility text sizes the date no longer fits between
            // the back button and the edge (it broke character by
            // character into the photo); it stays in the info panel.
            if showsTitle, !dynamicTypeSize.isAccessibilitySize, let takenAt {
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
            Text(date.formatted(date: .numeric, time: .omitted))
                .font(AppFont.bodyEmphasized)
            Text(date.formatted(.dateTime.hour().minute()))
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("photoViewerTitle")
    }

    // MARK: - bottom

    private var bottomBar: some View {
        VStack(spacing: PhotoViewerMetrics.stripToToolbar) {
            if showsStrip {
                // Leaves quickly when the info starts to move, comes back
                // alongside the info closing.
                PhotoFilmstrip(items: items, currentID: $currentID)
                    .transition(.asymmetric(
                        insertion: .opacity.animation(stripAnimation(AppMotion.slow)),
                        removal: .opacity.animation(stripAnimation(AppMotion.fast))
                    ))
            }
            toolbar
        }
        .padding(.top, AppSpacing.sm)
        // No bar behind the pills: a fade keeps them readable over the
        // info panel scrolling underneath.
        .background(alignment: .bottom) {
            LinearGradient(
                colors: [AppColor.surface.opacity(0), AppColor.surface.opacity(0.9)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        }
    }

    /// Share | favourite + info | delete.
    ///
    /// With large text the scaled widths would push the outer buttons off
    /// a narrow screen; then the widths give way to fit
    /// (`PhotoViewerGeometry.fittingScale`) while the heights keep
    /// growing, so the tap targets stay large. A long press shows a
    /// button large (Large Content Viewer), as in the system's bars.
    private var toolbar: some View {
        GeometryReader { geo in
            let spacing = 2 * AppSpacing.xl + 2 * AppSpacing.md
            let buttons = 2 * toolbarButtonSize + 2 * pillSlotWidth
            toolbarRow(widthScale: PhotoViewerGeometry.fittingScale(
                content: buttons,
                available: geo.size.width - spacing
            ))
        }
        .frame(height: toolbarButtonSize)
    }

    private func toolbarRow(widthScale: CGFloat) -> some View {
        HStack(spacing: 0) {
            toolButton("square.and.arrow.up", label: "Teilen", width: toolbarButtonSize * widthScale, action: {})
                .disabled(true)
                .pillStyle(contrast: contrast)
            Spacer(minLength: AppSpacing.md)
            HStack(spacing: 0) {
                toolButton("heart", label: "Favorit", width: pillSlotWidth * widthScale, action: {})
                    .disabled(true)
                Button(action: onToggleInfo) {
                    Image(systemName: infoShown ? "info.circle.fill" : "info.circle")
                        .contentTransition(.symbolEffect(.replace))
                        .font(AppFont.barIcon)
                        .frame(width: pillSlotWidth * widthScale, height: toolbarButtonSize)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("Details"))
                .accessibilityAddTraits(infoShown ? .isSelected : [])
                .accessibilityShowsLargeContentViewer {
                    Image(systemName: infoShown ? "info.circle.fill" : "info.circle")
                        .accessibilityHidden(true)
                    Text("Details")
                }
            }
            .pillStyle(contrast: contrast)
            Spacer(minLength: AppSpacing.md)
            toolButton("trash", label: "Löschen", width: toolbarButtonSize * widthScale, action: onDelete)
                .pillStyle(contrast: contrast)
        }
        .foregroundStyle(AppColor.textPrimary)
        .padding(.horizontal, AppSpacing.xl)
    }

    private func toolButton(
        _ systemImage: String,
        label: LocalizedStringKey,
        width: CGFloat,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(AppFont.barIcon)
                .frame(width: width, height: toolbarButtonSize)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(label))
        .accessibilityShowsLargeContentViewer {
            Image(systemName: systemImage)
                .accessibilityHidden(true)
            Text(label)
        }
    }
}

private extension View {
    /// A floating toolbar pill: light grey capsule with a fine light edge
    /// and a wide, faint shadow; a firmer outline with Increase Contrast.
    func pillStyle(contrast: ColorSchemeContrast) -> some View {
        background(AppColor.surfaceSecondary, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(contrast == .increased ? AppColor.outlineSubtle : AppColor.surface.opacity(0.7))
            }
            .appShadow(.floating)
    }
}

/// Sizes of the viewer's bars (at default text size; they scale with
/// Dynamic Type where used).
enum PhotoViewerMetrics {
    static let backButton: CGFloat = 48
    static let toolbarHeight: CGFloat = 58
    static let pillSlotWidth: CGFloat = 66
    static let filmstripHeight: CGFloat = 40
    static let stripToToolbar = AppSpacing.md
    /// Gap between the photo and the bars above and below it.
    static let photoToBars = AppSpacing.sm
}
