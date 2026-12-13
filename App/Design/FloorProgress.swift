import SwiftUI

/// A small ring with "done/total" in the middle (Planner person cards: "1/3").
///
///     ProgressRing(done: 1, total: 3)
///     ProgressRing(done: 2, total: 2, size: 40)
struct ProgressRing: View {
    let done: Int
    let total: Int
    var size: CGFloat = 48
    var lineWidth: CGFloat = 5

    /// Grows the ring with the text size.
    @ScaledMetric(relativeTo: .subheadline) private var scale: CGFloat = 1

    private var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, Double(done) / Double(total)))
    }

    var body: some View {
        ZStack {
            Circle()
                .inset(by: lineWidth / 2)
                .stroke(Theme.track, lineWidth: lineWidth)
            if fraction > 0 {
                Circle()
                    .inset(by: lineWidth / 2)
                    .trim(from: 0, to: fraction)
                    .stroke(Theme.successFill, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            Text(verbatim: "\(done)/\(total)")
                .font(.subheadline.weight(.heavy))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(lineWidth + 2)
        }
        .frame(width: size * scale, height: size * scale)
        .animation(.easeOut(duration: 0.25), value: fraction)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(done) of \(total) done")
    }
}

/// One segment per piece of work: green done, red behind, grey open (Planner "Working" header).
///
///     SegmentedProgressBar(done: 6, behind: 1, open: 4)
///     SegmentedProgressBar(segments: [.done, .done, .behind, .open])
struct SegmentedProgressBar: View {
    enum Segment: Hashable { case done, behind, open }

    let segments: [Segment]

    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 12

    init(segments: [Segment]) {
        self.segments = segments
    }

    init(done: Int, behind: Int, open: Int) {
        segments = Array(repeating: .done, count: max(0, done))
            + Array(repeating: .behind, count: max(0, behind))
            + Array(repeating: .open, count: max(0, open))
    }

    var body: some View {
        HStack(spacing: segments.count > 24 ? 1.5 : 3) {
            if segments.isEmpty {
                Capsule().fill(Theme.track)
            } else {
                ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                    UnevenRoundedRectangle(cornerRadii: radii(at: index), style: .continuous)
                        .fill(color(segment))
                }
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
    }

    private func radii(at index: Int) -> RectangleCornerRadii {
        let outer = height / 2, inner: CGFloat = 3
        let leading = index == 0 ? outer : inner
        let trailing = index == segments.count - 1 ? outer : inner
        return RectangleCornerRadii(topLeading: leading, bottomLeading: leading,
                                    bottomTrailing: trailing, topTrailing: trailing)
    }

    private func color(_ segment: Segment) -> Color {
        switch segment {
        case .done: return Theme.successFill
        case .behind: return Theme.dangerFill
        case .open: return Theme.track
        }
    }

    private var summary: String {
        let done = segments.filter { $0 == .done }.count
        let behind = segments.filter { $0 == .behind }.count
        var text = "\(done) of \(segments.count) done"
        if behind > 0 { text += ", \(behind) behind" }
        return text
    }
}

#Preview("Progress") {
    FloorPreviewPair {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ProgressRing(done: 0, total: 1)
                ProgressRing(done: 1, total: 3)
                ProgressRing(done: 2, total: 2)
            }
            SegmentedProgressBar(done: 6, behind: 1, open: 4)
            SegmentedProgressBar(segments: [])
        }
    }
}
