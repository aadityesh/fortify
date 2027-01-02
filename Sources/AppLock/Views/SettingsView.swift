import SwiftUI

/// The pages of Settings, listed in the sidebar as in System Settings.
enum SettingsPage: String, CaseIterable, Identifiable {
    case general
    case unlocking
    case locking
    case shortcuts
    case lockCard
    case privacy
    case about

    var id: Self { self }

    var title: String {
        switch self {
        case .general: "General"
        case .unlocking: "Touch ID & PIN"
        case .locking: "Locking"
        case .shortcuts: "Shortcuts"
        case .lockCard: "Lock Card"
        case .privacy: "Privacy"
        case .about: "About"
        }
    }

    var summary: String {
        switch self {
        case .general: "Your name, how \(AppInfo.name) looks, how it starts, and updates."
        case .unlocking: "How you unlock your apps, and where a wrong PIN was typed."
        case .locking: "When unlocked apps lock again."
        case .shortcuts: "Keys that lock apps from anywhere on your Mac."
        case .lockCard: "What people see when they open a locked app."
        case .privacy: "Anonymous usage sharing, and exactly what's sent."
        case .about: "Your version, how to reach the developer, and how to support Fortify."
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .unlocking: "touchid"
        case .locking: "lock.fill"
        case .shortcuts: "command"
        case .lockCard: "rectangle.topthird.inset.filled"
        case .privacy: "hand.raised.fill"
        case .about: "heart.fill"
        }
    }

    /// The icon tile's color, the same in light and dark like System Settings.
    var tint: UInt32 {
        switch self {
        case .general: 0x8E8E93
        case .unlocking: 0xFF453A
        case .locking: 0x30A14E
        case .shortcuts: 0x5E5CE6
        case .lockCard: 0xFF9F0A
        case .privacy: 0x0A84FF
        case .about: 0xFF375F
        }
    }
}

/// Settings fill the main window: pages on the left, the chosen page's
/// settings on the right.
struct SettingsView: View {
    @Environment(AppState.self) private var state

    @AppStorage("settingsPage") private var page: SettingsPage = .general
    @State private var hoveredPage: SettingsPage?
    @State private var startAtLogin = LoginItem.isEnabled
    @State private var loginMessage: String?
    @State private var changingPIN = false
    @State private var showingTelemetryDetails = false
    @State private var pinChanged = false
    @State private var hasAccessibility = AppHider.hasAccessibility
    /// Read on open and when the app comes back, not per redraw (it asks coreauthd).
    @State private var touchID = Biometrics.status
    @State private var shortcutMessage: String?
    @State private var lockAllMessage: String?
    @State private var pictureMessage: String?
    /// Showing the minutes field: chosen "Custom…", or a time not in the menu.
    @State private var customAway = false
    private static let customTag: TimeInterval = -1
    static let sidebarWidth: CGFloat = 210

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: Self.sidebarWidth)
                .frame(maxHeight: .infinity)
                .background(Palette.surfaceMuted)
            Rectangle()
                .fill(Palette.border)
                .frame(width: 1)
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea()
        .background(Palette.background)
        .foregroundStyle(Palette.textPrimary)
        .onAppear {
            // The hidden app list may still hold the keyboard; don't type into it.
            NSApp.keyWindow?.makeFirstResponder(nil)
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
        .onChange(of: page) {
            changingPIN = false
            pinChanged = false
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                profile
                    .padding(.bottom, 14)
                if let version = updater.availableVersion {
                    notice("Update to \(version)", count: 1,
                           help: "See what's new in \(AppInfo.name) \(version) and install it.") {
                        updater.checkForUpdates()
                    }
                    .padding(.bottom, hasAccessibility ? 12 : 4)
                }
                if !hasAccessibility {
                    notice("Accessibility is off", count: 1,
                           help: "Some locked apps may stay visible behind the lock until you allow it.") {
                        AppHider.requestAccessibility()
                    }
                    .padding(.bottom, 12)
                }
                ForEach(SettingsPage.allCases) { sidebarItem($0) }
            }
            .padding(.horizontal, 10)
            // Clear of the window's close, minimize and zoom buttons.
            .padding(.top, 44)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.never)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Settings pages")
    }

    /// Who's using Fortify, where System Settings shows the account.
    private var profile: some View {
        let name = state.userName.trimmingCharacters(in: .whitespaces)
        return HStack(spacing: 10) {
            if let initial = name.first {
                Text(String(initial).uppercased())
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.onAccent)
                    .frame(width: 36, height: 36)
                    .background(Palette.accent, in: Circle())
            } else {
                BrandMark(size: 36)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(name.isEmpty ? AppInfo.name : name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Text(name.isEmpty ? versionText : AppInfo.name)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 6)
        .accessibilityElement(children: .combine)
    }

    private var updater: Updater { .shared }

    private var updateSubtitle: String {
        if let version = updater.availableVersion { return "\(AppInfo.name) \(version) is available." }
        guard let last = updater.lastCheck else { return "Up to date." }
        return "Up to date. Checked \(last.formatted(.relative(presentation: .named)))."
    }

    private var versionText: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return version.map { "Version \($0)" } ?? "Settings"
    }

    /// Something that needs you, with a red count, like "Software Update Available".
    private func notice(_ title: String, count: Int, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                CountBadge(count: count)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityHint(help)
    }

    private func sidebarItem(_ item: SettingsPage) -> some View {
        let selected = item == page
        let badge = item == .unlocking ? state.store.failedUnlocks.count : 0
        return Button { page = item } label: {
            HStack(spacing: 9) {
                SettingsIcon(page: item, size: 22)
                Text(item.title)
                    .font(Typo.body)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if badge > 0 { CountBadge(count: badge) }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .foregroundStyle(selected ? Palette.onAccent : Palette.textPrimary)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(selected ? Palette.accent : hoveredPage == item ? Palette.border : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hoveredPage = item } else if hoveredPage == item { hoveredPage = nil }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(badge > 0 ? Plural.count(badge, "wrong PIN attempt") : "")
    }

    // MARK: - Detail

    private var detail: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button(changingPIN ? "Cancel" : "Done") {
                    if changingPIN { changingPIN = false } else { state.showSettings = false }
                }
                .buttonStyle(OutlineButtonStyle())
                .font(Typo.bodyMedium)
                .keyboardShortcut(.cancelAction)
                .help(changingPIN ? "Keep your current PIN" : "Back to your apps (esc)")
            }
            .padding(.top, 12)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)

            if changingPIN {
                changePIN
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header(page)
                        pageContent
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.automatic)
                .id(page)
            }
        }
    }

    private var changePIN: some View {
        PinCreationFlow(
            createTitle: "New PIN",
            createSubtitle: "Choose 4 or 6 digits, or letters and numbers.",
            onComplete: { pin in
                state.store.setPIN(pin)
                Telemetry.shared.count(.pinChanged)
                pinChanged = true
                changingPIN = false
            }
        )
        .frame(height: 380)
        .padding(24)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// The page's icon, name and what it's for, as at the top of a System Settings page.
    private func header(_ item: SettingsPage) -> some View {
        VStack(spacing: 8) {
            SettingsIcon(page: item, size: 52)
            Text(item.title)
                .font(.system(size: 22, weight: .bold))
            Text(item.summary)
                .font(Typo.body)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .padding(.horizontal, 24)
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var pageContent: some View {
        switch page {
        case .general: generalPage
        case .unlocking: unlockingPage
        case .locking: lockingPage
        case .shortcuts: shortcutsPage
        case .lockCard: lockCardPage
        case .privacy: privacyPage
        case .about: aboutPage
        }
    }

    // MARK: - Pages

    @ViewBuilder private var generalPage: some View {
        @Bindable var state = state
        group {
            row(title: "Your name", subtitle: state.userName.isEmpty
                ? "Add your name and \(AppInfo.name) greets you with it."
                : "\(AppInfo.name) greets you as \(state.userName).") {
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
        }
        group {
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
        if updater.isAvailable {
            @Bindable var updater = updater
            group {
                row(title: "Version \(Updater.currentVersion)", subtitle: updateSubtitle) {
                    if updater.availableVersion != nil {
                        Button("Update") { updater.checkForUpdates() }
                            .buttonStyle(PillButtonStyle())
                            .font(Typo.bodyMedium)
                    } else {
                        Button(updater.isChecking ? "Checking…" : "Check Now") { updater.checkForUpdates() }
                            .buttonStyle(OutlineButtonStyle())
                            .font(Typo.bodyMedium)
                            .disabled(updater.isChecking)
                    }
                }
                divider
                row(title: "Check for updates automatically",
                    subtitle: "Once a day. Nothing installs until you choose Update.") {
                    Toggle("Check for updates automatically", isOn: $updater.checksAutomatically)
                        .labelsHidden()
                        .toggleStyle(GreenToggleStyle())
                }
            }
        }
        group {
            row(title: "Quit \(AppInfo.name)", subtitle: "Locked apps aren't protected while \(AppInfo.name) is closed.") {
                Button("Quit", role: .destructive) { state.quit() }
                    .buttonStyle(OutlineButtonStyle(foreground: Palette.danger))
                    .font(Typo.bodyMedium)
            }
        }
    }

    @ViewBuilder private var unlockingPage: some View {
        @Bindable var store = state.store
        group {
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
        }
        group {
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

    @ViewBuilder private var lockingPage: some View {
        @Bindable var store = state.store
        if !hasAccessibility {
            group {
                row(
                    title: "Accessibility is off",
                    subtitle: "Some locked apps may stay visible behind the lock until you allow it."
                ) {
                    Button("Allow") { AppHider.requestAccessibility() }
                        .buttonStyle(OutlineButtonStyle(foreground: Palette.danger))
                        .font(Typo.bodyMedium)
                }
            }
        }
        group {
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
        }
    }

    @ViewBuilder private var shortcutsPage: some View {
        @Bindable var store = state.store
        group {
            row(title: "Lock app", subtitle: shortcutSubtitle) {
                ShortcutRecorder(
                    shortcut: $store.lockShortcut,
                    message: $shortcutMessage,
                    name: "Lock app shortcut",
                    conflict: { $0.sameKeys(as: state.store.lockAllShortcut) ? "That's the Lock All shortcut. Choose another." : nil },
                    onRecording: { state.store.onRecordingShortcut($0) }
                )
            }
            divider
            row(title: "Lock all", subtitle: lockAllSubtitle) {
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

    @ViewBuilder private var lockCardPage: some View {
        @Bindable var store = state.store
        let note = LockCard.cleaned(store.cardMessage)
        group {
            LockCardPreview(
                showsApp: store.cardShowsApp,
                note: note.isEmpty ? nil : note,
                background: store.cardBackground,
                image: store.cardBackgroundImage,
                imageDim: store.cardImageDim,
                textStyle: store.cardTextStyle,
                size: store.cardSize
            )
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first else { return false }
                usePicture(url)
                return true
            }
            divider
            row(title: "Preview", subtitle: "Shows the card in the notch, as it opens over a locked app. Press esc to close it.") {
                Button {
                    state.onPreviewLockCard?()
                } label: {
                    Label("Preview", systemImage: "play.fill")
                }
                .buttonStyle(OutlineButtonStyle())
                .font(Typo.bodyMedium)
                .fixedSize()
                .help("Show the lock card in the notch")
            }
            divider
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
                    .frame(width: 200)
                    .onChange(of: store.cardMessage) { _, text in
                        if text.count > LockCard.messageLimit {
                            store.cardMessage = String(text.prefix(LockCard.messageLimit))
                        }
                    }
                    .onSubmit { store.cardMessage = LockCard.cleaned(store.cardMessage) }
            }
            divider
            row(title: "Size", subtitle: cardSizeSubtitle(store.cardSize)) {
                Picker("Size", selection: $store.cardSize.animation(.spring(response: 0.35, dampingFraction: 0.85))) {
                    ForEach(LockCard.CardSize.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }
        }
        group {
            row(title: "Background", subtitle: backgroundSubtitle(store.cardBackground)) {
                CardBackgroundSwatches(background: $store.cardBackground, image: store.cardBackgroundImage)
            }
            if store.cardBackground != .standard {
                divider
                row(title: "Text color", subtitle: textStyleSubtitle(store.cardTextStyle), warning: textIsHardToRead) {
                    Picker("Text color", selection: $store.cardTextStyle) {
                        ForEach(LockCard.TextStyle.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
            }
            divider
            let recommended = NotchGeometry.recommendedPicturePixels(for: store.cardSize)
            row(title: "Picture", subtitle: pictureMessage ?? (store.cardBackgroundImage == nil
                ? "Best at \(recommended.width) × \(recommended.height) pixels or larger. Choose one, or drop it on the preview."
                : "Darkened a little so the text stays readable."),
                warning: pictureIsSmall(recommended: recommended)) {
                HStack(spacing: 8) {
                    if store.cardBackgroundImage != nil {
                        Button("Remove") {
                            pictureMessage = nil
                            store.removeCardBackgroundImage()
                        }
                        .buttonStyle(OutlineButtonStyle(foreground: Palette.danger))
                        .font(Typo.bodyMedium)
                    }
                    Button(store.cardBackgroundImage == nil ? "Choose…" : "Change…") {
                        chooseCardPicture(recommended: recommended, usePicture)
                    }
                    .buttonStyle(OutlineButtonStyle())
                    .font(Typo.bodyMedium)
                }
                .fixedSize()
            }
            if store.cardBackground == .image, store.cardBackgroundImage != nil {
                divider
                row(title: "Dim picture", subtitle: "Darker keeps the text readable on bright, busy pictures.") {
                    HStack(spacing: 10) {
                        Slider(value: $store.cardImageDim, in: LockCard.imageDimRange)
                            .tint(Palette.accent)
                            .frame(width: 150)
                            .accessibilityLabel("Dim picture")
                            .accessibilityValue("\(Int((store.cardImageDim * 100).rounded())) percent")
                        Text("\(Int((store.cardImageDim * 100).rounded()))%")
                            .font(Typo.caption)
                            .monospacedDigit()
                            .foregroundStyle(Palette.textSecondary)
                            .frame(width: 32, alignment: .trailing)
                    }
                }
            }
        }
    }

    static let supportEmail = "support@getfortify.app"
    static let developerHandle = "mambacodes"
    private static let links = (
        email: URL(string: "mailto:support@getfortify.app")!,
        developer: URL(string: "https://x.com/mambacodes")!,
        website: URL(string: "https://getfortify.app")!,
        source: URL(string: "https://github.com/aadityesh/fortify")!
    )

    @ViewBuilder private var aboutPage: some View {
        group {
            HStack(spacing: 14) {
                BrandMark(size: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(AppInfo.name)
                        .font(.system(size: 15, weight: .semibold))
                    Text(fullVersionText)
                        .font(Typo.body)
                        .foregroundStyle(Palette.textSecondary)
                        .textSelection(.enabled)
                    Text("Free and open source, under the MIT License.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .accessibilityElement(children: .combine)
        }
        group {
            row(title: "Support Fortify",
                subtitle: "Fortify is free, with no ads or subscription. A one-time payment, from $3, keeps new versions coming.") {
                SupportButton()
                    .font(Typo.bodyMedium)
            }
            divider
            row(title: "Email", subtitle: Self.supportEmail) {
                linkButton("Write", to: Self.links.email, help: "Opens a new email to \(Self.supportEmail)")
            }
            divider
            row(title: "Developer", subtitle: "@\(Self.developerHandle) on X") {
                linkButton("Follow", to: Self.links.developer, help: "Opens x.com/\(Self.developerHandle)")
            }
        }
        group {
            row(title: "Website", subtitle: "getfortify.app") {
                linkButton("Open", to: Self.links.website, help: "Opens getfortify.app")
            }
            divider
            row(title: "Source code", subtitle: "Read the code, report a bug or suggest a feature on GitHub.") {
                linkButton("GitHub", to: Self.links.source, help: "Opens github.com/aadityesh/fortify")
            }
        }
    }

    private func linkButton(_ title: String, to url: URL, help: String) -> some View {
        Button {
            NSWorkspace.shared.open(url)
        } label: {
            HStack(spacing: 5) {
                Text(title)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9.5, weight: .bold))
            }
        }
        .buttonStyle(OutlineButtonStyle())
        .font(Typo.bodyMedium)
        .help(help)
    }

    /// "Version 2.0.0 (3)".
    private var fullVersionText: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return "Version \(Updater.currentVersion)" + (build.map { " (\($0))" } ?? "")
    }

    @ViewBuilder private var privacyPage: some View {
        let telemetry = Telemetry.shared
        group {
            row(title: "Share anonymous usage", subtitle: telemetry.isEnabled
                ? "Once a day: which features you use and how often. Never which apps you lock, your name or your PIN."
                : "Off. Nothing is counted or sent.") {
                Toggle("Share anonymous usage", isOn: Binding(
                    get: { telemetry.isEnabled },
                    set: { telemetry.setEnabled($0) }
                ))
                .labelsHidden()
                .toggleStyle(GreenToggleStyle())
            }
            divider
            row(title: "What's sent", subtitle: "Every field in a report, and what never leaves your Mac.") {
                Button("View") { showingTelemetryDetails = true }
                    .buttonStyle(OutlineButtonStyle())
                    .font(Typo.bodyMedium)
            }
        }
        .sheet(isPresented: $showingTelemetryDetails) { TelemetryDetailsView(telemetry: telemetry) }
    }

    // MARK: - Text

    private func textStyleSubtitle(_ style: LockCard.TextStyle) -> String {
        switch style {
        case .auto: "Light or dark, whichever reads better."
        case .light: "Always light, for dark backgrounds."
        case .dark: "Always dark, for light backgrounds."
        }
    }

    private func cardSizeSubtitle(_ size: LockCard.CardSize) -> String {
        switch size {
        case .standard: "How big the card grows out of the notch."
        case .small: "A smaller card, for a quieter look."
        case .medium: "A little bigger than Default."
        case .large: "The biggest card, easiest to read."
        }
    }

    private func usePicture(_ url: URL) {
        do {
            try state.store.setCardBackgroundImage(from: url)
            pictureMessage = nil
        } catch {
            pictureMessage = error.localizedDescription
        }
    }

    private func backgroundSubtitle(_ background: LockCard.Background) -> String {
        switch background {
        case .standard: "Follows light and dark mode."
        case .color: state.store.cardTextStyle == .auto
            ? "Text turns light or dark to stay readable."
            : "Text color is set below."
        case .image: "Your picture."
        }
    }

    /// The chosen picture has fewer pixels than the card shows, so it looks soft.
    private func pictureIsSmall(recommended: (width: Int, height: Int)) -> String? {
        guard let image = state.store.cardBackgroundImage else { return nil }
        let pixels = CardBackgroundImage.pixelSize(of: image)
        guard LockCard.pictureIsSmall(pixels: pixels, recommended: recommended) else { return nil }
        return "This picture is \(Int(pixels.width)) × \(Int(pixels.height)) pixels, so it may look soft. Use \(recommended.width) × \(recommended.height) or larger."
    }

    /// Forced Light or Dark text that can't be read on the chosen color or picture.
    private var textIsHardToRead: String? {
        let store = state.store
        let pictureColor = store.cardBackground == .image
            ? store.cardBackgroundImage.flatMap { CardBackgroundImage.averageColor(of: $0, aspect: LockCard.cardAspect) }
            : nil
        guard LockCard.isHardToRead(
            style: store.cardTextStyle, background: store.cardBackground,
            pictureColor: pictureColor, imageDim: store.cardImageDim
        ) else { return nil }
        return "Hard to read on this background. Choose Auto."
    }

    private var messageExample: String {
        let name = state.userName.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Ask me before opening" : "Ask \(name) before opening"
    }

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
        return "After \(DurationText.text(seconds)) with no keyboard, mouse or trackpad use, every unlocked app and \(AppInfo.name) lock again. A call using the camera or microphone counts as being here."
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

    /// A rounded group of rows, untitled as in System Settings.
    private func group<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .card()
    }

    private var divider: some View { SettingsDivider() }

    private func row<Accessory: View>(
        title: String,
        subtitle: String,
        warning: String? = nil,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        SettingsRow(title: title, subtitle: subtitle, warning: warning, accessory: accessory)
    }
}

/// A page's symbol on a colored rounded tile, as in System Settings.
struct SettingsIcon: View {
    let page: SettingsPage
    var size: CGFloat = 22

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
            .fill(Color.hex(page.tint).gradient)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: page.symbol)
                    .font(.system(size: size * 0.52, weight: .semibold))
                    .foregroundStyle(.white)
            )
            .accessibilityHidden(true)
    }
}

/// A red count, as on System Settings' "Software Update Available".
private struct CountBadge: View {
    let count: Int

    var body: some View {
        Text("\(count)")
            .font(.system(size: 11, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 5)
            .frame(minWidth: 18, minHeight: 18)
            .background(Color.hex(0xFF453A), in: Capsule())
            .accessibilityHidden(true)
    }
}

#Preview("Settings · Light") {
    SettingsView()
        .environment(AppState.preview(.unlocked))
        .frame(width: 760, height: 680)
        .preferredColorScheme(.light)
}

#Preview("Settings · Dark") {
    SettingsView()
        .environment(AppState.preview(.unlocked))
        .frame(width: 760, height: 680)
        .preferredColorScheme(.dark)
}
