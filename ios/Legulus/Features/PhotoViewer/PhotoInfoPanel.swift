import SwiftUI

/// The part below the photo that a swipe up reveals: when it was taken,
/// where it belongs (sample, fieldtrip), and what the file says about
/// the camera, the position and itself.
///
/// Does not scroll by itself: the viewer scrolls photo and panel as one
/// page, so the panel can grow without getting cramped.
///
/// The rows for sample and fieldtrip lead there (`onOpenLink`; the
/// viewer closes and the entry screen pushes the target). Together with
/// the chip on the photo this is one of the two ways to the owner that
/// are being tried out side by side.
struct PhotoInfoPanel: View {
    let item: PhotoStackItem
    /// Nil while still being read from the file.
    let details: PhotoDetails?
    /// The rows to the photo's owners; without the one the viewer was
    /// opened from (`PhotoStack.isOrigin`), which would only close it.
    let links: [PhotoContextLink]
    var onOpenLink: (PhotoContextLink) -> Void = { _ in }

    private var takenAt: Date {
        details?.capturedAt ?? item.photo.createdAt
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            header
            if !links.isEmpty {
                AppCard { linkRows }
            }
            if let details {
                if !cameraValues(details).isEmpty || details.cameraModel != nil {
                    AppCard { camera(details) }
                }
                if let coordinate = details.coordinate {
                    AppCard { position(coordinate) }
                }
                AppCard { file(details) }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(AppSpacing.lg)
        // Clear of the home indicator: the panel lies in the viewer's
        // full-screen stage.
        .padding(.bottom, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.surfaceGrouped)
    }

    // MARK: - sections

    private var header: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xxs) {
            Text(takenAt.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
                .font(AppFont.headline)
                .foregroundStyle(AppColor.textPrimary)
            Text(takenAt.formatted(.dateTime.hour().minute()))
                .font(AppFont.subhead)
                .foregroundStyle(AppColor.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var linkRows: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            ForEach(Array(links.enumerated()), id: \.element) { index, link in
                if index > 0 { Divider() }
                PhotoContextLinkRow(link: link) { onOpenLink(link) }
            }
        }
    }

    private func camera(_ details: PhotoDetails) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(title: "Aufnahme")
            if let model = details.cameraModel {
                Text(model)
                    .font(AppFont.body)
                    .foregroundStyle(AppColor.textPrimary)
            }
            if let lens = details.lensModel {
                Text(lens)
                    .font(AppFont.footnote)
                    .foregroundStyle(AppColor.textSecondary)
            }
            let values = cameraValues(details)
            if !values.isEmpty {
                ValuePairGrid(values)
            }
        }
    }

    private func position(_ coordinate: PhotoCoordinate) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(title: "Position laut Foto")
            ValuePairGrid(positionValues(coordinate))
        }
    }

    private func file(_ details: PhotoDetails) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(title: "Datei")
            ValuePairGrid(fileValues(details))
            SyncStatusBadge(status: item.photo.syncStatus, compact: false)
        }
    }

    // MARK: - values

    private func cameraValues(_ details: PhotoDetails) -> [LabeledValue] {
        var values: [LabeledValue] = []
        if let focal = details.focalLength {
            let text = Measurement(value: focal, unit: UnitLength.millimeters)
                .formatted(Self.measurement(fractionDigits: 0 ... 1))
            values.append(pair("focal", String(localized: "Brennweite"), text))
        }
        if let aperture = details.fNumber {
            let number = aperture.formatted(.number.precision(.fractionLength(0 ... 1)))
            values.append(LabeledValue(
                id: "aperture",
                label: String(localized: "Blende"),
                value: "ƒ/\(number)",
                spoken: String(localized: "Blende \(number)")
            ))
        }
        if let exposure = details.exposureTime, exposure > 0 {
            values.append(pair("exposure", String(localized: "Belichtung"), Self.exposureText(exposure)))
        }
        if let iso = details.iso {
            values.append(pair("iso", "ISO", iso.formatted()))
        }
        return values
    }

    private func positionValues(_ coordinate: PhotoCoordinate) -> [LabeledValue] {
        let decimals = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(6))
        var values = [
            pair("lat", String(localized: "Breite"), coordinate.latitude.formatted(decimals)),
            pair("lon", String(localized: "Länge"), coordinate.longitude.formatted(decimals))
        ]
        if let altitude = coordinate.altitude {
            let text = Measurement(value: altitude, unit: UnitLength.meters)
                .formatted(Self.measurement(fractionDigits: 0 ... 0))
            values.append(pair("alt", String(localized: "Höhe"), text))
        }
        return values
    }

    private func fileValues(_ details: PhotoDetails) -> [LabeledValue] {
        var values: [LabeledValue] = []
        if let width = details.pixelWidth, let height = details.pixelHeight {
            values.append(LabeledValue(
                id: "pixels",
                label: String(localized: "Pixel"),
                value: "\(width.formatted()) × \(height.formatted())",
                spoken: String(localized: "\(width) mal \(height) Pixel")
            ))
            let megapixels = (Double(width * height) / 1_000_000).formatted(.number.precision(.fractionLength(0 ... 1)))
            values.append(pair("mp", String(localized: "Auflösung"), String(localized: "\(megapixels) MP")))
        }
        if let size = details.fileSize {
            values.append(pair("size", String(localized: "Größe"), size.formatted(.byteCount(style: .file))))
        }
        return values
    }

    private func pair(_ id: String, _ label: String, _ value: String) -> LabeledValue {
        LabeledValue(id: id, label: label, value: value, spoken: "\(label) \(value)")
    }

    /// A length as given (mm stays mm), abbreviated unit.
    private static func measurement(
        fractionDigits: ClosedRange<Int>
    ) -> Measurement<UnitLength>.FormatStyle {
        .measurement(
            width: .abbreviated,
            usage: .asProvided,
            numberFormatStyle: .number.precision(.fractionLength(fractionDigits))
        )
    }

    /// „1/250 s“ below a second, „2 s“ above.

    /// The exposure as the file gives it: a true fraction of a second as
    /// „1/250 s“ (the reciprocal within 2 % of a whole number from 2 up),
    /// anything else as a decimal in the device locale („0,8 s“, „2 s“).
    /// Rounding every short time to 1/n turned 0.8 s into „1/1 s“.
    static func exposureText(_ seconds: Double, locale: Locale = .current) -> String {
        let reciprocal = 1 / seconds
        let whole = reciprocal.rounded()
        if seconds < 1, whole >= 2, abs(reciprocal - whole) <= whole * 0.02 {
            return "1/\(Int(whole)) s"
        }
        return "\(seconds.formatted(.number.precision(.fractionLength(0 ... 2)).locale(locale))) s"
    }
}

/// A row that leads to a photo's sample or fieldtrip.
struct PhotoContextLinkRow: View {
    let link: PhotoContextLink
    let action: () -> Void

    private let minTapTarget: CGFloat = 44

    var body: some View {
        Button(action: action) {
            HStack(spacing: AppSpacing.md) {
                Image(systemName: PhotoContextLinkStyle.systemImage(for: link))
                    .foregroundStyle(AppColor.brandPrimaryText)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: AppSpacing.xxs) {
                    Text(PhotoContextLinkStyle.kind(for: link))
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                    Text(PhotoContextLinkStyle.name(for: link))
                        .font(AppFont.body)
                        .foregroundStyle(AppColor.textPrimary)
                }
                Spacer(minLength: AppSpacing.sm)
                Image(systemName: "chevron.right")
                    .font(AppFont.footnote)
                    .foregroundStyle(AppColor.textTertiary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// Where a `PhotoContextLink` leads.
struct PhotoContextLinkDestination: View {
    let link: PhotoContextLink

    var body: some View {
        switch link {
        case let .sample(id, _):
            SampleEditorView(sampleID: id)
        case let .fieldtrip(id, _):
            FieldtripDetailView(fieldtripID: id)
        }
    }
}

/// Symbol and texts of a `PhotoContextLink`, shared by the chip on the
/// photo and the rows in the info panel.
enum PhotoContextLinkStyle {
    static func systemImage(for link: PhotoContextLink) -> String {
        switch link {
        case .sample: "testtube.2"
        case .fieldtrip: "calendar.badge.clock"
        }
    }

    static func kind(for link: PhotoContextLink) -> LocalizedStringKey {
        switch link {
        case .sample: "Probe"
        case .fieldtrip: "Exkursion"
        }
    }

    static func name(for link: PhotoContextLink) -> String {
        switch link {
        case let .sample(_, code): code
        case let .fieldtrip(_, title): title
        }
    }
}

/// Equal when it shows the same: the link action does not count, so the
/// viewer can skip the panel while only its own state changes.
extension PhotoInfoPanel: Equatable {
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.item == rhs.item && lhs.details == rhs.details && lhs.links == rhs.links
    }
}
