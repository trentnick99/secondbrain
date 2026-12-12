import AppIntents
import SwiftUI
import WidgetKit
import SecondBrainCore

@main
struct SecondBrainWidgetsBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        LockScreenWidget()
        PlannerNowWidget()
        ShiftStartWidget()
        QuickCaptureControl()
        FloorWalkControl()
        WalkNotesControl()
        ShiftLiveActivity()
    }
}

// MARK: - Home Screen widget (small / medium / large)

struct TodayWidget: Widget {
    let kind = "SecondBrainToday"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SecondBrainTimelineProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(for: .widget) { Theme.background }
        }
        .configurationDisplayName("Today")
        .description("Your most important task, priorities, reminders and follow-ups.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WidgetEntry

    var body: some View {
        if AppGroup.defaults.bool(forKey: SettingsKey.offDuty) {
            OffDutyView()
        } else {
            switch family {
            case .systemSmall: SmallView(entry: entry)
            case .systemMedium: MediumView(entry: entry)
            default: LargeView(entry: entry)
            }
        }
    }
}

/// Shown while an "Off duty" Focus filter is on.
private struct OffDutyView: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "moon.stars.fill").font(.title2).foregroundStyle(Theme.accent)
            Text("Off duty").font(.headline)
            Text("Work can wait.").font(.caption).foregroundStyle(.secondary)
        }
        .widgetURL(DeepLink.home)
    }
}

private struct SmallView: View {
    let entry: WidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("TODAY").font(.caption2.weight(.heavy)).foregroundStyle(Theme.accent)
                Spacer()
                if entry.overdueCount > 0 {
                    Text("\(entry.overdueCount) late").font(.caption2.weight(.bold)).foregroundStyle(Theme.danger)
                }
            }
            if let primary = entry.primary {
                Text(primary.title)
                    .font(.headline)
                    .lineLimit(4)
                    .minimumScaleFactor(0.85)
                if !primary.subtitle.isEmpty {
                    Text(primary.subtitle).font(.caption2).foregroundStyle(primary.isOverdue ? Theme.danger : .secondary)
                }
            } else {
                Text("All clear").font(.headline)
                Text("Tap to capture").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text("\(entry.openCount) open · \(entry.dueTodayCount) due")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .widgetURL(entry.primary.map { DeepLink.task($0.id) } ?? DeepLink.capture)
    }
}

private struct MediumView: View {
    let entry: WidgetEntry

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("PRIORITIES").font(.caption2.weight(.heavy)).foregroundStyle(Theme.accent)
                if entry.top.isEmpty {
                    Text("Nothing pressing. Nice.").font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(entry.top.prefix(3)) { item in
                    WidgetTaskRow(item: item)
                }
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 8) {
                if let title = entry.nextReminderTitle, let date = entry.nextReminderDate {
                    VStack(alignment: .leading, spacing: 2) {
                        Label(date.formatted(date: .omitted, time: .shortened), systemImage: "bell.fill")
                            .font(.caption2.weight(.bold)).foregroundStyle(Theme.accent)
                        Text(title).font(.caption).lineLimit(3)
                    }
                }
                Spacer(minLength: 0)
                CountLine(value: entry.overdueCount, label: "overdue", tint: Theme.danger)
                CountLine(value: entry.dueTodayCount, label: "due today", tint: Theme.accent)
                Link(destination: DeepLink.capture) {
                    Label("Capture", systemImage: "plus.circle.fill").font(.caption.weight(.semibold))
                }
            }
            .frame(width: 104, alignment: .leading)
        }
        .widgetURL(DeepLink.home)
    }
}

private struct LargeView: View {
    let entry: WidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("TODAY").font(.caption.weight(.heavy)).foregroundStyle(Theme.accent)
                Spacer()
                Text("\(entry.overdueCount) overdue · \(entry.dueTodayCount) due · \(entry.openCount) open")
                    .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
            if entry.top.isEmpty {
                Text("All clear for today.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(entry.top.prefix(5)) { item in WidgetTaskRow(item: item) }


            if !entry.followUps.isEmpty {
                Divider()
                Text("FOLLOW-UPS").font(.caption2.weight(.heavy)).foregroundStyle(.secondary)
                ForEach(entry.followUps.prefix(3)) { item in
                    Link(destination: DeepLink.task(item.id)) {
                        HStack {
                            Image(systemName: "person.crop.circle.badge.clock").foregroundStyle(Theme.accent)
                            Text(item.title).font(.caption).lineLimit(1)
                            Spacer()
                            Text(item.subtitle).font(.caption2).foregroundStyle(item.isOverdue ? Theme.danger : .secondary).lineLimit(1)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// A row with an interactive checkbox that completes the task without opening the app.
/// Both buttons are toggles so the system shows them checked the moment they're tapped, before the
/// timeline reloads. Each has a 44 pt tap area; negative padding keeps the rows compact in a medium widget.
private struct WidgetTaskRow: View {
    let item: WidgetEntry.Item

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Toggle(isOn: false, intent: CompleteTaskIntent(taskID: item.id)) {
                Text("Complete \(item.title)")
            }
            .toggleStyle(WidgetTapTargetStyle(offImage: "circle", onImage: "checkmark.circle.fill",
                                              offTint: item.isOverdue ? Theme.danger : item.isUrgent ? Theme.warning : .secondary,
                                              font: .body))
            .zIndex(1)
            .accessibilityLabel("Complete \(item.title)")
            Link(destination: DeepLink.task(item.id)) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title).font(.caption.weight(.medium)).lineLimit(1)
                    if !item.subtitle.isEmpty {
                        Text(item.subtitle).font(.caption2).foregroundStyle(item.isOverdue ? Theme.danger : .secondary).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 4)
            Toggle(isOn: false, intent: MoveToNextShiftIntent(taskID: item.id)) {
                Text("Move \(item.title) to next shift")
            }
            .toggleStyle(WidgetTapTargetStyle(offImage: "arrow.uturn.forward", onImage: "checkmark.circle.fill",
                                              offTint: .secondary, font: .caption))
            .zIndex(1)
            .accessibilityLabel("Move \(item.title) to next shift")
            .accessibilityRemoveTraits(.isToggle)
            .accessibilityAddTraits(.isButton)
        }
    }
}

/// An icon with a 44 pt tap area that turns into a green check once tapped.
private struct WidgetTapTargetStyle: ToggleStyle {
    let offImage: String
    let onImage: String
    let offTint: Color
    let font: Font

    func makeBody(configuration: Configuration) -> some View {
        Image(systemName: configuration.isOn ? onImage : offImage)
            .font(font)
            .foregroundStyle(configuration.isOn ? Theme.success : offTint)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .padding(.horizontal, -10)
            .padding(.vertical, -8)
    }
}

private struct CountLine: View {
    let value: Int
    let label: String
    let tint: Color
    var body: some View {
        HStack(spacing: 4) {
            Text("\(value)").font(.subheadline.weight(.bold).monospacedDigit()).foregroundStyle(value > 0 ? tint : .secondary)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Lock Screen widgets

struct LockScreenWidget: Widget {
    let kind = "SecondBrainLockScreen"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SecondBrainTimelineProvider()) { entry in
            LockScreenWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Glance")
        .description("Next reminder, priority count, or today's primary responsibility.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct LockScreenWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WidgetEntry

    var body: some View {
        if AppGroup.defaults.bool(forKey: SettingsKey.offDuty) {
            Label("Off duty", systemImage: "moon.stars.fill")
                .widgetURL(DeepLink.home)
        } else {
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "flame.fill").font(.caption)
                    Text("\(entry.priorityCount)").font(.title3.weight(.bold).monospacedDigit())
                }
            }
            .widgetAccentable()
            .accessibilityLabel("\(entry.priorityCount) priorities need attention")
            .widgetURL(DeepLink.home)
        case .accessoryInline:
            if let date = entry.nextReminderDate, let title = entry.nextReminderTitle {
                Label("\(date.formatted(date: .omitted, time: .shortened)) \(title)", systemImage: "bell.fill")
            } else {
                Label("\(entry.priorityCount) priorities · \(entry.dueTodayCount) due", systemImage: "sparkles")
            }
        default:
            VStack(alignment: .leading, spacing: 2) {
                if let date = entry.nextReminderDate, let title = entry.nextReminderTitle {
                    Label("Next · \(date.formatted(date: .omitted, time: .shortened))", systemImage: "bell.fill")
                        .font(.caption.weight(.bold))
                        .widgetAccentable()
                    Text(title).font(.headline).lineLimit(2)
                } else if let primary = entry.primary {
                    Label("Today", systemImage: "star.fill").font(.caption.weight(.bold)).widgetAccentable()
                    Text(primary.title).font(.headline).lineLimit(2)
                } else {
                    Label("Coach Spark", systemImage: "sparkles").font(.caption.weight(.bold)).widgetAccentable()
                    Text("All clear").font(.headline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(entry.primary.map { DeepLink.task($0.id) } ?? DeepLink.home)
        }
    }
}

// MARK: - Control Center / Lock Screen / Action button control (iOS 18)

struct QuickCaptureControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "SecondBrainQuickCapture") {
            ControlWidgetButton(action: OpenQuickCaptureIntent()) {
                Label("Quick Capture", systemImage: "bolt.fill")
            }
        }
        .displayName("Quick Capture")
        .description("Open Coach Spark ready to capture.")
    }
}

struct FloorWalkControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "SecondBrainFloorWalk") {
            ControlWidgetButton(action: OpenFloorWalkIntent()) {
                Label("Floor Walk", systemImage: "figure.walk")
            }
        }
        .displayName("Floor Walk")
        .description("Start a floor walk of your areas.")
    }
}

struct WalkNotesControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "SecondBrainWalkNotes") {
            ControlWidgetButton(action: OpenWalkNotesIntent()) {
                Label("Walk Notes", systemImage: "mic.fill")
            }
        }
        .displayName("Walk Notes")
        .description("Talk through what you see; each sentence becomes an item.")
    }
}

// MARK: - Planner now (Lock Screen and Home Screen)

struct PlannerNowEntry: TimelineEntry {
    let date: Date
    /// The block going on now, or the next one today.
    let block: PlannerNow.Block?
    let isNext: Bool
    /// Other teams with something going on now.
    let otherTeams: Int

    static var placeholder: PlannerNowEntry {
        PlannerNowEntry(date: Date(), block: PlannerNow.Block(team: "CAP 2", title: "Freight", start: Date(),
                                                               end: Date().addingTimeInterval(3 * 3600),
                                                               lines: ["Tasha G.: Throw truck", "Marcus L.: Process", "Dev K.: Breakdown"]),
                        isNext: false, otherTeams: 0)
    }

    static func at(_ date: Date, blocks: [PlannerNow.Block]) -> PlannerNowEntry {
        let now = blocks.filter { $0.start <= date && date < $0.end }
        if let first = now.first {
            return PlannerNowEntry(date: date, block: first, isNext: false, otherTeams: Set(now.map(\.team)).count - 1)
        }
        let soon = PlannerNow.next(blocks, after: date).flatMap { $0.start.timeIntervalSince(date) < 12 * 3600 ? $0 : nil }
        return PlannerNowEntry(date: date, block: soon, isNext: soon != nil, otherTeams: 0)
    }
}

struct PlannerNowProvider: TimelineProvider {
    func placeholder(in context: Context) -> PlannerNowEntry { .placeholder }

    func getSnapshot(in context: Context, completion: @escaping (PlannerNowEntry) -> Void) {
        if context.isPreview { completion(.placeholder); return }
        completion(.at(Date(), blocks: PlannerToday.blocks()))
    }

    /// An entry now and at each time a block starts or ends over the next day, so the Lock Screen
    /// moves on by itself. The app reloads it whenever the plan changes.
    func getTimeline(in context: Context, completion: @escaping (Timeline<PlannerNowEntry>) -> Void) {
        let now = Date()
        let blocks = PlannerToday.blocks(around: now)
        let horizon = now.addingTimeInterval(24 * 3600)
        let changes = Set(blocks.flatMap { [$0.start, $0.end] }).filter { $0 > now && $0 < horizon }.sorted().prefix(40)
        let entries = [PlannerNowEntry.at(now, blocks: blocks)] + changes.map { PlannerNowEntry.at($0, blocks: blocks) }
        let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)) ?? horizon
        completion(Timeline(entries: entries, policy: .after(min(midnight, changes.last ?? midnight))))
    }
}

struct PlannerNowWidget: Widget {
    let kind = "SecondBrainPlannerNow"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PlannerNowProvider()) { entry in
            PlannerNowView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Planner now")
        .description("The time block going on now and who's on what, from the Planner.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline, .systemSmall, .systemMedium])
    }
}

struct PlannerNowView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PlannerNowEntry

    var body: some View {
        Group {
            if let block = entry.block {
                switch family {
                case .accessoryInline:
                    Label(entry.isNext ? "\(block.team): \(block.title) at \(time(block.start))"
                                       : "\(block.team): \(block.title) till \(time(block.end))",
                          systemImage: "person.3.sequence.fill")
                case .accessoryRectangular:
                    VStack(alignment: .leading, spacing: 1) {
                        Text(header(block)).font(.caption.weight(.bold)).widgetAccentable().lineLimit(1)
                        ForEach(Array(block.lines.prefix(2).enumerated()), id: \.offset) { _, line in
                            Text(line).font(.caption).lineLimit(1)
                        }
                        if block.lines.count > 2 {
                            Text("+\(block.lines.count - 2) more").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                default:
                    VStack(alignment: .leading, spacing: 4) {
                        Label(block.team, systemImage: "person.3.sequence.fill")
                            .font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        Text(block.title).font(.headline).lineLimit(1)
                        Text(entry.isNext ? "Starts \(time(block.start))" : "Until \(time(block.end))")
                            .font(.caption).foregroundStyle(.secondary)
                        let shown = family == .systemMedium ? 5 : 3
                        ForEach(Array(block.lines.prefix(shown).enumerated()), id: \.offset) { _, line in
                            Text(line).font(.caption).lineLimit(1)
                        }
                        if block.lines.count > shown {
                            Text("+\(block.lines.count - shown) more").font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            } else {
                switch family {
                case .accessoryInline:
                    Label("Nothing planned now", systemImage: "person.3.sequence")
                default:
                    VStack(alignment: .leading, spacing: 2) {
                        Label("Planner", systemImage: "person.3.sequence.fill").font(.caption.weight(.bold)).widgetAccentable()
                        Text("Nothing planned right now").font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }
        .widgetURL(DeepLink.teamPlanner)
    }

    private func header(_ block: PlannerNow.Block) -> String {
        let when = entry.isNext ? "at \(time(block.start))" : "till \(time(block.end))"
        let others = entry.otherTeams > 0 ? " +\(entry.otherTeams)" : ""
        return "\(block.team) · \(block.title) \(when)\(others)"
    }

    private func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
}
