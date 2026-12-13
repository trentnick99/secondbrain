import SwiftUI

/// A big-number status tile (Home: 2 Overdue · 4 Due · 1 Follow-up · 3/7 Done).
/// Solid = the one that means "act now" (ink on the fill); outlined = a 2.5 pt ring in the tone with
/// the number in the tone's text color. Tappable when given an action.
///
///     StatusTile(count: 2, label: "Overdue", tone: .danger, style: .solid,
///                accessibilityHint: "Shows overdue tasks") { router.open(.overdue) }
///     StatusTile(count: 3, of: 7, label: "Done", tone: .success) { … }
struct StatusTile: View {
    enum Style: Hashable { case solid, outlined }

    let count: Int
    var total: Int?
    let label: String
    var tone: FloorTone
    var style: Style
    var accessibilityHint: String?
    var action: (() -> Void)?

    @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 36
    @ScaledMetric(relativeTo: .largeTitle) private var totalSize: CGFloat = 20
    @ScaledMetric(relativeTo: .footnote) private var minHeight: CGFloat = 76

    init(count: Int, of total: Int? = nil, label: String, tone: FloorTone, style: Style = .outlined,
         accessibilityHint: String? = nil, action: (() -> Void)? = nil) {
        self.count = count
        self.total = total
        self.label = label
        self.tone = tone
        self.style = style
        self.accessibilityHint = accessibilityHint
        self.action = action
    }

    var body: some View {
        if let action {
            Button(action: action) { face }
                .buttonStyle(.floorPress)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenLabel)
                .accessibilityHint(accessibilityHint ?? "")
                .accessibilityAddTraits(.isButton)
        } else {
            face
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenLabel)
        }
    }

    private var spokenLabel: String {
        if let total { return "\(count) of \(total) \(label)" }
        return "\(count) \(label)"
    }

    private var isSolid: Bool { style == .solid }

    private var face: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(alignment: .leading, spacing: 2) {
            number
            Spacer(minLength: 0)
            Text(label)
                .font(.footnote.weight(.bold))
                .foregroundStyle(isSolid ? tone.onFill : Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 10)
        .padding(.top, 9)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
        .background(isSolid ? tone.fill : Theme.surface, in: shape)
        .overlay {
            if !isSolid { shape.strokeBorder(tone.fill, lineWidth: 2.5) }
        }
        .contentShape(shape)
    }

    private var number: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(verbatim: "\(count)")
                .font(.system(size: numberSize, weight: .heavy))
            if let total {
                Text(verbatim: "/\(total)")
                    .font(.system(size: totalSize, weight: .heavy))
            }
        }
        .monospacedDigit()
        .foregroundStyle(isSolid ? tone.onFill : tone.text)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

/// Lays tiles out four across, or 2 × 2 from the xxxLarge text size up.
///
///     StatusTileGrid {
///         StatusTile(count: 2, label: "Overdue", tone: .danger, style: .solid) { … }
///         StatusTile(count: 4, label: "Due", tone: .warning) { … }
///         StatusTile(count: 1, label: "Follow-up", tone: .info) { … }
///         StatusTile(count: 3, of: 7, label: "Done", tone: .success) { … }
///     }
struct StatusTileGrid<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize >= .xxxLarge ? 2 : 4)
        LazyVGrid(columns: columns, spacing: 8) { content }
    }
}

#Preview("Status tiles") {
    FloorPreviewPair {
        StatusTileGrid {
            StatusTile(count: 2, label: "Overdue", tone: .danger, style: .solid) { }
            StatusTile(count: 4, label: "Due", tone: .warning) { }
            StatusTile(count: 1, label: "Follow-up", tone: .info) { }
            StatusTile(count: 3, of: 7, label: "Done", tone: .success) { }
        }
    }
}
