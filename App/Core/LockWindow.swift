import SwiftUI
import UIKit

/// Shows the App Lock screen, and the shield used in the app switcher, in a window of its own above
/// everything. Drawn inside the app's own view tree they sat under any open sheet, so a task, Capture or
/// Settings stayed visible on top of the lock and in the app switcher.
@MainActor
final class LockWindowPresenter {
    static let shared = LockWindowPresenter()

    enum Mode: Equatable {
        case hidden
        case locked
        case shield
    }

    private var window: UIWindow?
    private var shownMode: Mode = .hidden

    /// Shows or hides the lock window. Returns false when there was no screen to show it on, so the caller
    /// can fall back to drawing it in place.
    @discardableResult
    func update(_ mode: Mode, lock: AppLock, colorScheme: ColorScheme?) -> Bool {
        guard mode != .hidden else {
            window?.isHidden = true
            window = nil
            shownMode = .hidden
            return true
        }
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive })
            ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return false }

        if window == nil {
            let newWindow = UIWindow(windowScene: scene)
            newWindow.windowLevel = .alert + 1
            window = newWindow
        }
        if let colorScheme {
            window?.overrideUserInterfaceStyle = colorScheme == .dark ? .dark : .light
        } else {
            window?.overrideUserInterfaceStyle = .unspecified
        }
        // Only swap the content when the mode changes, so the lock screen's Face ID prompt runs once.
        if mode != shownMode || window?.rootViewController == nil {
            let content: AnyView = mode == .locked
                ? AnyView(LockScreenView().environment(lock))
                : AnyView(OpaquePrivacyShield())
            window?.rootViewController = UIHostingController(rootView: content)
            shownMode = mode
        }
        window?.isHidden = false
        return true
    }
}

/// The app-switcher cover in the lock window: opaque, so nothing shows through in the snapshot.
private struct OpaquePrivacyShield: View {
    var body: some View {
        ZStack {
            Theme.background
            Image(systemName: "lock.fill")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
        }
        .ignoresSafeArea()
        .accessibilityLabel("Coach Spark is hidden")
    }
}
