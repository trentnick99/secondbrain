import SwiftUI

// Floor Ready button styles.
// - `.floorProminent`: the accent "do it" button with ink text (Capture, Save, Check in, Continue).
// - `.floorTool`: a raised square with the icon above a short label (Floor walk, Huddle, Speak).
// - `.floorSecondary`: a raised pill for a quieter action beside content (End shift, Inbox).
// - `.floorPress`: no chrome, just a press effect, for tappable tiles, chips and cards.

/// The primary button: a solid signal fill with ink text, never white.
///
///     Button("Save") { save() }.buttonStyle(.floorProminent)
///     Button { capture() } label: { Label("Capture", systemImage: "bolt.fill") }
///         .buttonStyle(.floorProminent(minHeight: 62))
///     Button("End My Shift") { end() }.buttonStyle(.floorProminent).controlSize(.large)
///
/// Height comes from `minHeight`, or else from the control size: small 44, regular 50, large 56,
/// extra large 62 pt. 56 pt and up use a heavy title3 font; smaller ones use headline (a font set on
/// the label wins). Disabled buttons turn grey with tertiary text.
struct FloorProminentButtonStyle: ButtonStyle {
    /// The solid fill. Accent by default; any other solid signal fill (`Theme.dangerFill`,
    /// `Theme.warningFill`…) also works, because the text is always ink.
    var fill: Color = Theme.signal
    /// Fixed minimum height; nil picks one from the control size.
    var minHeight: CGFloat? = nil

    func makeBody(configuration: Configuration) -> some View {
        FloorProminentButton(configuration: configuration, fill: fill, minHeight: minHeight)
    }
}

private struct FloorProminentButton: View {
    let configuration: ButtonStyleConfiguration
    let fill: Color
    let minHeight: CGFloat?
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var height: CGFloat {
        if let minHeight { return minHeight }
        switch controlSize {
        case .mini, .small: return 44
        case .large: return 56
        case .extraLarge: return 62
        default: return 50
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: min(22, height / 2), style: .continuous)
        let pressed = configuration.isPressed
        configuration.label
            .font(height >= 56 ? .title3.weight(.heavy) : .headline)
            .foregroundStyle(isEnabled ? Theme.onSignal : Theme.textTertiary)
            .multilineTextAlignment(.center)
            // Wraps only between words; a single word shrinks instead of breaking mid-word.
            .minimumScaleFactor(0.7)
            .allowsTightening(true)
            .padding(.horizontal, 18)
            .padding(.vertical, 6)
            .frame(minHeight: height)
            .background(isEnabled ? fill : Theme.fill, in: shape)
            .overlay(shape.strokeBorder(isEnabled ? Theme.signalEdge : Theme.stroke, lineWidth: 1.5))
            .shadow(color: isEnabled && !pressed ? Theme.signalGlow : .clear, radius: 10, y: 5)
            .brightness(pressed ? -0.08 : 0)
            .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
            .contentShape(shape)
            .animation(.easeOut(duration: 0.12), value: pressed)
    }
}

extension ButtonStyle where Self == FloorProminentButtonStyle {
    /// Accent fill, ink label, 50 pt (or by control size).
    static var floorProminent: FloorProminentButtonStyle { FloorProminentButtonStyle() }

    /// Accent (or another solid signal fill) with ink label, at a fixed minimum height.
    static func floorProminent(fill: Color = Theme.signal, minHeight: CGFloat? = nil) -> FloorProminentButtonStyle {
        FloorProminentButtonStyle(fill: fill, minHeight: minHeight)
    }
}

// MARK: - Tool (square) button

/// A raised square with the icon above a short label: the secondary buttons in the action bar.
///
///     Button { router.open(.floorWalk) } label: { Label("Floor walk", systemImage: "figure.walk") }
///         .buttonStyle(.floorTool)
struct FloorToolButtonStyle: ButtonStyle {
    /// 76 pt fits one short word; use 92 for "Plan the day".
    var minWidth: CGFloat = 76

    func makeBody(configuration: Configuration) -> some View {
        FloorToolButton(configuration: configuration, minWidth: minWidth)
    }
}

private struct FloorToolButton: View {
    let configuration: ButtonStyleConfiguration
    let minWidth: CGFloat
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let pressed = configuration.isPressed
        FloorToolFace(minWidth: minWidth) {
            configuration.label.labelStyle(FloorToolLabelStyle())
        }
        .opacity(isEnabled ? 1 : 0.5)
        .brightness(pressed ? -0.06 : 0)
        .scaleEffect(pressed && !reduceMotion ? 0.96 : 1)
        .animation(.easeOut(duration: 0.12), value: pressed)
    }
}

extension ButtonStyle where Self == FloorToolButtonStyle {
    /// Raised square, icon over label, 76 × 62 pt.
    static var floorTool: FloorToolButtonStyle { FloorToolButtonStyle() }

    /// Raised square with a wider minimum (92 pt for "Plan the day").
    static func floorTool(minWidth: CGFloat) -> FloorToolButtonStyle { FloorToolButtonStyle(minWidth: minWidth) }
}

/// The look of a tool button, for places that can't take a button style (a `Menu` label).
struct FloorToolFace<Content: View>: View {
    var minWidth: CGFloat = 76
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        content
            .font(.caption.weight(.bold))
            .foregroundStyle(Theme.textPrimary)
            .multilineTextAlignment(.center)
            // Never break a word ("Chec k in"): one line, shrinking to fit. At large text sizes the
            // ActionBar folds these into a More menu instead.
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .allowsTightening(true)
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
            .frame(minWidth: minWidth, minHeight: 62)
            .background(Theme.surfaceRaised, in: shape)
            .overlay(shape.strokeBorder(Theme.stroke, lineWidth: 1))
            .shadow(color: Theme.barShadow, radius: 12, y: 6)
            .contentShape(shape)
    }
}

/// Icon above a short title.
struct FloorToolLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 4) {
            configuration.icon
                .font(.title2.weight(.semibold))
                .imageScale(.medium)
            configuration.title
        }
    }
}

// MARK: - Secondary (pill) button

/// A raised pill for a quieter action: "End shift" on the shift card, "Inbox" in Capture.
///
///     Button { endShift() } label: { Label("End shift", systemImage: "moon.fill") }
///         .buttonStyle(.floorSecondary)
struct FloorSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        FloorSecondaryButton(configuration: configuration)
    }
}

private struct FloorSecondaryButton: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let pressed = configuration.isPressed
        configuration.label
            .font(.subheadline.weight(.bold))
            .foregroundStyle(isEnabled ? Theme.textPrimary : Theme.textTertiary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .frame(minHeight: 44)
            .background(Theme.surfaceRaised, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.stroke, lineWidth: 1))
            .shadow(color: Theme.cardShadow, radius: 1, y: 1)
            .brightness(pressed ? -0.06 : 0)
            .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
            .contentShape(Capsule())
            .animation(.easeOut(duration: 0.12), value: pressed)
    }
}

extension ButtonStyle where Self == FloorSecondaryButtonStyle {
    /// Raised pill, 44 pt tall.
    static var floorSecondary: FloorSecondaryButtonStyle { FloorSecondaryButtonStyle() }
}

// MARK: - Press effect only

/// No chrome: the label draws itself (a tile, chip or card); pressing dims and shrinks it a little.
struct FloorPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        FloorPressButton(configuration: configuration)
    }
}

private struct FloorPressButton: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let pressed = configuration.isPressed
        configuration.label
            .opacity(pressed ? 0.85 : 1)
            .scaleEffect(pressed && !reduceMotion ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: pressed)
    }
}

extension ButtonStyle where Self == FloorPressButtonStyle {
    /// Press effect only, for tiles, chips and cards that draw their own background.
    static var floorPress: FloorPressButtonStyle { FloorPressButtonStyle() }
}

// MARK: - Previews

#Preview("Buttons") {
    FloorPreviewPair {
        VStack(spacing: 12) {
            Button { } label: { Label("Capture", systemImage: "bolt.fill").frame(maxWidth: .infinity) }
                .buttonStyle(.floorProminent(minHeight: 62))
            Button("Save") { }.buttonStyle(.floorProminent)
            Button("Disabled") { }.buttonStyle(.floorProminent).disabled(true)
            Button("Small") { }.buttonStyle(.floorProminent).controlSize(.small)
            HStack(spacing: 8) {
                Button { } label: { Label("Floor walk", systemImage: "figure.walk") }.buttonStyle(.floorTool)
                Button { } label: { Label("Plan the day", systemImage: "calendar.badge.checkmark") }
                    .buttonStyle(.floorTool(minWidth: 92))
                Button { } label: { Label("End shift", systemImage: "moon.fill") }.buttonStyle(.floorSecondary)
            }
        }
    }
}
