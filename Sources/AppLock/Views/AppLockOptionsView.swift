import SwiftUI

/// Right-click a protected app → Lock Options: its own relock timing,
/// full-screen time and unlock method. "Same as Settings" follows Settings,
/// so changing Settings later still reaches it. Changes apply on Save.
struct AppLockOptionsView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    let app: InstalledApp
    /// The app's options when the sheet opened.
    private let saved: LockRule
    /// The options as edited; saved only by Save.
    @State private var rule: LockRule

    /// Read on open, not per redraw (it asks coreauthd).
    @State private var touchID = Biometrics.status

    init(app: InstalledApp, saved: LockRule) {
        self.app = app
        self.saved = saved
        _rule = State(initialValue: saved)
    }

    private var hasChanges: Bool { rule != saved }
    private var global: LockSettings { state.store.settings(for: nil) }
    private var effective: LockSettings { global.applying(rule) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.bottom, 20)
            VStack(alignment: .leading, spacing: 22) {
                lockingSection
                unlockingSection
                footer
            }
        }
        .padding(24)
        .frame(width: 580)
        .background(Palette.background)
        .foregroundStyle(Palette.textPrimary)
    }

    // MARK: - Sections

    private var header: some View {
        HStack(spacing: 14) {
            Image(nsImage: state.catalog.icon(for: app))
                .resizable()
                .interpolation(.high)
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Lock Options")
                    .font(Typo.display(24))
                Text(app.name)
                    .font(Typo.body)
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Button("Cancel") { dismiss() }
                .buttonStyle(OutlineButtonStyle())
                .font(Typo.bodyMedium)
                .keyboardShortcut(.cancelAction)
            Button("Save") {
                state.store.setRule(rule, for: app.id)
                dismiss()
            }
            .buttonStyle(PillButtonStyle(
                fill: hasChanges ? Palette.accent : Palette.toggleOff,
                foreground: hasChanges ? Palette.onAccent : Palette.textSecondary
            ))
            .font(Typo.bodyMedium)
            .keyboardShortcut(.defaultAction)
            .disabled(!hasChanges)
            .help(hasChanges ? "Save these lock options" : "No changes to save")
            .animation(.easeOut(duration: 0.15), value: hasChanges)
        }
    }

    private var lockingSection: some View {
        SettingsSection("Locking") {
            SettingsRow(
                title: "Relock when I leave it",
                subtitle: RelockTimingText.subtitle(effective.relockTiming, appName: app.name)
            ) {
                Picker("Relock when I leave it", selection: ruleBinding(\.relockTiming)) {
                    Text("Same as Settings (\(global.relockTiming.title))").tag(RelockTiming?.none)
                    Divider()
                    ForEach(RelockTiming.choices(including: rule.relockTiming ?? .immediately), id: \.self) {
                        Text($0.title).tag(RelockTiming?.some($0))
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }
            SettingsDivider()
            SettingsRow(
                title: "In full screen",
                subtitle: "How long it stays unlocked after you switch to another desktop."
            ) {
                Picker("In full screen, stays unlocked for", selection: ruleBinding(\.fullScreenUnlockDuration)) {
                    Text("Same as Settings (\(DurationText.text(global.fullScreenUnlockDuration)))")
                        .tag(TimeInterval?.none)
                    Divider()
                    ForEach(fullScreenChoices, id: \.self) {
                        Text(DurationText.text($0)).tag(TimeInterval?.some($0))
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }
        }
    }

    private var unlockingSection: some View {
        SettingsSection("Unlocking") {
            SettingsRow(title: "Unlock with", subtitle: unlockSubtitle) {
                Picker("Unlock with", selection: ruleBinding(\.unlockMethod)) {
                    Text("Same as Settings (\(global.unlockMethod.title))").tag(UnlockMethod?.none)
                    Divider()
                    ForEach(UnlockMethod.allCases, id: \.self) {
                        Text($0.title).tag(UnlockMethod?.some($0))
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Text(rule.isEmpty
                 ? "\(app.name) follows Settings."
                 : "Options set to “Same as Settings” follow Settings.")
                .font(Typo.caption)
                .foregroundStyle(Palette.textSecondary)
            Spacer()
            Button("Use Settings for Everything") { rule = .none }
                .buttonStyle(OutlineButtonStyle())
                .font(Typo.bodyMedium)
                .disabled(rule.isEmpty)
                .opacity(rule.isEmpty ? 0.4 : 1)
        }
        .padding(.horizontal, 4)
    }

    // MARK: - Helpers

    private var fullScreenChoices: [TimeInterval] {
        guard let own = rule.fullScreenUnlockDuration else { return LockSettings.fullScreenDurations }
        return DurationText.choices(LockSettings.fullScreenDurations, including: own)
    }

    private var unlockSubtitle: String {
        switch effective.unlockMethod {
        case .pinOnly:
            "Touch ID isn't offered for \(app.name); type your PIN."
        case .touchIDOrPIN where touchID.isSupported:
            "Your fingerprint, or your PIN."
        case .touchIDOrPIN:
            "This Mac can't use Touch ID, so your PIN is used."
        }
    }

    /// One field of the edited rule. nil puts that field back on Settings.
    private func ruleBinding<Value>(_ field: WritableKeyPath<LockRule, Value>) -> Binding<Value> {
        $rule[dynamicMember: field]
    }
}

/// The explanation under a relock timing picker. nil `appName`: Settings,
/// which speaks about every app.
enum RelockTimingText {
    static func subtitle(_ timing: RelockTiming, appName: String? = nil) -> String {
        switch (timing, appName) {
        case (.immediately, nil):
            "Minimizing, hiding or closing an unlocked app locks it again."
        case (.immediately, let name?):
            "Minimizing, hiding or closing \(name) locks it again."
        case (.after(let seconds), nil):
            "An app you leave locks again after \(DurationText.text(seconds)). Come back sooner and it's still unlocked."
        case (.after(let seconds), let name?):
            "\(name) locks again \(DurationText.text(seconds)) after you leave it. Come back sooner and it's still unlocked."
        case (.onSleepOrLock, nil):
            "Unlocked apps stay unlocked until your Mac sleeps or locks, or the app quits."
        case (.onSleepOrLock, let name?):
            "\(name) stays unlocked until your Mac sleeps or locks, or it quits."
        }
    }
}

#Preview("Lock Options") {
    AppLockOptionsView(app: InstalledApp(
        id: "com.apple.mail",
        name: "Mail",
        url: URL(fileURLWithPath: "/System/Applications/Mail.app")
    ), saved: LockRule(useTouchID: false))
    .environment(AppState.preview(.unlocked))
}
