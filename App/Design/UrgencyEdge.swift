import SwiftUI
import SecondBrainCore

/// The one urgency signal a task row or card carries, shown as a thick leading edge.
enum Urgency: Hashable, Sendable {
    case none
    /// Red edge.
    case overdue
    /// Amber edge: due within the hour.
    case dueSoon
    /// Orange-and-black hazard stripes. Safety always wins.
    case safety

    /// Words for VoiceOver (color is never the only signal).
    var spokenLabel: String? {
        switch self {
        case .none: return nil
        case .overdue: return "Overdue"
        case .dueSoon: return "Due soon"
        case .safety: return "Safety"
        }
    }

    /// Width of the edge: 7 pt, 12 pt for hazard stripes, 0 for none.
    var edgeWidth: CGFloat {
        switch self {
        case .none: return 0
        case .overdue, .dueSoon: return 7
        case .safety: return 12
        }
    }

    /// One urgency per task: safety wins, then overdue, then due within the hour. Done tasks get none
    /// (their SAFETY chip still shows). Inbox items only get the safety edge.
    static func of(_ task: TaskItem, now: Date = Date()) -> Urgency {
        guard task.isOpen else { return .none }
        if task.category == .safety { return .safety }
        guard task.status != .inbox else { return .none }
        if task.isOverdue(now: now) { return .overdue }
        if let due = task.dueDate, task.hasDueTime, due > now, due.timeIntervalSince(now) <= 3600 { return .dueSoon }
        return .none
    }
}

/// The leading edge itself. Usually you want `FloorCard(edge:)` or `.urgencyEdge(_:)` instead.
struct UrgencyEdge: View {
    let urgency: Urgency

    var body: some View {
        Group {
            switch urgency {
            case .none: EmptyView()
            case .overdue: Rectangle().fill(Theme.dangerFill)
            case .dueSoon: Rectangle().fill(Theme.warningFill)
            case .safety: HazardStripes()
            }
        }
        .frame(width: urgency.edgeWidth)
        .accessibilityHidden(true)
    }
}

/// Diagonal orange-and-black hazard bands (6 pt orange, 5 pt black, at 45°).
struct HazardStripes: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.safety))
            let root2: CGFloat = 1.41421356
            let period = 11 * root2
            let band = 5 * root2
            var x = -size.height
            while x < size.width {
                var stripe = Path()
                stripe.move(to: CGPoint(x: x, y: size.height))
                stripe.addLine(to: CGPoint(x: x + band, y: size.height))
                stripe.addLine(to: CGPoint(x: x + band + size.height, y: 0))
                stripe.addLine(to: CGPoint(x: x + size.height, y: 0))
                stripe.closeSubpath()
                context.fill(stripe, with: .color(Theme.hazardStripe))
                x += period
            }
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// Draws the urgency edge on the leading side, full height. Leave `urgency.edgeWidth` of leading
    /// padding for it and clip to the card's shape afterwards (`FloorCard` does both).
    func urgencyEdge(_ urgency: Urgency) -> some View {
        overlay(alignment: .leading) { UrgencyEdge(urgency: urgency) }
    }
}

/// Black-on-orange "SAFETY" chip with a shield.
///
///     SafetyChip()
struct SafetyChip: View {
    var title: String = "SAFETY"
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 26

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "exclamationmark.shield.fill")
            Text(title).tracking(0.6).lineLimit(1)
        }
        .font(.footnote.weight(.heavy))
        .foregroundStyle(Theme.ink)
        .padding(.leading, 6)
        .padding(.trailing, 9)
        .frame(minHeight: height)
        .background(Theme.safety, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Safety")
    }
}

#Preview("Urgency") {
    FloorPreviewPair {
        VStack(spacing: 8) {
            FloorCard(edge: .safety) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Fix leaning pallet in aisle 12").font(.headline)
                    HStack { SafetyChip(); Text("Overdue").bold(); Text("8:00 PM").foregroundStyle(Theme.textSecondary) }
                }
            }
            FloorCard(edge: .overdue) { Text("Check the bale room").font(.headline) }
            FloorCard(edge: .dueSoon) { Text("Zone the front end").font(.headline) }
            FloorCard { Text("Reprint missing shelf labels").font(.headline) }
        }
    }
}
