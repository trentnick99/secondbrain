import SwiftUI

/// The Floor Ready card: `Theme.surface`, 22 pt corners, a faint hairline, a soft shadow in Concrete,
/// and an optional urgency edge on the leading side (clipped to the card).
///
///     FloorCard { … }
///     FloorCard(edge: .safety, padding: 12) { … }
///     someRow.floorCard(edge: Urgency.of(task))
struct FloorCard<Content: View>: View {
    var edge: Urgency
    var padding: CGFloat
    var cornerRadius: CGFloat
    @ViewBuilder var content: Content

    init(edge: Urgency = .none, padding: CGFloat = 14, cornerRadius: CGFloat = Theme.cornerRadius,
         @ViewBuilder content: () -> Content) {
        self.edge = edge
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .padding(padding)
            .padding(.leading, edge.edgeWidth)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface)
            .urgencyEdge(edge)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.stroke, lineWidth: 1))
            .shadow(color: Theme.cardShadow, radius: 1, y: 1)
    }
}

extension View {
    /// Wraps the view in a `FloorCard`.
    func floorCard(edge: Urgency = .none, padding: CGFloat = 14) -> some View {
        FloorCard(edge: edge, padding: padding) { self }
    }
}

/// A section heading: 22 pt heavy title, an optional count badge, and optional trailing content
/// (an "Edit" link or a quiet "Next up first").
///
///     FloorSectionHeader("Overdue", count: 2, countTone: .danger)
///     FloorSectionHeader("Top 3") { Button("Edit") { … }.foregroundStyle(Theme.accent) }
struct FloorSectionHeader<Trailing: View>: View {
    let title: String
    var count: Int?
    var countTone: FloorTone
    @ViewBuilder var trailing: Trailing

    init(_ title: String, count: Int? = nil, countTone: FloorTone = .neutral, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.count = count
        self.countTone = countTone
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Text(title)
                    .font(.title2.weight(.heavy))
                    .foregroundStyle(Theme.textPrimary)
                if let count { CountBadge(count, tone: countTone) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.horizontal, 2)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }
}

extension FloorSectionHeader where Trailing == EmptyView {
    init(_ title: String, count: Int? = nil, countTone: FloorTone = .neutral) {
        self.init(title, count: count, countTone: countTone) { EmptyView() }
    }
}

#Preview("Card and header") {
    FloorPreviewPair {
        VStack(spacing: 0) {
            FloorSectionHeader("Overdue", count: 2, countTone: .danger)
            FloorCard(edge: .overdue) { Text("Check the bale room").font(.headline) }
            FloorSectionHeader("Today", count: 4) { Text("Next up first") }
            FloorCard { Text("Zone the front end").font(.headline) }
        }
    }
}
