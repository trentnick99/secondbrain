import SwiftUI
import UIKit
import SecondBrainCore

/// Visual language: "Floor Ready". Bold and high-contrast for a coach glancing at the phone on the sales
/// floor. Two themes from one set of tokens:
/// - **Graphite** (dark appearance): deep charcoal with a calm slate-blue signal.
/// - **Concrete** (light appearance): warm light grey. Accent is only ever a *fill* here, with ink on it;
///   accent-colored text, lines and icons switch to a dark olive.
///
/// Rules:
/// - `signal` (slate blue) is the fill for the thing you tap: primary buttons, selected chips. Text on it
///   is `onSignal` (ink in Graphite, white in Concrete). On the other solid fills (red, amber, orange,
///   green, violet) text is always `ink`.
/// - `accent` is the accent TEXT color (accent in Graphite, olive in Concrete): links, icons, tints.
/// - `danger` / `warning` / `success` / `info` are the TEXT variants (readable on cards and the page).
///   Their `…Fill` twins are for solid blocks with ink on top, and `tint(_:)` gives the see-through wash.
/// - Safety is orange with black hazard stripes. Red = overdue, amber = due soon, green = done,
///   violet = follow-ups. Color is never the only signal: pair it with words or an icon.
///
/// Deliberately neutral: no retailer branding.
enum Theme {
    static func dynamic(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { traits in traits.userInterfaceStyle == .dark ? dark : light })
    }

    static func rgb(_ r: Int, _ g: Int, _ b: Int, _ a: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: a)
    }

    /// `0xC6F432` → UIColor.
    static func hex(_ value: UInt32, _ alpha: CGFloat = 1) -> UIColor {
        rgb(Int((value >> 16) & 0xFF), Int((value >> 8) & 0xFF), Int(value & 0xFF), alpha)
    }

    // MARK: Surfaces

    /// The page.
    static let background = dynamic(light: hex(0xE6E4DF), dark: hex(0x0F1012))
    /// Behind grouped cards: the same as the page.
    static let groupedBackground = background
    /// Cards and grouped rows ("card").
    static let surface = dynamic(light: hex(0xF9F8F6), dark: hex(0x1C1E21))
    /// Raised card: buttons, nav circles, chips sitting on cards.
    static let surfaceRaised = dynamic(light: hex(0xFFFFFF), dark: hex(0x2A2D32))
    /// Neutral chips, segmented controls, count bubbles.
    static let fill = dynamic(light: hex(0xE1DED8), dark: hex(0x2A2D32))
    /// The empty part of a progress bar or ring.
    static let track = dynamic(light: hex(0xC9C5BD), dark: hex(0x3A3E45))
    /// Row dividers and tag borders.
    static let separator = dynamic(light: hex(0xD2CEC7), dark: hex(0x383C42))
    /// The faint hairline around cards and raised buttons.
    static let stroke = dynamic(light: hex(0x141518, 0.08), dark: hex(0xFFFFFF, 0.07))
    /// Sheet background (Capture and other half-height sheets).
    static let sheet = dynamic(light: hex(0xF4F3F0), dark: hex(0x1A1C1F))

    // MARK: Text

    static let textPrimary = dynamic(light: hex(0x141518), dark: hex(0xF6F7F8))
    /// Details and metadata (10:1 on a card).
    static let textSecondary = dynamic(light: hex(0x3C4047), dark: hex(0xC4C9CF))
    /// Rank numerals, empty completion circles, quiet labels (6:1 on a card).
    static let textTertiary = dynamic(light: hex(0x585D65), dark: hex(0x9CA3AB))
    /// Kept for older call sites: the same as `textSecondary`.
    static let secondaryText = textSecondary

    // MARK: Signal (accent) and accent

    /// Accent TEXT color: links ("Edit"), icons, focus rings, tints, toggles, the tab bar.
    /// Accent in Graphite, dark olive in Concrete (accent text is unreadable on a light background).
    static let accent = dynamic(light: hex(0x2C5592), dark: hex(0x8FB3E8))
    /// Hi-vis accent FILL for the thing you tap: primary buttons, the selected chip. Always put
    /// `onSignal` on it. In Concrete, give it an edge (`signalEdge`): accent barely shows on the light page.
    static let signal = dynamic(light: hex(0x2F5DA0), dark: hex(0x8FB3E8))
    /// Text and icons on `signal` (ink).
    static let onSignal = dynamic(light: .white, dark: hex(0x0F1012))
    /// The shift progress bar: accent in Graphite, ink in Concrete.
    static let accentBar = dynamic(light: hex(0x2F5DA0), dark: hex(0x8FB3E8))
    /// A deeper accent that can carry WHITE text or icons, for system-drawn controls that always use
    /// white on their tint: swipe actions and the selected day in a calendar DatePicker.
    static let accentStrong = dynamic(light: hex(0x2F5DA0), dark: hex(0x3F6DB5))
    /// Thin ring around accent fills in Concrete (none in Graphite).
    static let signalEdge = Color.clear
    /// Soft glow under accent buttons.
    static let signalGlow = dynamic(light: rgb(47, 93, 160, 0.22), dark: rgb(143, 179, 232, 0.18))

    // MARK: Status colors

    /// Overdue / late / behind — TEXT variant (readable on cards and the page).
    static let danger = dynamic(light: hex(0xB3221A), dark: hex(0xFF7B71))
    /// Due soon / warnings — TEXT variant.
    static let warning = dynamic(light: hex(0x8A5200), dark: hex(0xFFB224))
    /// Done — TEXT variant.
    static let success = dynamic(light: hex(0x157038), dark: hex(0x4FDC8E))
    /// Follow-ups — TEXT variant (violet).
    static let info = dynamic(light: hex(0x5B3FC9), dark: hex(0xC4B2FF))

    /// Solid red block (Overdue tile, behind chip, Overdue count). Ink on top.
    static let dangerFill = Color(uiColor: hex(0xFF5C50))
    /// Solid amber block (Heads up banner, due-soon edge). Ink on top.
    static let warningFill = Color(uiColor: hex(0xFFB224))
    /// Solid green (done check, ring, done segments). Ink on top.
    static let successFill = dynamic(light: hex(0x2DC26F), dark: hex(0x34D17A))
    /// Solid violet (follow-ups). Ink on top.
    static let infoFill = Color(uiColor: hex(0xB49CFF))

    /// Safety orange: the hazard edge and the SAFETY chip (with ink on it). Same in both themes.
    static let safety = Color(uiColor: hex(0xFF7A1A))
    /// The black of the hazard stripes.
    static let hazardStripe = Color(uiColor: hex(0x111111))
    /// Readable orange text for "Safety" written on a card or the page (not on the orange fill).
    static let safetyText = dynamic(light: hex(0x9A3D00), dark: hex(0xFF9A4D))

    /// Text and icons on every solid signal fill (accent, red, amber, orange, green, violet).
    static let ink = dynamic(light: hex(0x141518), dark: hex(0x101114))

    // MARK: Older names, mapped onto the Floor Ready palette

    /// Follow-ups: the info violet (text variant).
    static let purple = info
    /// A readable blue for the few places that need one (operations, "left early" swipe).
    static let blue = dynamic(light: hex(0x1F5FBF), dark: hex(0x6AA8FF))
    static let pink = dynamic(light: hex(0xB03062), dark: hex(0xED93B1))
    static let brown = dynamic(light: hex(0x7A4F2E), dark: hex(0xD6AA82))

    // Shift ("hero") colors for the Live Activity and Dynamic Island: always Graphite, because the
    // Dynamic Island is always black. (Home's shift card uses `surface`, `accentBar` and `track`.)
    static let heroFill = Color(uiColor: hex(0x1C1E21))
    static let heroText = Color(uiColor: hex(0xF6F7F8))
    static let heroSecondary = Color(uiColor: hex(0xC4C9CF))
    static let heroTrack = Color(uiColor: hex(0x3A3E45))
    static let heroProgress = Color(uiColor: hex(0x8FB3E8))

    // MARK: Shadows

    /// Under cards in Concrete (none in Graphite).
    static let cardShadow = dynamic(light: rgb(40, 36, 30, 0.06), dark: .clear)
    /// Under floating bars and square tool buttons.
    static let barShadow = dynamic(light: rgb(40, 36, 30, 0.18), dark: rgb(0, 0, 0, 0.55))

    // MARK: Tints

    /// See-through wash of a signal color for chips and tiles: 17% in Graphite, 26% in Concrete
    /// (over a card). Pass the FILL token (`Theme.successFill`, `Theme.infoFill`, `Theme.signal`…).
    static func tint(_ color: Color) -> Color {
        let base = UIColor(color)
        return Color(uiColor: UIColor { traits in
            base.resolvedColor(with: traits).withAlphaComponent(traits.userInterfaceStyle == .dark ? 0.17 : 0.26)
        })
    }

    /// A fixed-strength wash (older call sites).
    static func tint(_ color: Color, _ strength: Double) -> Color { color.opacity(strength) }

    static func color(for kind: RetailMoment.Kind) -> Color {
        switch kind {
        case .holiday: return purple
        case .salesEvent: return pink
        case .seasonal: return success
        case .operations: return blue
        case .safety: return safetyText
        case .fiscal: return accent
        case .store: return brown
        }
    }

    static func color(for priority: TaskPriority) -> Color {
        switch priority {
        case .critical: return danger
        case .high: return warning
        case .normal: return .secondary
        case .low: return Color.secondary.opacity(0.6)
        }
    }

    /// Card corner radius.
    static let cornerRadius: CGFloat = 22
}

/// The meaning a colored element carries. Each tone has a solid fill (with `onFill` on it), a readable
/// text color for cards and the page, and a see-through wash.
enum FloorTone: Hashable, Sendable {
    /// Overdue, late, behind (red).
    case danger
    /// Due soon, warnings (amber).
    case warning
    /// Done (green).
    case success
    /// Follow-ups (violet).
    case info
    /// The accent "tap me" signal.
    case signal
    /// Safety (orange).
    case safety
    /// No meaning: grey.
    case neutral

    /// Solid block color.
    var fill: Color {
        switch self {
        case .danger: return Theme.dangerFill
        case .warning: return Theme.warningFill
        case .success: return Theme.successFill
        case .info: return Theme.infoFill
        case .signal: return Theme.signal
        case .safety: return Theme.safety
        case .neutral: return Theme.fill
        }
    }

    /// Text and icons on `fill`: ink, except on the neutral grey.
    var onFill: Color { self == .neutral ? Theme.textPrimary : Theme.ink }

    /// Readable text, numbers and icons on a card or the page.
    var text: Color {
        switch self {
        case .danger: return Theme.danger
        case .warning: return Theme.warning
        case .success: return Theme.success
        case .info: return Theme.info
        case .signal: return Theme.accent
        case .safety: return Theme.safetyText
        case .neutral: return Theme.textPrimary
        }
    }

    /// See-through wash (17% Graphite / 26% Concrete).
    var wash: Color { self == .neutral ? Theme.fill : Theme.tint(fill) }
}

/// Card container used across the dashboard and planners.
struct CardBackground: ViewModifier {
    var padding: CGFloat = 16
    /// Optional color wash for cards that carry a meaning (Inbox, Coming up).
    var tint: Color? = nil

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    shape.fill(Theme.surface)
                    if let tint { shape.fill(tint.opacity(0.12)) }
                }
                .shadow(color: Theme.cardShadow, radius: 1, y: 1)
            }
            .overlay(shape.strokeBorder(tint.map { $0.opacity(0.35) } ?? Theme.stroke, lineWidth: 1))
    }
}

extension View {
    func card(padding: CGFloat = 16, tint: Color? = nil) -> some View {
        modifier(CardBackground(padding: padding, tint: tint))
    }
}
