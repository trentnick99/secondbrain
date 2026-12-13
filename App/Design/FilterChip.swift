import SwiftUI

/// A 44 pt filter chip. Selected = accent with ink; otherwise a card-colored pill. An optional count
/// sits in a bubble. VoiceOver reads "Today 5" (title, space, count), like the older `Chip`.
///
///     FilterChip("Today", count: 5, isSelected: filter == .today) { filter = .today }
struct FilterChip: View {
    let title: String
    var count: Int?
    var systemImage: String?
    let isSelected: Bool
    let action: () -> Void

    @ScaledMetric(relativeTo: .callout) private var height: CGFloat = 44

    init(_ title: String, count: Int? = nil, systemImage: String? = nil, isSelected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.count = count
        self.systemImage = systemImage
        self.isSelected = isSelected
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
                Text(title).lineLimit(1)
                if let count {
                    Text(verbatim: "\(count)")
                        .font(.footnote.weight(.heavy))
                        .monospacedDigit()
                        .padding(.horizontal, 6)
                        .frame(minWidth: 24, minHeight: 24)
                        .background(isSelected ? Theme.onSignal.opacity(0.2) : Theme.fill, in: Capsule())
                }
            }
            .font(.callout.weight(.bold))
            .foregroundStyle(isSelected ? Theme.onSignal : Theme.textPrimary)
            .padding(.horizontal, 16)
            .frame(minHeight: height)
            .background(isSelected ? Theme.signal : Theme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(isSelected ? Theme.signalEdge : Theme.stroke, lineWidth: isSelected ? 1.5 : 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.floorPress)
        .accessibilityLabel(count.map { "\(title) \($0)" } ?? title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A count in a capsule. Neutral grey by default; `.danger` is the solid red Overdue badge (ink text).
///
///     CountBadge(2, tone: .danger)
struct CountBadge: View {
    let count: Int
    var tone: FloorTone

    init(_ count: Int, tone: FloorTone = .neutral) {
        self.count = count
        self.tone = tone
    }

    var body: some View {
        Text(verbatim: "\(count)")
            .font(.subheadline.weight(.heavy))
            .monospacedDigit()
            .foregroundStyle(tone.onFill)
            .padding(.horizontal, 8)
            .frame(minWidth: 30, minHeight: 26)
            .background(tone.fill, in: Capsule())
    }
}

#Preview("Chips and badges") {
    FloorPreviewPair {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    FilterChip("Today", count: 5, isSelected: true) { }
                    FilterChip("Inbox", count: 2, isSelected: false) { }
                    FilterChip("No date", isSelected: false) { }
                }
            }
            HStack { CountBadge(2, tone: .danger); CountBadge(4); CountBadge(7, tone: .warning) }
        }
    }
}
