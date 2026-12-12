import AppIntents
import SwiftData
import SwiftUI
import WidgetKit
import SecondBrainCore

// MARK: - Start of shift (Home Screen small / medium, Lock Screen)

/// The start-of-shift steps and how many are done, at the same times as Home's card: from an hour
/// before the shift until three hours in. Otherwise it quietly shows when the next shift starts.
struct ShiftStartWidgetEntry: TimelineEntry {
    let date: Date
    /// The steps showing at `date`, or nil outside the start of a shift.
    let shift: ShiftStartSnapshot?
    /// When the next shift starts, for the quiet view.
    let nextShift: Date?

    static var placeholder: ShiftStartWidgetEntry {
        let now = Date()
        var list = ShiftStart.StepList.standard
        list.add("Check temp logs", id: "placeholder")
        let items = ShiftStart.items(.init(hasTopThree: true, marked: [.huddle]), list: list)
        let shift = ShiftStartSnapshot(shiftStart: now, day: "", opens: now, closes: now.addingTimeInterval(3 * 3600), items: items)
        return ShiftStartWidgetEntry(date: now, shift: shift, nextShift: nil)
    }
}

enum ShiftStartWidgetLoader {
    static func entry(at date: Date, context: ModelContext) -> ShiftStartWidgetEntry {
        ShiftStartWidgetEntry(date: date,
                              shift: ShiftStartStore.current(now: date, context: context),
                              nextShift: ShiftStartStore.nextShiftStart(after: date))
    }

    /// An entry now and at each time the steps start or stop showing over the next day, so the widget
    /// moves on by itself. The app reloads it whenever a step is ticked or the steps change.
    static func timeline(now: Date = Date()) -> Timeline<ShiftStartWidgetEntry> {
        let context = ModelContext(PersistenceController.shared)
        let horizon = now.addingTimeInterval(24 * 3600)
        var changes = Set<Date>()
        for window in ShiftStartStore.upcomingWindows(now: now, days: 2) {
            let shown = ShiftStart.showing(window)
            for time in [shown.opens, shown.closes] where time > now && time < horizon { changes.insert(time) }
        }
        let times = Array(changes.sorted().prefix(6))
        let entries = [entry(at: now, context: context)] + times.map { entry(at: $0, context: context) }
        let policy: TimelineReloadPolicy = times.isEmpty ? .after(now.addingTimeInterval(6 * 3600)) : .atEnd
        return Timeline(entries: entries, policy: policy)
    }
}

struct ShiftStartProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShiftStartWidgetEntry { .placeholder }

    func getSnapshot(in context: Context, completion: @escaping (ShiftStartWidgetEntry) -> Void) {
        if context.isPreview { completion(.placeholder); return }
        completion(ShiftStartWidgetLoader.entry(at: Date(), context: ModelContext(PersistenceController.shared)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ShiftStartWidgetEntry>) -> Void) {
        completion(ShiftStartWidgetLoader.timeline())
    }
}

struct ShiftStartWidget: Widget {
    let kind = ShiftStartStore.widgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ShiftStartProvider()) { entry in
            ShiftStartWidgetView(entry: entry)
        }
        .configurationDisplayName("Start of shift")
        .description("Your start-of-shift steps and how many are done, from an hour before your shift.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct ShiftStartWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ShiftStartWidgetEntry

    var body: some View {
        content
            .widgetURL(DeepLink.home)
            .containerBackground(for: .widget) {
                if family == .accessoryRectangular { Color.clear } else { Theme.background }
            }
    }

    @ViewBuilder
    private var content: some View {
        if AppGroup.defaults.bool(forKey: SettingsKey.offDuty) {
            Label("Off duty", systemImage: "moon.stars.fill")
        } else if let shift = entry.shift {
            switch family {
            case .accessoryRectangular: ShiftStartLockView(shift: shift)
            case .systemMedium: ShiftStartMediumView(shift: shift)
            default: ShiftStartSmallView(shift: shift)
            }
        } else {
            ShiftStartQuietView(next: entry.nextShift, compact: family == .accessoryRectangular)
        }
    }
}

/// Small: how many are done and the next step.
private struct ShiftStartSmallView: View {
    let shift: ShiftStartSnapshot

    var body: some View {
        let progress = shift.progress
        VStack(alignment: .leading, spacing: 4) {
            Text("START OF SHIFT").font(.caption2.weight(.heavy)).foregroundStyle(Theme.accent)
            Text("\(progress.done) of \(progress.total)")
                .font(.title2.weight(.bold).monospacedDigit())
            ShiftStartProgressBar(progress: progress)
            Spacer(minLength: 0)
            nextLine(progress)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Start of shift. \(progress.line)")
    }

    @ViewBuilder
    private func nextLine(_ progress: ShiftStart.Progress) -> some View {
        if let next = progress.next {
            Text("Next").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Text(next.title).font(.subheadline.weight(.semibold)).lineLimit(2)
        } else if progress.total > 0 {
            Label("All done", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.success)
        } else {
            Text("No steps on your list").font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// Medium: the count on the left, the steps on the right. Steps you tick by hand have a checkbox.
private struct ShiftStartMediumView: View {
    let shift: ShiftStartSnapshot

    var body: some View {
        let progress = shift.progress
        let glance = ShiftStart.glance(shift.items, limit: 4)
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("START OF SHIFT").font(.caption2.weight(.heavy)).foregroundStyle(Theme.accent)
                Text("\(progress.done) of \(progress.total)").font(.title2.weight(.bold).monospacedDigit())
                Text("done").font(.caption).foregroundStyle(.secondary)
                ShiftStartProgressBar(progress: progress)
                Spacer(minLength: 0)
                if glance.more > 0 {
                    Text("+\(glance.more) more").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
            .frame(width: 92, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                if shift.items.isEmpty {
                    Text("No steps on your list. Add some in Settings › Display.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                ForEach(glance.shown) { item in
                    ShiftStepWidgetRow(item: item, day: shift.day)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// One step. A step you can tick (anything the app didn't tick itself) has a 44 pt checkbox that
/// shows the change the moment it's tapped; negative padding keeps four rows inside a medium widget.
private struct ShiftStepWidgetRow: View {
    let item: ShiftStart.Item
    let day: String

    var body: some View {
        HStack(spacing: 6) {
            if item.canTick && !day.isEmpty {
                Toggle(isOn: item.done, intent: ToggleShiftStepIntent(stepID: item.id, day: day, done: !item.done)) {
                    Text(item.title)
                }
                .toggleStyle(ShiftStepToggleStyle())
                .zIndex(1)
                .accessibilityLabel(item.title)
            } else {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .font(.body)
                    .foregroundStyle(item.done ? Theme.success : Color.secondary)
                    .frame(width: 24, height: 28)
                    .accessibilityHidden(true)
            }
            Text(item.title)
                .font(.caption.weight(.medium))
                .strikethrough(item.done, color: .secondary)
                .foregroundStyle(item.done ? Color.secondary : Color.primary)
                .lineLimit(1)
                .accessibilityValue(item.done ? "Done" : "Not done")
                .accessibilityHidden(item.canTick && !day.isEmpty)   // the checkbox already reads it
        }
    }
}

private struct ShiftStepToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
            .font(.body)
            .foregroundStyle(configuration.isOn ? Theme.success : Color.secondary)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .padding(.horizontal, -10)
            .padding(.vertical, -8)
    }
}

private struct ShiftStartProgressBar: View {
    let progress: ShiftStart.Progress

    var body: some View {
        ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
            .tint(Theme.success)
            .accessibilityHidden(true)
    }
}

/// Lock Screen: "Start of shift", "2 of 5 done", "Next: Hold the huddle".
private struct ShiftStartLockView: View {
    let shift: ShiftStartSnapshot

    var body: some View {
        let progress = shift.progress
        VStack(alignment: .leading, spacing: 1) {
            Label("Start of shift", systemImage: "sunrise.fill")
                .font(.caption.weight(.bold))
                .widgetAccentable()
                .lineLimit(1)
            Text(progress.count).font(.headline).lineLimit(1)
            if let next = progress.next {
                Text("Next: \(next.title)").font(.caption).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Outside the start of a shift: when the next one starts, and nothing else.
private struct ShiftStartQuietView: View {
    let next: Date?
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(compact ? "Next shift" : "Start of shift", systemImage: "sunrise")
                .font(.caption.weight(.bold))
                .foregroundStyle(compact ? Color.primary : Color.secondary)
                .widgetAccentable()
            if let next {
                if !compact {
                    Text("Next shift").font(.caption).foregroundStyle(.secondary)
                }
                Text(next, format: .dateTime.weekday(.abbreviated).hour().minute())
                    .font(.headline)
                    .lineLimit(1)
            } else {
                Text("No shifts this week").font(.caption).foregroundStyle(.secondary)
            }
            if !compact { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity, maxHeight: compact ? nil : .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }
}
