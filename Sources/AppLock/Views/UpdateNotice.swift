import SwiftUI

/// "Fortify 2.1 is available", at the top of the app list. Quiet: no window
/// pops up on its own. Update opens Sparkle's window with the notes and Install.
struct UpdateNotice: View {
    let updater: Updater
    @State private var glow = false

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Palette.positiveFill)
                Image(systemName: "arrow.down")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Palette.positiveText)
                    .offset(y: glow ? 2 : -2)
            }
            .frame(width: 48, height: 48)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.9).repeatCount(3, autoreverses: true)) { glow = true }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("Fortify \(updater.availableVersion ?? "") is available")
                        .font(.system(size: 15, weight: .semibold))
                    Text("NEW")
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(Palette.onAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Palette.accent, in: Capsule())
                }
                Text("See what's new, then install in a click. Your PIN, apps and settings stay as they are.")
                    .font(Typo.body)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Button("Later") {
                withAnimation(.easeInOut(duration: 0.2)) { updater.noticeDismissed = true }
            }
            .buttonStyle(OutlineButtonStyle())
            .font(Typo.bodyMedium)
            .help("Hide until Fortify next starts")
            Button("Update") { updater.checkForUpdates() }
                .buttonStyle(PillButtonStyle())
                .font(Typo.bodyMedium)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 16)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Palette.positiveText.opacity(0.25))
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Update available")
    }
}
