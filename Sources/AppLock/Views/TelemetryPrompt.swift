import SwiftUI

/// Asks once, at the top of the app list, whether to share anonymous usage.
/// Nothing is counted or sent unless the answer is yes.
struct TelemetryPrompt: View {
    let telemetry: Telemetry
    @State private var showingDetails = false

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 48, height: 48)
                .background(Palette.surfaceMuted, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Help make Fortify better?")
                        .font(.system(size: 16, weight: .semibold))
                    Text("Share anonymous usage once a day: which features you use and how often. Never which apps you lock, your name or your PIN. You can turn it off any time in Settings.")
                        .font(Typo.body)
                        .foregroundStyle(Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 10) {
                    Button("Share Anonymous Usage") { telemetry.setEnabled(true) }
                        .buttonStyle(PillButtonStyle())
                        .font(Typo.bodyMedium)
                    Button("No Thanks") { telemetry.setEnabled(false) }
                        .buttonStyle(OutlineButtonStyle())
                        .font(Typo.bodyMedium)
                    Spacer(minLength: 8)
                    Button("What's sent?") { showingDetails = true }
                        .buttonStyle(.plain)
                        .underline()
                        .font(Typo.caption)
                        .foregroundStyle(Palette.textSecondary)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 16)
        .sheet(isPresented: $showingDetails) { TelemetryDetailsView(telemetry: telemetry) }
    }
}

/// "What's sent": what never leaves the Mac, and this Mac's next report
/// exactly as it would be sent. In the app, so it needs no connection and
/// always matches this version.
struct TelemetryDetailsView: View {
    let telemetry: Telemetry
    @Environment(\.dismiss) private var dismiss

    private static let neverSent = [
        "Which apps you lock, or the name of any app",
        "Your name, your PIN, or anything about your PIN",
        "The message on your lock card, or your shortcut keys",
        "Your Mac's name, serial number, Apple ID or email",
        "Anything you type, see or open in other apps",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("What's sent")
                    .font(Typo.display(20))
                Text("At most once a day, while sharing is on: counts of how often you use a few features, and a snapshot of your settings as switches and numbers. Counting starts again from zero after each report.")
                    .font(Typo.body)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Never sent").font(Typo.bodyMedium)
                ForEach(Self.neverSent, id: \.self) { line in
                    Label(line, systemImage: "xmark.circle.fill")
                        .font(Typo.body)
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(telemetry.isEnabled ? "Your next report" : "Your report, if you turn sharing on")
                    .font(Typo.bodyMedium)
                ScrollView {
                    Text(telemetry.previewReport())
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .frame(height: 220)
                .background(Palette.surfaceMuted, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text("The server keeps no IP address or location; it uses the address only briefly, in memory, to limit how often one address can send.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(PillButtonStyle())
                    .font(Typo.bodyMedium)
            }
        }
        .padding(24)
        .frame(width: 520)
        .background(Palette.background)
    }
}

#Preview("Telemetry prompt") {
    TelemetryPrompt(telemetry: .shared)
        .padding(30)
        .frame(width: 700)
        .background(Palette.background)
}
