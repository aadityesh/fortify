import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    @State private var startAtLogin = LoginItem.isEnabled
    @State private var loginMessage: String?
    @State private var changingPIN = false
    @State private var pinChanged = false
    @State private var hasAccessibility = AppHider.hasAccessibility
    /// Read on open and when the app comes back, not per redraw (it asks coreauthd).
    @State private var touchID = Biometrics.status
    @State private var shortcutMessage: String?
    @State private var lockAllMessage: String?
    /// Showing the minutes field: chosen "Custom…", or a time not in the menu.
    @State private var customAway = false
    private static let customTag: TimeInterval = -1

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(changingPIN ? "Change PIN" : "Settings")
                    .font(Typo.display(28))
                Spacer()
                Button(changingPIN ? "Cancel" : "Done") {
                    if changingPIN { changingPIN = false } else { dismiss() }
                }
                .buttonStyle(OutlineButtonStyle())
                .font(Typo.bodyMedium)
                .keyboardShortcut(.cancelAction)
            }
            .padding(.bottom, 20)

            if changingPIN {
                PinCreationFlow(
                    createTitle: "New PIN",
                    createSubtitle: "Choose 4 or 6 digits, or letters and numbers.",
                    onComplete: { pin in
                        state.store.setPIN(pin)
                        pinChanged = true
                        changingPIN = false
                    }
                )
                .frame(height: 380)
                .padding(.vertical, 12)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        if !hasAccessibility { accessibilityWarning }
                        unlockingSection
                        lockingSection
                        lockCardSection
                        generalSection
                        quitFooter
                    }
                }
                .scrollIndicators(.automatic)
            }
        }
        .padding(24)
        .frame(width: 600, height: 640)
        .background(Palette.background)
        .foregroundStyle(Palette.textPrimary)
        .onAppear {
            refreshLoginMessage()
            customAway = !AwayLock.isPreset(state.store.awayLockAfter)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            hasAccessibility = AppHider.hasAccessibility
            touchID = Biometrics.status
        }
        .onChange(of: startAtLogin) { _, enabled in
            if let error = LoginItem.setEnabled(enabled) {
                loginMessage = "Couldn't update: \(error)"
                startAtLogin = LoginItem.isEnabled
            } else {
                refreshLoginMessage()
            }
        }
    }

    // MARK: - Sections

    /// Only shown when it's missing: with it allowed there's nothing to do.
    private var accessibilityWarning: some View {
        row(
            title: "Accessibility is off",
            subtitle: "Some locked apps may stay visible behind the lock until you allow it."
        ) {
            Button("Allow") { AppHider.requestAccessibility() }
                .buttonStyle(OutlineButtonStyle(foreground: Palette.danger))
                .font(Typo.bodyMedium)
        }
        .card()
    }

    private var unlockingSection: some View {
        @Bindable var store = state.store
        return section("Unlocking") {
            row(title: "Touch ID", subtitle: touchIDSubtitle) {
                Toggle("Touch ID", isOn: $store.useTouchID)
                    .labelsHidden()
                    .toggleStyle(GreenToggleStyle())
                    .disabled(!touchID.isSupported)
                    .opacity(touchID.isSupported ? 1 : 0.4)
            }
            divider
            row(title: "PIN", subtitle: pinChanged ? "PIN updated."
                : Passcode.summary(length: store.pinLength, letters: store.pinHasLetters) + ".") {
                Button("Change PIN") { changingPIN = true }
                    .buttonStyle(OutlineButtonStyle())
                    .font(Typo.bodyMedium)
            }
            divider
            row(title: "Wrong PIN attempts", subtitle: attemptsSubtitle(store.failedUnlocks.count)) {
                if !store.failedUnlocks.isEmpty {
                    Button("Clear") { store.clearFailedUnlocks() }
                        .buttonStyle(OutlineButtonStyle())
                        .font(Typo.bodyMedium)
                }
            }
            if !store.failedUnlocks.isEmpty {
                attemptList(store.failedUnlocks)
            }
        }
    }

    private func attemptsSubtitle(_ count: Int) -> String {
        switch count {
        case 0: "None. A wrong PIN typed on the lock card or here shows up here."
        case 1: "1 recently. After 5 in a row, unlocking pauses."
        default: "\(count) recently. After 5 in a row, unlocking pauses."
        }
    }

    /// Newest first: where the PIN was typed, and when.
    private func attemptList(_ attempts: [FailedUnlock]) -> some View {
        VStack(spacing: 6) {
            ForEach(attempts) { attempt in
                HStack {
                    Text(attempt.app)
                        .lineLimit(1)
                    Spacer(minLength: 12)
                    Text(attempt.date, format: .dateTime.month(.abbreviated).day().hour().minute())
                        .foregroundStyle(Palette.textSecondary)
                        .monospacedDigit()
                }
                .font(Typo.caption)
            }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 14)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Wrong PIN attempts")
    }

    private var lockingSection: some View {
        @Bindable var store = state.store
        return section("Locking") {
            row(title: "Lock when I leave an app", subtitle: leaveSubtitle(store.relockWhenLeaving)) {
                Toggle("Lock when I leave an app", isOn: $store.relockWhenLeaving)
                    .labelsHidden()
                    .toggleStyle(GreenToggleStyle())
            }
            divider
            row(title: "Lock when I'm away", subtitle: awaySubtitle(store.awayLockAfter)) {
                HStack(spacing: 8) {
                    if customAway {
                        TextField("Minutes", value: customAwayMinutes, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 56)
                            .help("1 to \(AwayLock.customMinutes.upperBound) minutes")
                        Text("min")
                            .font(Typo.body)
                            .foregroundStyle(Palette.textSecondary)
                            .fixedSize()
                    }
                    Picker("Lock when I'm away", selection: awayChoice) {
                        ForEach(AwayLock.presets, id: \.self) { Text(AwayLock.title($0)).tag($0) }
                        Divider()
                        Text("Custom…").tag(Self.customTag)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                .fixedSize()
            }
            divider
            row(title: "Lock app shortcut", subtitle: shortcutSubtitle) {
                ShortcutRecorder(
                    shortcut: $store.lockShortcut,
                    message: $shortcutMessage,
                    name: "Lock app shortcut",
                    conflict: { $0.sameKeys(as: state.store.lockAllShortcut) ? "That's the Lock All shortcut. Choose another." : nil },
                    onRecording: { state.store.onRecordingShortcut($0) }
                )
            }
            divider
            row(title: "Lock all shortcut", subtitle: lockAllSubtitle) {
                ShortcutRecorder(
                    shortcut: $store.lockAllShortcut,
                    message: $lockAllMessage,
                    name: "Lock all shortcut",
                    conflict: { $0.sameKeys(as: state.store.lockShortcut) ? "That's the Lock app shortcut. Choose another." : nil },
                    onRecording: { state.store.onRecordingShortcut($0) }
                )
            }
        }
    }

    private var lockCardSection: some View {
        @Bindable var store = state.store
        return section("Lock card") {
            row(title: "Show the app's name and icon", subtitle: store.cardShowsApp
                ? "The card says which app is locked."
                : "The card says \u{201C}This app is locked\u{201D}, so people nearby can't see which app.") {
                Toggle("Show the app's name and icon", isOn: $store.cardShowsApp)
                    .labelsHidden()
                    .toggleStyle(GreenToggleStyle())
            }
            divider
            row(title: "Message", subtitle: "Shown on the card instead of \u{201C}Unlock to open it\u{201D}. Leave empty for none.") {
                TextField(messageExample, text: $store.cardMessage)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 220)
                    .onChange(of: store.cardMessage) { _, text in
                        if text.count > LockCard.messageLimit {
                            store.cardMessage = String(text.prefix(LockCard.messageLimit))
                        }
                    }
                    .onSubmit { store.cardMessage = LockCard.cleaned(store.cardMessage) }
            }
        }
    }

    private var messageExample: String {
        let name = state.userName.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Ask me before opening" : "Ask \(name) before opening"
    }

    private var generalSection: some View {
        @Bindable var state = state
        return section("General") {
            row(title: "Your name", subtitle: state.userName.isEmpty
                ? "Add your name and Fortify greets you with it."
                : "Fortify greets you as \(state.userName).") {
                TextField("Your name", text: $state.userName)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 180)
                    .onSubmit { state.userName = state.userName.trimmingCharacters(in: .whitespacesAndNewlines) }
            }
            divider
            row(title: "Appearance", subtitle: appearanceSubtitle) {
                Picker("Appearance", selection: $state.theme) {
                    ForEach(ThemePreference.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }
            divider
            row(title: "Start at login", subtitle: loginMessage ?? "Your apps are locked from the moment you sign in.") {
                Toggle("Start at login", isOn: $startAtLogin)
                    .labelsHidden()
                    .toggleStyle(GreenToggleStyle())
            }
            divider
            row(title: "Menu bar icon", subtitle: "Open \(AppInfo.name) or lock all apps from the menu bar.") {
                Toggle("Menu bar icon", isOn: $state.showMenuBarIcon)
                    .labelsHidden()
                    .toggleStyle(GreenToggleStyle())
            }
        }
    }

    private var quitFooter: some View {
        HStack(spacing: 12) {
            Text("Locked apps aren't protected while \(AppInfo.name) is closed.")
                .font(Typo.caption)
                .foregroundStyle(Palette.textSecondary)
            Spacer()
            Button("Quit \(AppInfo.name)", role: .destructive) { state.quit() }
                .buttonStyle(OutlineButtonStyle(foreground: Palette.danger))
                .font(Typo.bodyMedium)
        }
        .padding(.horizontal, 4)
    }

    // MARK: - Text

    private var touchIDSubtitle: String {
        switch touchID {
        case .ready:
            "Unlock with your fingerprint. Your PIN always works too."
        case .unavailableNow:
            "Can't be used right now (for example, the lid is closed). Your PIN works instead."
        case .notEnrolled:
            "Add a fingerprint in System Settings → Touch ID & Password first."
        case .unsupported:
            "This Mac doesn't have Touch ID. Your PIN is used instead."
        }
    }

    private var shortcutSubtitle: String {
        if let shortcutMessage { return shortcutMessage }
        guard let shortcut = state.store.lockShortcut else {
            return "Off. Click to choose one."
        }
        if state.store.lockShortcutRefused {
            return "Another app is using \(shortcut.display). Click to choose another."
        }
        return "Locks the app you're in and takes you back to the one before."
    }

    private var lockAllSubtitle: String {
        if let lockAllMessage { return lockAllMessage }
        guard let shortcut = state.store.lockAllShortcut else {
            return "Off. Click to choose one."
        }
        if state.store.lockAllShortcutRefused {
            return "Another app is using \(shortcut.display). Click to choose another."
        }
        return "Locks every protected app and \(AppInfo.name), from anywhere."
    }

    private func leaveSubtitle(_ on: Bool) -> String {
        on ? "Minimizing, hiding or closing an unlocked app locks it again. Switching apps doesn't."
           : "Unlocked apps stay unlocked until you're away, the Mac sleeps, or they quit."
    }

    private func awaySubtitle(_ seconds: TimeInterval) -> String {
        guard seconds > 0 else {
            return "Unlocked apps stay unlocked however long you're away from your Mac."
        }
        return "After \(DurationText.text(seconds)) with no keyboard, mouse or trackpad use, every unlocked app and \(AppInfo.name) lock again."
    }

    // MARK: - Away time

    /// The menu's choice: a preset, or "Custom…" while the minutes field shows.
    private var awayChoice: Binding<TimeInterval> {
        Binding(
            get: { customAway ? Self.customTag : state.store.awayLockAfter },
            set: { choice in
                if choice == Self.customTag {
                    customAway = true
                    // Start the field from the current time; "Never" has none.
                    if state.store.awayLockAfter == 0 { state.store.awayLockAfter = AwayLock.standard }
                } else {
                    customAway = false
                    state.store.awayLockAfter = choice
                }
            }
        )
    }

    /// The typed minutes, kept between 1 minute and a day.
    private var customAwayMinutes: Binding<Int> {
        Binding(
            get: { Int(state.store.awayLockAfter / 60) },
            set: { state.store.awayLockAfter = AwayLock.customSeconds(minutes: $0) }
        )
    }

    private var appearanceSubtitle: String {
        switch state.theme {
        case .system: "Matches your Mac's light or dark setting."
        case .light: "Always light, whatever your Mac uses."
        case .dark: "Always dark, whatever your Mac uses."
        }
    }

    private func refreshLoginMessage() {
        loginMessage = LoginItem.needsApproval
            ? "Approve \(AppInfo.name) in System Settings → General → Login Items."
            : nil
    }

    // MARK: - Layout

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        SettingsSection(title, content: content)
    }

    private var divider: some View { SettingsDivider() }

    private func row<Accessory: View>(
        title: String,
        subtitle: String,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        SettingsRow(title: title, subtitle: subtitle, accessory: accessory)
    }
}

#Preview("Settings · Light") {
    SettingsView()
        .environment(AppState.preview(.unlocked))
        .preferredColorScheme(.light)
}

#Preview("Settings · Dark") {
    SettingsView()
        .environment(AppState.preview(.unlocked))
        .preferredColorScheme(.dark)
}
