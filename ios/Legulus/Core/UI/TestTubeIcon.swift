import SwiftUI

/// A single test tube, a little filled: stands for a sample, e.g. on the
/// photo viewer's button that leads to the photo's sample. SF Symbols
/// only has the pair (`testtube.2`).
///
/// Drawn in the foreground style; size it with `.frame`, the drawing
/// keeps its proportions. Decorative: the button around it carries the
/// label.
struct TestTubeIcon: View {
    /// How far up the tube is filled, 0 … 1.
    var fillLevel: CGFloat = 0.3

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let line = max(side * 0.09, 1)
            let width = side * 0.36
            let tube = CGRect(
                x: (size.width - width) / 2,
                y: (size.height - side) / 2 + side * 0.12,
                width: width,
                height: side * 0.82
            )
            let radius = width / 2

            // Open at the top, round at the bottom.
            var body = Path()
            body.move(to: CGPoint(x: tube.minX, y: tube.minY))
            body.addLine(to: CGPoint(x: tube.minX, y: tube.maxY - radius))
            body.addArc(
                center: CGPoint(x: tube.midX, y: tube.maxY - radius),
                radius: radius,
                startAngle: .degrees(180),
                endAngle: .degrees(0),
                clockwise: true
            )
            body.addLine(to: CGPoint(x: tube.maxX, y: tube.minY))

            // The filling, inside the walls.
            var inside = body
            inside.closeSubpath()
            let level = tube.height * min(max(fillLevel, 0), 1)
            context.drawLayer { layer in
                layer.clip(to: inside)
                layer.fill(
                    Path(CGRect(x: tube.minX, y: tube.maxY - level, width: tube.width, height: level)),
                    with: .foreground
                )
            }

            context.stroke(body, with: .foreground, style: StrokeStyle(lineWidth: line, lineCap: .round))

            // The rim, a little wider than the tube.
            var rim = Path()
            rim.move(to: CGPoint(x: tube.minX - line, y: tube.minY))
            rim.addLine(to: CGPoint(x: tube.maxX + line, y: tube.minY))
            context.stroke(rim, with: .foreground, style: StrokeStyle(lineWidth: line, lineCap: .round))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

#Preview("Default") {
    HStack(spacing: AppSpacing.lg) {
        TestTubeIcon().frame(width: 22, height: 22)
        TestTubeIcon().frame(width: 44, height: 44)
        TestTubeIcon(fillLevel: 0.7).frame(width: 64, height: 64)
    }
    .padding()
}

#Preview("Auf Foto, dunkel") {
    TestTubeIcon()
        .frame(width: 22, height: 22)
        .foregroundStyle(AppColor.photoOverlaySymbol)
        .padding(AppSpacing.md)
        .background(AppColor.photoOverlayScrim, in: Circle())
        .padding()
        .background(AppColor.surfaceSecondary)
        .preferredColorScheme(.dark)
}
