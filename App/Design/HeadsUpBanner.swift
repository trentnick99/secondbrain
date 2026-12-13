import SwiftUI

/// A solid amber "Heads up" banner with ink text (Planner). Each row is a 44 pt line; rows with an
/// action are buttons with a chevron; goal warnings carry a GOAL tag.
///
///     HeadsUpBanner(rows: [
///         .init("Stocking 2 TL: 0 of 1 working", isGoal: true),
///         .init("Pull is behind · Dana", id: "headsUpBehind-Dana") { scrollTo(dana) },
///     ])
struct HeadsUpBanner: View {
    struct Row: Identifiable {
        /// Also the row's accessibility identifier.
        let id: String
        let text: String
        var isGoal: Bool
        var action: (() -> Void)?

        init(_ text: String, id: String? = nil, isGoal: Bool = false, action: (() -> Void)? = nil) {
            self.text = text
            self.id = id ?? text
            self.isGoal = isGoal
            self.action = action
        }
    }

    var title: String = "Heads up"
    let rows: [Row]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ForEach(rows) { row in rowView(row) }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Theme.ink)
        .background(Theme.warningFill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var header: some View {
        HStack(spacing: 7) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(title.uppercased()).tracking(0.7)
            Spacer(minLength: 8)
            Text(verbatim: "\(rows.count)")
                .monospacedDigit()
                .foregroundStyle(Theme.warningFill)
                .padding(.horizontal, 8)
                .frame(minWidth: 26, minHeight: 22)
                .background(Theme.ink, in: Capsule())
        }
        .font(.footnote.weight(.heavy))
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(rows.count)")
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func rowView(_ row: Row) -> some View {
        if let action = row.action {
            Button(action: action) { rowContent(row) }
                .buttonStyle(.floorPress)
                .accessibilityIdentifier(row.id)
        } else {
            rowContent(row)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(row.id)
        }
    }

    private func rowContent(_ row: Row) -> some View {
        HStack(spacing: 10) {
            Text(row.text)
                .font(.headline)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if row.isGoal {
                Text("GOAL")
                    .font(.caption.weight(.heavy))
                    .tracking(0.4)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.ink, lineWidth: 1.5))
                    .accessibilityLabel("Goal")
            }
            if row.action != nil {
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.bold))
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.ink.opacity(0.16)).frame(height: 1.5)
        }
        .contentShape(Rectangle())
    }
}

#Preview("Heads up") {
    FloorPreviewPair {
        HeadsUpBanner(rows: [
            .init("Stocking 2 TL: 0 of 1 working", isGoal: true),
            .init("Pull is behind · Dana") { },
        ])
    }
}
