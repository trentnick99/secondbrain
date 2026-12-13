import SwiftUI

/// Shows the same content in Graphite (dark) and Concrete (light), one above the other, for previews.
struct FloorPreviewPair<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                themed(.dark, "Graphite")
                themed(.light, "Concrete")
            }
        }
    }

    private func themed(_ scheme: ColorScheme, _ name: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(name).font(.caption.weight(.heavy)).foregroundStyle(Theme.textSecondary)
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.background)
        .environment(\.colorScheme, scheme)
    }
}
