import SwiftUI

/// Shown once after an update, over the unlocked window: what this version
/// brings, then a page asking for support. Skip or Continue both lead to the
/// support page; either button there closes it for good (for this version).
struct WhatsNewView: View {
    @Environment(AppState.self) private var state
    @State private var step: Step = .whatsNew
    @State private var appeared = false

    enum Step { case whatsNew, support }

    static let repoURL = URL(string: "https://github.com/aadityesh/fortify")!

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()
            switch step {
            case .whatsNew:
                whatsNew
                    .transition(.asymmetric(insertion: .opacity, removal: .opacity.combined(with: .offset(x: -24))))
            case .support:
                SupportView(onDone: { state.finishWhatsNew() })
                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: 24)), removal: .opacity))
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.9), value: step)
        .onAppear {
            // The hidden app list may hold the keyboard; Return belongs to us.
            NSApp.keyWindow?.makeFirstResponder(nil)
            withAnimation(.easeOut(duration: 0.5)) { appeared = true }
        }
    }

    // MARK: - What's New

    private var notes: ReleaseNotes? { state.releaseNotes }

    private var whatsNew: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 28) {
                    header
                    if let notes {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14, alignment: .top),
                                            GridItem(.flexible(), spacing: 14, alignment: .top)],
                                  spacing: 14) {
                            ForEach(Array(notes.features.enumerated()), id: \.element.id) { index, feature in
                                FeatureTile(feature: feature)
                                    .opacity(appeared ? 1 : 0)
                                    .offset(y: appeared ? 0 : 10)
                                    .animation(.easeOut(duration: 0.45).delay(0.08 + Double(index) * 0.05), value: appeared)
                            }
                        }
                    }
                }
                .frame(maxWidth: 620)
                .padding(.horizontal, 40)
                .padding(.top, 56)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }

            footer {
                Button("Skip") { step = .support }
                    .buttonStyle(.plain)
                    .font(Typo.bodyMedium)
                    .foregroundStyle(Palette.textSecondary)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button {
                    step = .support
                } label: {
                    Text("Continue").frame(minWidth: 90)
                }
                .buttonStyle(PillButtonStyle())
                .font(Typo.bodyMedium)
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var header: some View {
        VStack(spacing: 14) {
            BrandMark(size: 64)
                .shadow(color: Palette.lime.opacity(0.25), radius: 18, y: 4)
                .scaleEffect(appeared ? 1 : 0.85)
                .opacity(appeared ? 1 : 0)
            VStack(spacing: 6) {
                Text("WHAT'S NEW")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.4)
                    .foregroundStyle(Palette.textSecondary)
                Text("Fortify \(Self.shortVersion(notes?.version ?? Updater.currentVersion))")
                    .font(Typo.display(30))
                if let summary = notes?.summary {
                    Text(summary)
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// "2.0.0" reads as "2.0".
    static func shortVersion(_ version: String) -> String {
        version.hasSuffix(".0") && version.split(separator: ".").count == 3 ? String(version.dropLast(2)) : version
    }
}

/// One feature: a tinted symbol, a title and a line of detail.
private struct FeatureTile: View {
    let feature: ReleaseNotes.Feature
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: feature.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.accent)
                .frame(width: 34, height: 34)
                .background(Palette.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(feature.title)
                    .font(.system(size: 13, weight: .semibold))
                Text(feature.detail)
                    .font(Typo.body)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .background(hovering ? Palette.hover : Palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.border))
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Support

/// After What's New: Fortify is free; a one-time payment on getfortify.app helps.
private struct SupportView: View {
    let onDone: () -> Void
    @State private var beat = false

    private static let heart = SupportButton.heart

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            VStack(spacing: 22) {
                ZStack {
                    Circle()
                        .fill(Self.heart.opacity(0.14))
                        .frame(width: 96, height: 96)
                        .scaleEffect(beat ? 1.06 : 0.96)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 38, weight: .semibold))
                        .foregroundStyle(Self.heart)
                        .scaleEffect(beat ? 1.04 : 0.98)
                }
                .accessibilityHidden(true)
                .onAppear {
                    withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { beat = true }
                }

                VStack(spacing: 10) {
                    Text("Enjoying Fortify?")
                        .font(Typo.display(28))
                    Text("Fortify is free and open source, with no ads, no subscription and no paid tier. If it keeps your apps private, a one-time payment helps cover the Apple developer membership and the time each new version takes.")
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: 460)

                HStack(spacing: 16) {
                    perk("Pay what you want, from $3")
                    perk("Once, never repeated")
                }
                .font(Typo.caption)
                .foregroundStyle(Palette.textSecondary)

                VStack(spacing: 12) {
                    SupportButton(minWidth: 200, onOpen: onDone)
                        .font(.system(size: 14, weight: .semibold))
                        .keyboardShortcut(.defaultAction)

                    Button("Not Now", action: onDone)
                        .buttonStyle(.plain)
                        .font(Typo.bodyMedium)
                        .foregroundStyle(Palette.textSecondary)
                        .keyboardShortcut(.cancelAction)
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 40)
            Spacer(minLength: 24)
            HStack(spacing: 4) {
                Text("Every feature stays free either way. You can also")
                Button("star it on GitHub") { NSWorkspace.shared.open(WhatsNewView.repoURL) }
                    .buttonStyle(.plain)
                    .underline()
            }
            .font(Typo.caption)
            .foregroundStyle(Palette.textSecondary)
            .padding(.bottom, 26)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func perk(_ text: String) -> some View {
        Label(text, systemImage: "checkmark")
    }
}

// MARK: - Shared

/// "Support Fortify": warm light orange with a red heart, opening
/// getfortify.app/support. Used after What's New and in Settings → About.
struct SupportButton: View {
    var minWidth: CGFloat = 0
    /// Runs after the page opens.
    var onOpen: () -> Void = {}

    static let url = URL(string: "https://getfortify.app/support/")!
    /// Red, for the heart.
    static let heart = Color.hex(0xE5303A)
    /// Dark brown text stays readable on the orange in both appearances.
    private static let fill = Color.adaptive(light: 0xFFD3A1, dark: 0xFFC48A)
    private static let text = Color.hex(0x4A2300)
    private static let glow = Color.adaptive(light: 0xFF9A3C, dark: 0xFF9A3C, lightAlpha: 0.30, darkAlpha: 0.25)

    var body: some View {
        Button {
            NSWorkspace.shared.open(Self.url)
            onOpen()
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "heart.fill")
                    .foregroundStyle(Self.heart)
                Text("Support Fortify")
            }
            .frame(minWidth: minWidth)
            .padding(.vertical, 3)
        }
        .buttonStyle(PillButtonStyle(fill: Self.fill, foreground: Self.text))
        .shadow(color: Self.glow, radius: 10, y: 3)
        .help("Opens getfortify.app/support in your browser")
    }
}

/// A bar pinned to the bottom with a hairline above it.
private func footer<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    VStack(spacing: 0) {
        Rectangle().fill(Palette.border).frame(height: 1)
        HStack(spacing: 12, content: content)
            .padding(.horizontal, 28)
            .padding(.vertical, 16)
    }
    .background(Palette.background)
}
