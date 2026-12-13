import SwiftUI

/// One button in an `ActionBar`.
struct ActionBarItem: Identifiable {
    let title: String
    let systemImage: String
    /// Kept on the button (and on the menu item when the bar folds), so UI tests can find it.
    var accessibilityIdentifier: String? = nil
    var accessibilityHint: String? = nil
    var isEnabled: Bool = true
    let action: () -> Void

    var id: String { accessibilityIdentifier ?? title }

    init(_ title: String, systemImage: String, accessibilityIdentifier: String? = nil,
         accessibilityHint: String? = nil, isEnabled: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.accessibilityIdentifier = accessibilityIdentifier
        self.accessibilityHint = accessibilityHint
        self.isEnabled = isEnabled
        self.action = action
    }
}

/// The thumb-zone bar just above the tab bar: one big accent button plus up to two raised squares.
/// Content scrolls under it behind a short fade (like the iOS 26 scroll-edge effect).
///
///     ScrollView { … }
///         .floorActionBar(
///             primary: ActionBarItem("Capture", systemImage: "bolt.fill", accessibilityIdentifier: "homeCaptureButton") { … },
///             secondary: [ActionBarItem("Floor walk", systemImage: "figure.walk") { … },
///                         ActionBarItem("Huddle", systemImage: "megaphone") { … }])
///
/// Labels never break mid-word: they stay on one line and shrink a little. From the xxxLarge text
/// size up the squares fold into a "More" menu, so the primary button keeps its room.
struct ActionBar: View {
    let primary: ActionBarItem
    var secondary: [ActionBarItem] = []
    /// Wider squares (92 pt) for longer labels like "Plan the day".
    var wideSecondary: Bool = false

    @Environment(\.dynamicTypeSize) private var typeSize

    private var folds: Bool { !secondary.isEmpty && typeSize >= .xxxLarge }

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [Theme.background.opacity(0), Theme.background],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 28)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            HStack(spacing: 8) {
                primaryButton
                if folds {
                    moreMenu
                } else {
                    ForEach(secondary.prefix(2)) { toolButton($0) }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .background(Theme.background.ignoresSafeArea(edges: .bottom))
        }
    }

    private var primaryButton: some View {
        Button(action: primary.action) {
            Label(primary.title, systemImage: primary.systemImage)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .allowsTightening(true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(.floorProminent(minHeight: 62))
        .disabled(!primary.isEnabled)
        .layoutPriority(1)
        .modifier(OptionalIdentifier(id: primary.accessibilityIdentifier))
        .accessibilityHint(primary.accessibilityHint ?? "")
    }

    private func toolButton(_ item: ActionBarItem) -> some View {
        Button(action: item.action) {
            Label(item.title, systemImage: item.systemImage)
                .frame(maxHeight: .infinity)
        }
        .buttonStyle(.floorTool(minWidth: wideSecondary ? 92 : 76))
        .disabled(!item.isEnabled)
        .modifier(OptionalIdentifier(id: item.accessibilityIdentifier))
        .accessibilityHint(item.accessibilityHint ?? "")
    }

    private var moreMenu: some View {
        Menu {
            ForEach(secondary) { item in
                Button(action: item.action) { Label(item.title, systemImage: item.systemImage) }
                    .disabled(!item.isEnabled)
                    .modifier(OptionalIdentifier(id: item.accessibilityIdentifier))
            }
        } label: {
            FloorToolFace(minWidth: 62) {
                Image(systemName: "ellipsis").font(.title2.weight(.bold))
            }
        }
        .accessibilityLabel("More actions")
        .accessibilityIdentifier("actionBarMore")
    }
}

/// Adds an accessibility identifier only when there is one.
private struct OptionalIdentifier: ViewModifier {
    let id: String?
    func body(content: Content) -> some View {
        if let id { content.accessibilityIdentifier(id) } else { content }
    }
}

extension View {
    /// Pins an `ActionBar` above the tab bar with `.safeAreaInset(edge: .bottom)`. Put it on the
    /// screen's ScrollView or List (inside the NavigationStack) so content scrolls under the fade.
    func floorActionBar(primary: ActionBarItem, secondary: [ActionBarItem] = [], wideSecondary: Bool = false) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            ActionBar(primary: primary, secondary: secondary, wideSecondary: wideSecondary)
        }
    }
}

#Preview("Action bar") {
    FloorPreviewPair {
        VStack(spacing: 16) {
            ActionBar(primary: ActionBarItem("Capture", systemImage: "bolt.fill") { },
                      secondary: [ActionBarItem("Floor walk", systemImage: "figure.walk") { },
                                  ActionBarItem("Huddle", systemImage: "megaphone") { }])
            ActionBar(primary: ActionBarItem("Check in", systemImage: "person.badge.clock") { },
                      secondary: [ActionBarItem("Plan the day", systemImage: "calendar.badge.checkmark") { },
                                  ActionBarItem("Timeline", systemImage: "chart.bar.xaxis") { }],
                      wideSecondary: true)
            ActionBar(primary: ActionBarItem("Capture", systemImage: "bolt.fill") { },
                      secondary: [ActionBarItem("Speak", systemImage: "mic") { }])
                .environment(\.dynamicTypeSize, .accessibility2)
        }
    }
}
