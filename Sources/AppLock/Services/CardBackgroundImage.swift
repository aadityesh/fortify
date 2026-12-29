import AppKit
import ImageIO
import UniformTypeIdentifiers

/// The picture behind the lock card. A downscaled copy is kept in Application
/// Support, so moving or deleting the original doesn't change the card.
enum CardBackgroundImage {
    enum ImportError: LocalizedError {
        case unreadable

        var errorDescription: String? { "That file isn't a picture Fortify can read." }
    }

    /// Enough pixels to fill the largest card on a Retina screen, even from
    /// a tall photo that's cropped to the card's wide shape.
    private static let maxPixels = 2400

    static var fileURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let folder = support.appendingPathComponent(Bundle.main.bundleIdentifier ?? "Fortify", isDirectory: true)
        return folder.appendingPathComponent("LockCardBackground.jpg")
    }

    /// The saved picture, or nil if none was chosen.
    static func load() -> NSImage? {
        NSImage(contentsOf: fileURL)
    }

    /// Copies `source` in, downscaled and upright, and returns it.
    static func importImage(from source: URL) throws -> NSImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, options as CFDictionary)
        else { throw ImportError.unreadable }

        let url = fileURL
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw ImportError.unreadable }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ImportError.unreadable }

        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }

    /// The picture's size in pixels (its points can differ, e.g. a 144 dpi file).
    static func pixelSize(of image: NSImage) -> CGSize {
        if let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            return CGSize(width: cgImage.width, height: cgImage.height)
        }
        return image.size
    }

    static func remove() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    @MainActor private static var averaged: (image: NSImage, aspect: CGFloat, color: UInt32?)?

    /// The average color, 0xRRGGBB, of the part of `image` the card shows:
    /// filled and centered in a card `aspect` (width / height) wide. The text
    /// sits across all of it. Remembered for the last picture asked about.
    @MainActor
    static func averageColor(of image: NSImage, aspect: CGFloat) -> UInt32? {
        if let averaged, averaged.image === image, abs(averaged.aspect - aspect) < 0.01 { return averaged.color }
        let color = computeAverageColor(of: image, aspect: aspect)
        averaged = (image, aspect, color)
        return color
    }

    private static func computeAverageColor(of image: NSImage, aspect: CGFloat) -> UInt32? {
        guard aspect > 0, let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let width = CGFloat(cgImage.width), height = CGFloat(cgImage.height)
        guard width > 0, height > 0 else { return nil }
        let crop = width / height > aspect
            ? CGRect(x: (width - height * aspect) / 2, y: 0, width: height * aspect, height: height)
            : CGRect(x: 0, y: (height - width / aspect) / 2, width: width, height: width / aspect)
        guard let visible = cgImage.cropping(to: crop.integral) else { return nil }

        // Drawn small, then averaged: each sample already blends its area.
        let side = 12
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: &pixels, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              )
        else { return nil }
        context.interpolationQuality = .medium
        context.draw(visible, in: CGRect(x: 0, y: 0, width: side, height: side))

        var sums = [0, 0, 0]
        for index in stride(from: 0, to: pixels.count, by: 4) {
            for channel in 0..<3 { sums[channel] += Int(pixels[index + channel]) }
        }
        let count = side * side
        let r = UInt32(sums[0] / count), g = UInt32(sums[1] / count), b = UInt32(sums[2] / count)
        return r << 16 | g << 8 | b
    }
}
