import SwiftUI

/// First onboarding step: what Fortify should call you. Optional.
struct NameStepView: View {
    @Environment(AppState.self) private var state
    @State private var name = ""
    @FocusState private var focused: Bool

    private static let maxLength = 40
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 18) {
            BrandMark(size: 52)
                .padding(.bottom, 4)

            VStack(spacing: 8) {
                Text("What's your name?")
                    .font(Typo.display(34))
                Text("Fortify uses it to greet you. You can change it any time in Settings.")
                    .font(Typo.body)
                    .foregroundStyle(Palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            TextField("Your name", text: $name)
                .textFieldStyle(.plain)
                .font(.system(size: 17, weight: .medium))
                .multilineTextAlignment(.center)
                .focused($focused)
                .onSubmit(submit)
                .padding(.horizontal, 14)
                .frame(width: 280, height: 44)
                .card(radius: 12)
                .onChange(of: name) { _, value in
                    if value.count > Self.maxLength { name = String(value.prefix(Self.maxLength)) }
                }
                .padding(.top, 6)

            Button("Continue", action: submit)
                .buttonStyle(PillButtonStyle())
                .font(Typo.bodyMedium)
                .disabled(trimmed.isEmpty)
                .opacity(trimmed.isEmpty ? 0.45 : 1)
                .animation(.easeOut(duration: 0.15), value: trimmed.isEmpty)

            Button("Skip for now") { state.completeNameStep("") }
                .buttonStyle(.plain)
                .font(Typo.caption)
                .foregroundStyle(Palette.textSecondary)
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) {
            // Clear the window's traffic lights, like the PIN step.
            ThemeToggle().padding(EdgeInsets(top: 38, leading: 18, bottom: 0, trailing: 18))
        }
        .onAppear {
            name = state.userName
            focused = true
        }
    }

    private func submit() {
        guard !trimmed.isEmpty else { return }
        state.completeNameStep(trimmed)
    }
}

/// First-run screen: create the PIN and choose whether to use Touch ID.
struct SetupPinView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var store = state.store

        PinCreationFlow(
            createTitle: state.userName.isEmpty ? "Create a PIN" : "Hi \(state.userName), create a PIN",
            createSubtitle: "You'll use it, or Touch ID, to open Fortify and any app you lock.",
            showsMark: true,
            // Clear the window's traffic lights.
            barInsets: EdgeInsets(top: 38, leading: 18, bottom: 0, trailing: 18),
            trailingBarItem: AnyView(ThemeToggle()),
            footer: Biometrics.isSupported ? AnyView(TouchIDToggleRow(isOn: $store.useTouchID)) : nil,
            onComplete: { state.completeSetup(pin: $0) }
        )
    }
}

/// Forgot PIN: shown after the Mac password confirmed it's the owner.
struct ResetPinView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        PinCreationFlow(
            createTitle: "Choose a new PIN",
            createSubtitle: "Your Mac password confirmed it's you. Your locked apps stay locked with the new PIN.",
            showsMark: true,
            barInsets: EdgeInsets(top: 38, leading: 18, bottom: 0, trailing: 18),
            trailingBarItem: AnyView(
                Button("Cancel") { state.lock(reason: "PIN reset cancelled") }
                    .buttonStyle(.plain)
                    .font(Typo.bodyMedium)
                    .foregroundStyle(Palette.textSecondary)
            ),
            onComplete: { state.completePINReset(pin: $0) }
        )
    }
}

/// "Use Touch ID" row shown under the PIN on onboarding.
private struct TouchIDToggleRow: View {
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "touchid")
                .font(.system(size: 18))
                .foregroundStyle(Palette.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("Use Touch ID")
                    .font(Typo.bodyMedium)
                Text("Unlock with your fingerprint. Your PIN always works too.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
            Spacer(minLength: 12)
            Toggle("Use Touch ID", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(GreenToggleStyle())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .card(radius: 12)
    }
}

/// Enter a new PIN, then confirm it. Shared by onboarding and Settings → Change PIN.
/// Fills its container; the back arrow and theme control sit in the top corners.
struct PinCreationFlow: View {
    let createTitle: String
    let createSubtitle: String
    var showsMark = false
    var barInsets = EdgeInsets()
    var trailingBarItem: AnyView?
    /// Shown under the Continue button on the first step.
    var footer: AnyView?
    let onComplete: (String) -> Void

    private enum Step { case create, confirm }

    private enum Kind: CaseIterable {
        case four, six, passcode

        var label: String {
            switch self {
            case .four: "4 digits"
            case .six: "6 digits"
            case .passcode: "Letters & numbers"
            }
        }

        /// The most characters it takes; a passcode may be shorter.
        var length: Int {
            switch self {
            case .four: 4
            case .six: 6
            case .passcode: Passcode.maxLength
            }
        }
    }

    @State private var step = Step.create
    @State private var kind = Kind.four
    @State private var pin = ""
    @State private var first = ""
    @State private var error: String?
    @State private var attempts = 0

    private var currentLength: Int { step == .create ? kind.length : first.count }
    /// Choosing a passcode: any length from 6 to 12, finished with Return.
    private var choosingPasscode: Bool { step == .create && kind == .passcode }
    private var typesLetters: Bool { choosingPasscode || Passcode.hasLetters(first) }
    private var canContinue: Bool { canSubmit(pin) }

    private func canSubmit(_ value: String) -> Bool {
        choosingPasscode ? Passcode.isValid(value) : value.count == currentLength
    }

    var body: some View {
        VStack(spacing: 18) {
            if showsMark {
                BrandMark(size: 52)
                    .padding(.bottom, 4)
            }

            VStack(spacing: 8) {
                Text(step == .create ? createTitle : "Confirm your PIN")
                    .font(Typo.display(34))
                Text(step == .create ? createSubtitle
                     : typesLetters ? "Type the same letters and numbers again."
                     : "Type the same \(first.count) digits again.")
                    .font(Typo.body)
                    .foregroundStyle(Palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if step == .create {
                SegmentedPills(options: Kind.allCases, selection: $kind, title: \.label)
            }

            PinEntryField(pin: $pin, length: currentLength, attempts: attempts,
                          letters: typesLetters, growing: choosingPasscode, onSubmit: submit)
                .id("\(step)-\(currentLength)")

            Text(error ?? (choosingPasscode ? "6 to 12 letters and numbers. Capitals don't matter." : " "))
                .font(Typo.caption)
                .foregroundStyle(error == nil ? Palette.textSecondary : Palette.danger)

            Button("Continue") { submit(pin) }
                .buttonStyle(PillButtonStyle())
                .font(Typo.bodyMedium)
                .disabled(!canContinue)
                .opacity(canContinue ? 1 : 0.45)
                .animation(.easeOut(duration: 0.15), value: canContinue)

            if step == .create, let footer {
                footer
                    .padding(.top, 10)
            }
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .top) {
            if step == .confirm {
                HStack {
                    IconButton(systemName: "arrow.left", help: "Back", action: goBack)
                    Spacer()
                    trailingBarItem
                }.padding(barInsets)
            } else if let trailingBarItem {
                HStack {
                    Spacer()
                    trailingBarItem
                }.padding(barInsets)
            }
        }
        .animation(.easeOut(duration: 0.2), value: step)
        .onChange(of: kind) {
            pin = ""
            error = nil
        }
    }

    private func submit(_ value: String) {
        guard canSubmit(value) else { return }
        switch step {
        case .create:
            first = value
            pin = ""
            error = nil
            step = .confirm
        case .confirm:
            if value == first {
                onComplete(value)
            } else {
                pin = ""
                error = "Those PINs didn't match. Try again."
                withAnimation(.linear(duration: 0.4)) { attempts += 1 }
            }
        }
    }

    private func goBack() {
        step = .create
        pin = ""
        first = ""
        error = nil
    }
}

#Preview("Name step") {
    NameStepView()
        .environment(AppState.preview(.name))
        .frame(width: 760, height: 680)
        .background(Palette.background)
}

#Preview("Onboarding · Light") {
    SetupPinView()
        .environment(AppState.preview(.setup))
        .frame(width: 760, height: 680)
        .background(Palette.background)
        .preferredColorScheme(.light)
}

#Preview("Onboarding · Dark") {
    SetupPinView()
        .environment(AppState.preview(.setup))
        .frame(width: 760, height: 680)
        .background(Palette.background)
        .preferredColorScheme(.dark)
}
