import SwiftUI

/// A 42 pt chip for one piece of someone's assignment (Planner person cards).
/// - `.done`: green wash with a green check circle.
/// - `.open`: neutral fill with an empty circle.
/// - `.behind`: solid red with ink text and a warning icon; reads "Pull · behind".
/// - `.unassigned`: dashed accent outline with a plus ("Assign work").
///
///     AssignmentChip("Process", state: .done) { toggle("Process") }
///     AssignmentChip("Pull", state: .behind) { … }
///     AssignmentChip.assignWork { showAssign = true }
struct AssignmentChip: View {
    enum Status: Hashable { case done, open, behind, unassigned }

    let title: String
    let state: Status
    var action: (() -> Void)?

    @ScaledMetric(relativeTo: .callout) private var height: CGFloat = 42
    @ScaledMetric(relativeTo: .callout) private var marker: CGFloat = 22

    init(_ title: String, state: Status, action: (() -> Void)? = nil) {
        self.title = title
        self.state = state
        self.action = action
    }

    /// The dashed "Assign work" chip.
    static func assignWork(_ title: String = "Assign work", action: @escaping () -> Void) -> AssignmentChip {
        AssignmentChip(title, state: .unassigned, action: action)
    }

    var body: some View {
        if let action {
            Button(action: action) { face }
                .buttonStyle(.floorPress)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenLabel)
                .accessibilityAddTraits(.isButton)
        } else {
            face
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenLabel)
        }
    }

    private var displayTitle: String { state == .behind ? "\(title) · behind" : title }

    private var spokenLabel: String {
        switch state {
        case .done: return "\(title), done"
        case .open: return "\(title), not done"
        case .behind: return "\(title), behind"
        case .unassigned: return title
        }
    }

    private var fillColor: Color {
        switch state {
        case .done: return Theme.tint(Theme.successFill)
        case .open: return Theme.fill
        case .behind: return Theme.dangerFill
        case .unassigned: return .clear
        }
    }

    private var textColor: Color {
        switch state {
        case .done, .open: return Theme.textPrimary
        case .behind: return Theme.ink
        case .unassigned: return Theme.accent
        }
    }

    private var face: some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        return HStack(spacing: 7) {
            markerView
            Text(displayTitle)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        }
        .font(.callout.weight(.bold))
        .foregroundStyle(textColor)
        .padding(.leading, 9)
        .padding(.trailing, 13)
        .padding(.vertical, 4)
        .frame(minHeight: height)
        .background(fillColor, in: shape)
        .overlay {
            if state == .unassigned {
                shape.strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
            }
        }
        .contentShape(shape)
    }

    @ViewBuilder
    private var markerView: some View {
        switch state {
        case .done:
            Image(systemName: "checkmark")
                .font(.caption.weight(.heavy))
                .foregroundStyle(Theme.ink)
                .frame(width: marker, height: marker)
                .background(Theme.successFill, in: Circle())
        case .open:
            Circle()
                .strokeBorder(Theme.textTertiary, lineWidth: 2.5)
                .frame(width: marker, height: marker)
        case .behind:
            Image(systemName: "exclamationmark.triangle.fill")
        case .unassigned:
            Image(systemName: "plus").fontWeight(.heavy)
        }
    }
}

#Preview("Assignment chips") {
    FloorPreviewPair {
        FlowLayout(spacing: 8) {
            AssignmentChip("Process", state: .done) { }
            AssignmentChip("Pull", state: .open) { }
            AssignmentChip("Pull", state: .behind) { }
            AssignmentChip.assignWork { }
        }
    }
}
