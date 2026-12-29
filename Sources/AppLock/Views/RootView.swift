import SwiftUI

struct RootView: View {
    /// Room for the Settings sidebar beside its rows.
    static let minWidth: CGFloat = 720

    @Environment(AppState.self) private var state

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()

            switch state.phase {
            case .name:
                NameStepView()
                    .transition(.opacity)
            case .setup:
                SetupPinView()
                    .transition(.opacity)
            case .permissions:
                PermissionStepView()
                    .transition(.opacity)
            case .locked:
                UnlockView()
                    .transition(.opacity)
            case .resetPIN:
                ResetPinView()
                    .transition(.opacity)
            case .unlocked:
                // Settings take over the window, as in System Settings. The
                // list stays underneath so its search and scroll survive.
                ZStack {
                    AppListView()
                        .opacity(state.showSettings || state.showWhatsNew ? 0 : 1)
                        .disabled(state.showSettings || state.showWhatsNew)
                        .accessibilityHidden(state.showSettings || state.showWhatsNew)
                    if state.showSettings && !state.showWhatsNew {
                        SettingsView()
                            .transition(.opacity)
                    }
                    // Just updated: what's new, then the support page.
                    if state.showWhatsNew {
                        WhatsNewView()
                            .transition(.opacity)
                    }
                }
                .animation(.easeInOut(duration: 0.3), value: state.showWhatsNew)
                .animation(.easeInOut(duration: 0.2), value: state.showSettings)
                .transition(.opacity)
            }
        }
        .foregroundStyle(Palette.textPrimary)
        .frame(minWidth: Self.minWidth, minHeight: 560)
        .animation(.easeInOut(duration: 0.25), value: state.phase)
    }
}
