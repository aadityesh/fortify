import SwiftUI

/// The rounded card that grows out of the notch. By default it follows the
/// light / dark appearance; it can also be a color or a picture (Settings →
/// Lock card). Collapsed it is always black, so it hides in the notch.
struct NotchLockView: View {
    let model: NotchModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let size = model.expanded ? model.expandedSize : model.notchSize
        let shape = RoundedRectangle(cornerRadius: model.expanded ? 26 : 10, style: .continuous)

        ZStack(alignment: .top) {
            shape
                .fill(.black)
                .overlay {
                    backdrop
                        .opacity(model.expanded ? 1 : 0)
                        .clipShape(shape)
                        .allowsHitTesting(false)
                }
                .shadow(color: model.expanded ? Palette.notchShadow : .clear, radius: 20, y: 10)
                .overlay {
                    RoundedRectangle(cornerRadius: model.expanded ? 26 : 10, style: .continuous)
                        .strokeBorder((model.message == nil ? Palette.accent : Palette.danger).opacity(0.55), lineWidth: 1)
                        .opacity(model.expanded ? 1 : 0)
                        .animation(.easeOut(duration: 0.2), value: model.expanded)
                        .animation(.easeInOut(duration: 0.2), value: model.message == nil)
                }

            if model.expanded {
                scaledContent
                    // A soft halo keeps small text apart from a busy picture.
                    .shadow(color: hasPicture ? scrimColor.opacity(0.35) : .clear, radius: 1.5)
                    .padding(.top, model.notchSize.height + 6 * scale)
                    .padding(.horizontal, 22 * scale)
                    .padding(.bottom, 18 * scale)
                    .transition(
                        .opacity
                            .combined(with: .scale(scale: 0.9, anchor: .top))
                            .animation(.easeOut(duration: 0.18))
                    )
            }
        }
        .frame(width: size.width, height: size.height)
        // Light text on dark fills, dark text on light ones.
        .environment(\.colorScheme, inkScheme ?? colorScheme)
        // A click anywhere on the card takes focus back from whatever app grabbed it.
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .onTapGesture { model.onRefocus() }
        // Without a physical notch the collapsed pill fades rather than "hiding" in the notch.
        .opacity(model.visible ? (model.expanded || model.hasNotch ? 1 : 0) : 0)
        // With Reduce Motion the red outline and message say the PIN was wrong.
        .modifier(Shake(animatableData: reduceMotion ? 0 : CGFloat(model.attempts)))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder private var backdrop: some View {
        switch model.background {
        case .standard:
            Palette.notchCard
        case .color(let rgb):
            Color.hex(rgb)
        case .image:
            if let image = model.backgroundImage {
                // Sized to the card, then filled, so clipping cuts at the card's edge.
                Color.clear
                    .overlay {
                        Image(nsImage: image)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFill()
                    }
                    // Dim picture (Settings → Lock card).
                    .overlay(Color.black.opacity(model.imageDim))
                    // A scrim behind the title row and the footer, where the
                    // smallest text sits, so it reads even with little dimming.
                    .overlay(LinearGradient(
                        stops: [
                            .init(color: scrimColor.opacity(0.45), location: 0),
                            .init(color: scrimColor.opacity(0.2), location: 0.4),
                            .init(color: scrimColor.opacity(0.2), location: 0.6),
                            .init(color: scrimColor.opacity(0.5), location: 1),
                        ],
                        startPoint: .top, endPoint: .bottom
                    ))
            } else {
                Palette.notchCard
            }
        }
    }

    /// A picture fills the card.
    private var hasPicture: Bool {
        model.background == .image && model.backgroundImage != nil
    }

    /// True for light text, false for dark; nil follows the app's appearance.
    private var lightText: Bool? {
        if model.background == .image, model.backgroundImage == nil { return nil }
        let size = model.expandedSize
        let pictureColor = hasPicture && model.textStyle == .auto && size.height > 0
            ? model.backgroundImage.flatMap { CardBackgroundImage.averageColor(of: $0, aspect: size.width / size.height) }
            : nil
        return LockCard.usesLightText(
            style: model.textStyle,
            background: model.background,
            pictureColor: pictureColor,
            imageDim: model.imageDim
        )
    }

    /// The appearance the card's text uses on its fill; nil follows the app's.
    private var inkScheme: ColorScheme? {
        lightText.map { $0 ? .dark : .light }
    }

    /// Opposite the text, so the scrim always adds contrast.
    private var scrimColor: Color {
        lightText == false ? .white : .black
    }

    // Everything but the title is the text color, fainter, so it contrasts
    // with any fill as the title does (a fixed grey vanished on pictures).
    private var secondaryInk: Color { Palette.textPrimary.opacity(0.72) }
    private var emptyDotInk: Color { Palette.textPrimary.opacity(0.24) }

    /// Settings → Lock card → Size.
    private var scale: CGFloat { max(model.cardScale, 0.5) }

    /// The content laid out as on a Default card, then scaled to this one, so
    /// text, dots and buttons all grow or shrink together.
    private var scaledContent: some View {
        let size = model.expandedSize
        let area = CGSize(
            width: max(size.width - 44 * scale, 0),
            height: max(size.height - model.notchSize.height - 24 * scale, 0)
        )
        return content
            .frame(width: area.width / scale, height: area.height / scale)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: area.width, height: area.height, alignment: .topLeading)
            // On top of the scaled content, never inside it (see `TouchIDSlot`).
            .overlayPreferenceValue(TouchIDSlot.self) { slot in
                GeometryReader { proxy in
                    if let slot {
                        let frame = proxy[slot]
                        TouchIDGlyph(session: model.biometrics, controlSize: .small)
                            .position(x: frame.midX.rounded(), y: frame.midY.rounded())
                    }
                }
            }
    }

    private var content: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if let icon = model.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 38, height: 38)
                } else if !model.showsApp {
                    BrandMark(size: 38)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.textPrimary)
                        .lineLimit(1)
                    Text(model.message ?? (model.mode == .unlock ? model.note : nil) ?? subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(model.message != nil ? Palette.danger : secondaryInk)
                        // A full message (`LockCard.messageLimit`) takes two lines.
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                }
                Spacer(minLength: 0)
                Image(systemName: "lock.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.accent)
            }

            Spacer(minLength: 10)

            PinDots(length: model.pinLength, filled: model.entered.count, empty: emptyDotInk)
                .opacity(model.mode == .confirmingOwner ? 0.35 : 1)

            Group {
                if model.mode == .unlock {
                    Button(action: model.onForgotPIN) {
                        Text("Forgot PIN?")
                            .font(.system(size: 11.5))
                            .foregroundStyle(secondaryInk)
                            .underline()
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Confirm with your Mac password, then choose a new PIN")
                } else {
                    Color.clear
                }
            }
            .frame(height: 16)
            .padding(.top, 8)

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                // A quiet hint, not a button: Touch ID is already listening.
                if model.biometricsAvailable, model.mode == .unlock {
                    Group {
                        if model.settled, model.biometrics.context != nil {
                            Color.clear
                                .anchorPreference(key: TouchIDSlot.self, value: .bounds) { $0 }
                        } else {
                            Image(systemName: "touchid")
                                .font(.system(size: 15))
                                .foregroundStyle(secondaryInk)
                        }
                    }
                    .frame(width: 24, height: 24)
                }
                if let hint = model.focusHint {
                    // The card lost keyboard focus; make the fix one click away.
                    Button(action: model.onRefocus) {
                        HStack(spacing: 5) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 10))
                            Text(hint)
                                .font(.system(size: 11.5, weight: .medium))
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .foregroundStyle(Palette.warning)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity)
                } else if model.mode != .unlock {
                    Text(model.mode == .confirmingOwner ? "Waiting for your Mac password…" : "Your locked apps will use the new PIN")
                        .font(.system(size: 11.5))
                        .foregroundStyle(secondaryInk)
                        .lineLimit(1)
                } else {
                    Text(model.biometricsAvailable ? "Touch ID or type your PIN" : (model.touchIDNote.map { "\($0) · type your PIN" } ?? "Type your PIN"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(secondaryInk)
                }
                Spacer()
                Button(action: model.onCancel) {
                    HStack(spacing: 6) {
                        Keycap(text: "esc", foreground: secondaryInk, border: Palette.textPrimary.opacity(0.3))
                        Text("to cancel")
                            .font(.system(size: 11.5))
                            .foregroundStyle(secondaryInk)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var title: String {
        switch model.mode {
        case .unlock, .confirmingOwner: LockCard.title(appName: model.appName, showsApp: model.showsApp)
        case .newPIN, .confirmNewPIN: "Choose a new PIN"
        }
    }

    private var subtitle: String {
        switch model.mode {
        case .unlock: "Unlock to open it"
        case .confirmingOwner: "Confirm with your Mac password"
        case .newPIN: model.pinHasLetters
            ? "Type \(model.pinLength) new letters and numbers"
            : "Type a new \(model.pinLength)-digit PIN"
        case .confirmNewPIN: "Type the new PIN again"
        }
    }
}

/// Where the live Touch ID glyph goes on the card. The glyph itself is drawn
/// outside the card's `scaleEffect`: under a scale, macOS rounds the glyph's
/// inner view to whole pixels, it no longer matches the glyph's own size, and
/// LocalAuthentication cancels the request at once ("View did layout with
/// invalid dimensions"). Touch ID then never worked on Small, Medium or Large.
private struct TouchIDSlot: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

struct Shake: GeometryEffect {
    var amount: CGFloat = 9
    var shakes: CGFloat = 3
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: amount * sin(animatableData * .pi * shakes), y: 0))
    }
}

#Preview("Notch · Locked") {
    NotchLockView(model: .preview())
        .frame(width: 470, height: 260)
        .background(Color.gray.opacity(0.3))
}

#Preview("Notch · Wrong PIN") {
    NotchLockView(model: .preview(entered: "", message: "Wrong PIN, try again"))
        .frame(width: 470, height: 260)
        .background(Color.gray.opacity(0.3))
}

#Preview("Notch · New PIN") {
    let model = NotchModel.preview(entered: "12")
    model.mode = .newPIN
    return NotchLockView(model: model)
        .frame(width: 470, height: 260)
        .background(Color.gray.opacity(0.3))
}

#Preview("Notch · Color") {
    let model = NotchModel.preview()
    model.background = .color(0x1C2541)
    return NotchLockView(model: model)
        .frame(width: 470, height: 260)
        .background(Color.gray.opacity(0.3))
}

#Preview("Notch · Long message on yellow") {
    let model = NotchModel.preview(entered: "12")
    model.background = .color(0xE9C46A)
    model.note = String(repeating: "Ask me before you open this one, ", count: 2).prefix(LockCard.messageLimit).description
    return NotchLockView(model: model)
        .frame(width: 470, height: 260)
        .background(Color.gray.opacity(0.3))
}

#Preview("Notch · Lost focus") {
    let model = NotchModel.preview()
    model.focusHint = "Touch ID paused · click here to resume"
    return NotchLockView(model: model)
        .frame(width: 470, height: 260)
        .background(Color.gray.opacity(0.3))
}
