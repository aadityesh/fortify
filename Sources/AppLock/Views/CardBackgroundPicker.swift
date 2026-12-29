import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The lock card as it will look, under a drawn notch, for Settings → Lock card.
struct LockCardPreview: View {
    let showsApp: Bool
    let note: String?
    let background: LockCard.Background
    let image: NSImage?
    var imageDim = LockCard.defaultImageDim
    var textStyle = LockCard.TextStyle.auto
    var size = LockCard.CardSize.standard

    @State private var model = NotchModel.preview(entered: "12")

    var body: some View {
        ZStack(alignment: .top) {
            NotchLockView(model: model)
                .frame(width: model.expandedSize.width, height: model.expandedSize.height)
                .allowsHitTesting(false)
            // Where the screen's notch sits over the card.
            UnevenRoundedRectangle(bottomLeadingRadius: 9, bottomTrailingRadius: 9, style: .continuous)
                .fill(.black)
                .frame(width: model.notchSize.width, height: model.notchSize.height)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 26)
        .background(Palette.surfaceMuted)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of the lock card")
        .onAppear(perform: sync)
        .onChange(of: showsApp) { sync() }
        .onChange(of: note) { sync() }
        .onChange(of: background) { sync() }
        .onChange(of: image.map(ObjectIdentifier.init)) { sync() }
        .onChange(of: imageDim) { sync() }
        .onChange(of: textStyle) { sync() }
        .onChange(of: size) { sync() }
    }

    private func sync() {
        model.showsApp = showsApp
        model.icon = showsApp ? NSWorkspace.shared.icon(forFile: "/System/Applications/Calendar.app") : nil
        model.note = note
        model.background = background
        model.backgroundImage = image
        model.imageDim = LockCard.clampedImageDim(imageDim)
        model.textStyle = textStyle
        model.expandedSize = LockCard.cardSize(notch: model.notchSize, size: size)
        model.cardScale = size.scale
    }
}

/// Default, a row of colors, any color, and the chosen picture.
struct CardBackgroundSwatches: View {
    @Binding var background: LockCard.Background
    let image: NSImage?

    @State private var colorPanel = ColorPanelLink()

    var body: some View {
        HStack(spacing: 6) {
            swatch(.standard, help: "Default: white in light mode, black in dark") {
                HStack(spacing: 0) { Color.white; Color.black }
                    .rotationEffect(.degrees(45))
                    .scaleEffect(1.5)
            }
            ForEach(LockCard.swatches, id: \.self) { rgb in
                swatch(.color(rgb), help: "Color #\(String(format: "%06X", rgb))") { Color.hex(rgb) }
            }
            customColor
            if let image {
                swatch(.image, help: "Your picture") {
                    Image(nsImage: image).resizable().scaledToFill()
                }
            }
        }
        .onDisappear { colorPanel.detach() }
    }

    /// Any color, from the system color panel.
    private var customColor: some View {
        let custom: UInt32? = if case .color(let rgb) = background, !LockCard.swatches.contains(rgb) { rgb } else { nil }
        return Swatch(selected: custom != nil, help: "Choose any color") {
            colorPanel.show(initial: custom.map { NSColor(hex: $0) } ?? .systemTeal) { color in
                if let rgb = color.hexRGB { background = .color(rgb) }
            }
        } fill: {
            if let custom {
                Color.hex(custom)
            } else {
                AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center)
            }
        }
    }

    private func swatch(
        _ value: LockCard.Background,
        help: String,
        @ViewBuilder fill: () -> some View
    ) -> some View {
        Swatch(selected: background == value, help: help, action: { background = value }, fill: fill)
    }
}

private struct Swatch<Fill: View>: View {
    let selected: Bool
    let help: String
    let action: () -> Void
    @ViewBuilder let fill: Fill

    var body: some View {
        Button(action: action) {
            fill
                .frame(width: 20, height: 20)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.15)))
                .padding(3)
                .overlay(Circle().strokeBorder(selected ? Palette.accent : .clear, lineWidth: 2))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Sends the shared color panel's changes to a closure while Settings is open.
@MainActor
final class ColorPanelLink: NSObject {
    private var onChange: ((NSColor) -> Void)?

    func show(initial: NSColor, onChange: @escaping (NSColor) -> Void) {
        let panel = NSColorPanel.shared
        self.onChange = nil
        panel.showsAlpha = false
        panel.color = initial
        self.onChange = onChange
        panel.setTarget(self)
        panel.setAction(#selector(colorChanged(_:)))
        panel.orderFront(nil)
        onChange(initial)
    }

    func detach() {
        let panel = NSColorPanel.shared
        guard onChange != nil else { return }
        panel.setTarget(nil)
        panel.setAction(nil)
        panel.orderOut(nil)
        onChange = nil
    }

    @objc private func colorChanged(_ sender: NSColorPanel) {
        onChange?(sender.color)
    }
}

/// Asks for a picture with the standard open panel, saying what size fills
/// the card sharply on this Mac.
@MainActor
func chooseCardPicture(recommended: (width: Int, height: Int), _ completion: @escaping (URL) -> Void) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image]
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = false
    panel.message = "Choose a picture for the lock card. \(recommended.width) × \(recommended.height) pixels or larger looks sharp on this Mac."
    panel.prompt = "Use Picture"
    panel.begin { response in
        guard response == .OK, let url = panel.url else { return }
        completion(url)
    }
}
