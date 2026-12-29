import Foundation

/// What the lock card says, as set in Settings → Lock card.
enum LockCard {
    /// The message fits the card's two lines at this length.
    static let messageLimit = 60

    /// The message as shown: no line breaks (the card wraps it to two lines),
    /// trimmed, at most `messageLimit` characters. Empty means no message.
    static func cleaned(_ text: String) -> String {
        let oneLine = text.components(separatedBy: .newlines).joined(separator: " ")
        return String(oneLine.trimmingCharacters(in: .whitespaces).prefix(messageLimit))
    }

    /// The card's title. With the app hidden, people nearby can't see which app it is.
    static func title(appName: String, showsApp: Bool) -> String {
        showsApp ? "\(appName) is locked" : "This app is locked"
    }

    /// What fills the expanded card. Collapsed, it's always black, to hide in the notch.
    enum Background: Codable, Equatable, Hashable {
        /// White in light appearance, black in dark.
        case standard
        /// A solid sRGB color, 0xRRGGBB.
        case color(UInt32)
        /// The user's picture, darkened so the text stays readable.
        case image
    }

    /// The card's text color on a color or a picture. On Default it follows
    /// light and dark mode.
    enum TextStyle: String, CaseIterable, Codable {
        /// Light or dark, whichever reads better on the background.
        case auto
        case light
        case dark

        var label: String {
            switch self {
            case .auto: "Auto"
            case .light: "Light"
            case .dark: "Dark"
            }
        }
    }

    /// How much a black layer darkens the picture, 0 (none) to `imageDimRange.upperBound`.
    static let imageDimRange: ClosedRange<Double> = 0...0.8
    /// Dark enough that busy, bright photos keep the small text readable.
    static let defaultImageDim = 0.45

    /// `value` kept within `imageDimRange`. Not a number: the default.
    static func clampedImageDim(_ value: Double) -> Double {
        guard value.isFinite else { return defaultImageDim }
        return min(max(value, imageDimRange.lowerBound), imageDimRange.upperBound)
    }

    /// `rgb` under a black layer of opacity `dim`, as the card draws it.
    static func dimmed(_ rgb: UInt32, by dim: Double) -> UInt32 {
        let keep = 1 - clampedImageDim(dim)
        func channel(_ shift: UInt32) -> UInt32 {
            UInt32((Double((rgb >> shift) & 0xFF) * keep).rounded()) << shift
        }
        return channel(16) | channel(8) | channel(0)
    }

    /// True for light text, false for dark, nil to follow light and dark mode.
    /// `pictureColor` is the picture's average color behind the text, before
    /// dimming; unknown, a picture gets light text (it's dimmed with black).
    static func usesLightText(
        style: TextStyle,
        background: Background,
        pictureColor: UInt32? = nil,
        imageDim: Double = defaultImageDim
    ) -> Bool? {
        switch (background, style) {
        case (.standard, _): nil
        case (_, .light): true
        case (_, .dark): false
        case (.color(let rgb), .auto): wantsLightText(on: rgb)
        case (.image, .auto): pictureColor.map { wantsLightText(on: dimmed($0, by: imageDim)) } ?? true
        }
    }

    /// The card's usual shape (390×200 without a notch), for measuring a
    /// picture outside the card, as Settings does.
    static let cardAspect: CGFloat = 390.0 / 200.0

    /// How big the card grows out of the notch. Everything on it scales together.
    enum CardSize: String, CaseIterable, Codable {
        case standard = "default"
        case small
        case medium
        case large

        var label: String {
            switch self {
            case .standard: "Default"
            case .small: "Small"
            case .medium: "Medium"
            case .large: "Large"
            }
        }

        /// The card and its contents, relative to Default.
        var scale: CGFloat {
            switch self {
            case .standard: 1
            case .small: 0.85
            case .medium: 1.15
            case .large: 1.3
            }
        }
    }

    /// The expanded card, in points, on a screen whose notch is `notch`:
    /// wide enough to reach well past the notch, tall enough for the PIN below it.
    /// The notch's own height isn't scaled: the content always starts just below it.
    static func cardSize(notch: CGSize, size: CardSize = .standard) -> CGSize {
        let scale = size.scale
        let width = max(max(notch.width + 170, 390) * scale, notch.width + 80)
        return CGSize(width: width.rounded(), height: (notch.height + 168 * scale).rounded())
    }

    /// The smallest picture, in pixels, that fills a card `card` points big
    /// sharply on a screen of `screenScale` (2 on Retina). Rounded up to tens.
    static func recommendedPicturePixels(card: CGSize, screenScale: CGFloat) -> (width: Int, height: Int) {
        func pixels(_ points: CGFloat) -> Int {
            let value = Int((points * max(screenScale, 1)).rounded(.up))
            return (value + 9) / 10 * 10
        }
        return (pixels(card.width), pixels(card.height))
    }

    /// True when a picture `pixels` big has to be enlarged by more than a
    /// little to fill a card that wants `recommended` pixels, so it looks soft.
    static func pictureIsSmall(pixels: CGSize, recommended: (width: Int, height: Int)) -> Bool {
        guard pixels.width > 0, pixels.height > 0 else { return false }
        let enlargement = max(CGFloat(recommended.width) / pixels.width, CGFloat(recommended.height) / pixels.height)
        return enlargement > 1.1
    }

    /// Below this WCAG contrast ratio (the minimum for large text) forced
    /// text is called out in Settings.
    static let minimumContrast = 3.0

    /// WCAG contrast ratio of white (light) or black (dark) text on `rgb`, 1 to 21.
    static func contrast(lightText: Bool, on rgb: UInt32) -> Double {
        let bg = relativeLuminance(rgb)
        return lightText ? 1.05 / (bg + 0.05) : (bg + 0.05) / 0.05
    }

    /// Text forced Light or Dark that's hard to read on the background. Auto
    /// and the default background never are; a picture not measured yet isn't judged.
    static func isHardToRead(
        style: TextStyle,
        background: Background,
        pictureColor: UInt32? = nil,
        imageDim: Double = defaultImageDim
    ) -> Bool {
        guard style != .auto else { return false }
        let fill: UInt32
        switch background {
        case .standard: return false
        case .color(let rgb): fill = rgb
        case .image:
            guard let pictureColor else { return false }
            fill = dimmed(pictureColor, by: imageDim)
        }
        return contrast(lightText: style == .light, on: fill) < minimumContrast
    }

    /// The colors offered in Settings, besides Default, a custom color and an image.
    static let swatches: [UInt32] = [0x0F3B2E, 0x1C2541, 0x4B2A6B, 0x8E2C3A, 0xE9C46A, 0xF4F3EE]

    /// True when light text reads better than dark text on `rgb` (WCAG contrast).
    static func wantsLightText(on rgb: UInt32) -> Bool {
        let bg = relativeLuminance(rgb)
        let againstWhite = 1.05 / (bg + 0.05)
        let againstBlack = (bg + 0.05) / 0.05
        return againstWhite >= againstBlack
    }

    /// WCAG 2 relative luminance of an sRGB color, 0 (black) to 1 (white).
    static func relativeLuminance(_ rgb: UInt32) -> Double {
        func linear(_ channel: UInt32) -> Double {
            let c = Double(channel & 0xFF) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(rgb >> 16) + 0.7152 * linear(rgb >> 8) + 0.0722 * linear(rgb)
    }
}
