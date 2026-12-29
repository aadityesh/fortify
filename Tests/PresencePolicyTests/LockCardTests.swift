import XCTest
@testable import PresencePolicy

final class LockCardTests: XCTestCase {
    func testMessageIsTrimmedToOneLine() {
        XCTAssertEqual(LockCard.cleaned("  Ask Aadi first \n"), "Ask Aadi first")
        XCTAssertEqual(LockCard.cleaned("Ask\nAadi"), "Ask Aadi")
        XCTAssertEqual(LockCard.cleaned("   "), "")
    }

    func testMessageIsCutToTheLimit() {
        let long = String(repeating: "a", count: 100)
        XCTAssertEqual(LockCard.cleaned(long).count, LockCard.messageLimit)
    }

    func testTitleHidesTheAppWhenAsked() {
        XCTAssertEqual(LockCard.title(appName: "WhatsApp", showsApp: true), "WhatsApp is locked")
        XCTAssertEqual(LockCard.title(appName: "WhatsApp", showsApp: false), "This app is locked")
    }
}

final class LockCardBackgroundTests: XCTestCase {
    func testTextColorFollowsTheBackground() {
        XCTAssertTrue(LockCard.wantsLightText(on: 0x000000))
        XCTAssertTrue(LockCard.wantsLightText(on: 0x0F3B2E))
        XCTAssertTrue(LockCard.wantsLightText(on: 0x1C2541))
        XCTAssertFalse(LockCard.wantsLightText(on: 0xFFFFFF))
        XCTAssertFalse(LockCard.wantsLightText(on: 0xE9C46A))
        XCTAssertFalse(LockCard.wantsLightText(on: 0xF4F3EE))
    }

    func testLuminanceRange() {
        XCTAssertEqual(LockCard.relativeLuminance(0x000000), 0, accuracy: 0.0001)
        XCTAssertEqual(LockCard.relativeLuminance(0xFFFFFF), 1, accuracy: 0.0001)
    }

    func testBackgroundSurvivesStorage() throws {
        for background in [LockCard.Background.standard, .color(0x8E2C3A), .image] {
            let data = try JSONEncoder().encode(background)
            XCTAssertEqual(try JSONDecoder().decode(LockCard.Background.self, from: data), background)
        }
    }
}

final class LockCardReadabilityTests: XCTestCase {
    func testDimIsKeptInRange() {
        XCTAssertEqual(LockCard.clampedImageDim(-1), 0)
        XCTAssertEqual(LockCard.clampedImageDim(0.3), 0.3)
        XCTAssertEqual(LockCard.clampedImageDim(2), LockCard.imageDimRange.upperBound)
        XCTAssertEqual(LockCard.clampedImageDim(.nan), LockCard.defaultImageDim)
        XCTAssertEqual(LockCard.clampedImageDim(.infinity), LockCard.defaultImageDim)
        XCTAssertTrue(LockCard.imageDimRange.contains(LockCard.defaultImageDim))
    }

    func testDimmingDarkensEachChannel() {
        XCTAssertEqual(LockCard.dimmed(0xFFFFFF, by: 0), 0xFFFFFF)
        XCTAssertEqual(LockCard.dimmed(0xFFFFFF, by: 0.5), 0x808080)
        XCTAssertEqual(LockCard.dimmed(0x204060, by: 0.5), 0x102030)
        // Never past the slider's darkest setting.
        XCTAssertEqual(LockCard.dimmed(0xFFFFFF, by: 1), LockCard.dimmed(0xFFFFFF, by: LockCard.imageDimRange.upperBound))
    }

    func testDefaultFollowsTheAppearanceWhateverTheStyle() {
        for style in LockCard.TextStyle.allCases {
            XCTAssertNil(LockCard.usesLightText(style: style, background: .standard))
        }
    }

    func testAutoOnAColorKeepsTodaysChoice() {
        for rgb in LockCard.swatches + [0x000000, 0xFFFFFF] {
            XCTAssertEqual(LockCard.usesLightText(style: .auto, background: .color(rgb)), LockCard.wantsLightText(on: rgb))
        }
        // The yellow swatch gets dark text.
        XCTAssertEqual(LockCard.usesLightText(style: .auto, background: .color(0xE9C46A)), false)
    }

    func testLightAndDarkForceTheText() {
        for background in [LockCard.Background.color(0xE9C46A), .color(0x0F3B2E), .image] {
            XCTAssertEqual(LockCard.usesLightText(style: .light, background: background, pictureColor: 0xFFFFFF), true)
            XCTAssertEqual(LockCard.usesLightText(style: .dark, background: background, pictureColor: 0x000000), false)
        }
    }

    func testForcedTextOnAMatchingFillIsHardToRead() {
        // Dark text on the navy swatch: the case seen in the 2.0 test.
        XCTAssertTrue(LockCard.isHardToRead(style: .dark, background: .color(0x1C2541)))
        XCTAssertTrue(LockCard.isHardToRead(style: .light, background: .color(0xF4F3EE)))
        XCTAssertFalse(LockCard.isHardToRead(style: .light, background: .color(0x1C2541)))
        XCTAssertFalse(LockCard.isHardToRead(style: .dark, background: .color(0xE9C46A)))
        // A bright picture dimmed hard turns dark: dark text then fails.
        XCTAssertTrue(LockCard.isHardToRead(style: .dark, background: .image, pictureColor: 0xF0F0F0, imageDim: 0.8))
        XCTAssertFalse(LockCard.isHardToRead(style: .dark, background: .image, pictureColor: 0xF0F0F0, imageDim: 0.1))
    }

    func testAutoAndTheDefaultAreNeverHardToRead() {
        for rgb in LockCard.swatches + [0x000000, 0xFFFFFF] {
            XCTAssertFalse(LockCard.isHardToRead(style: .auto, background: .color(rgb)))
        }
        for style in LockCard.TextStyle.allCases {
            XCTAssertFalse(LockCard.isHardToRead(style: style, background: .standard))
        }
        // Picture not measured: not judged.
        XCTAssertFalse(LockCard.isHardToRead(style: .dark, background: .image, pictureColor: nil))
    }

    func testAutoOnAPictureUsesTheDimmedPicture() {
        // A dark photo: light text.
        XCTAssertEqual(LockCard.usesLightText(style: .auto, background: .image, pictureColor: 0x202830, imageDim: 0), true)
        // A bright snowy photo, barely dimmed: dark text.
        XCTAssertEqual(LockCard.usesLightText(style: .auto, background: .image, pictureColor: 0xF0F0F0, imageDim: 0.1), false)
        // The same photo dimmed hard: light text.
        XCTAssertEqual(LockCard.usesLightText(style: .auto, background: .image, pictureColor: 0xF0F0F0, imageDim: 0.8), true)
        // Picture not measured yet: light, as it's dimmed with black.
        XCTAssertEqual(LockCard.usesLightText(style: .auto, background: .image, pictureColor: nil), true)
    }

    func testTextStyleSurvivesStorage() {
        for style in LockCard.TextStyle.allCases {
            XCTAssertEqual(LockCard.TextStyle(rawValue: style.rawValue), style)
        }
        XCTAssertEqual(LockCard.TextStyle.allCases.map(\.label), ["Auto", "Light", "Dark"])
    }

    func testAFullMessageKeepsAllItsCharacters() {
        let full = String(repeating: "Ask me first. ", count: 5)
        let cleaned = LockCard.cleaned(full)
        XCTAssertEqual(cleaned.count, min(LockCard.messageLimit, full.trimmingCharacters(in: .whitespaces).count))
        XCTAssertFalse(cleaned.contains("\n"))
    }
}

final class LockCardPictureSizeTests: XCTestCase {
    func testCardReachesPastTheNotch() {
        // 14" MacBook Pro notch: the card's minimum width wins.
        XCTAssertEqual(LockCard.cardSize(notch: CGSize(width: 185, height: 32)), CGSize(width: 390, height: 200))
        // A wide notch: the card is 170 pt wider.
        XCTAssertEqual(LockCard.cardSize(notch: CGSize(width: 300, height: 38)), CGSize(width: 470, height: 206))
    }

    func testRecommendedSizeIsTheCardInPixels() {
        let card = LockCard.cardSize(notch: CGSize(width: 185, height: 32))
        XCTAssertTrue(LockCard.recommendedPicturePixels(card: card, screenScale: 2) == (780, 400))
        XCTAssertTrue(LockCard.recommendedPicturePixels(card: card, screenScale: 1) == (390, 200))
        // Rounded up to tens, never below the card's own points.
        XCTAssertTrue(LockCard.recommendedPicturePixels(card: CGSize(width: 391, height: 201), screenScale: 2) == (790, 410))
        XCTAssertTrue(LockCard.recommendedPicturePixels(card: card, screenScale: 0) == (390, 200))
    }

    func testSmallPicturesAreCalledOut() {
        let recommended = (width: 780, height: 400)
        XCTAssertFalse(LockCard.pictureIsSmall(pixels: CGSize(width: 2400, height: 1600), recommended: recommended))
        XCTAssertFalse(LockCard.pictureIsSmall(pixels: CGSize(width: 780, height: 400), recommended: recommended))
        // A little short is fine.
        XCTAssertFalse(LockCard.pictureIsSmall(pixels: CGSize(width: 720, height: 380), recommended: recommended))
        XCTAssertTrue(LockCard.pictureIsSmall(pixels: CGSize(width: 400, height: 300), recommended: recommended))
        // Tall but narrow: filling the card's width enlarges it.
        XCTAssertTrue(LockCard.pictureIsSmall(pixels: CGSize(width: 500, height: 2000), recommended: recommended))
        XCTAssertFalse(LockCard.pictureIsSmall(pixels: .zero, recommended: recommended))
    }
}

final class LockCardSizeTests: XCTestCase {
    private let notch = CGSize(width: 185, height: 32)

    func testDefaultIsTodaysCard() {
        XCTAssertEqual(LockCard.cardSize(notch: notch, size: .standard), LockCard.cardSize(notch: notch))
        XCTAssertEqual(LockCard.cardSize(notch: notch, size: .standard), CGSize(width: 390, height: 200))
    }

    func testSizesGrowInOrder() {
        let widths = [LockCard.CardSize.small, .standard, .medium, .large].map { LockCard.cardSize(notch: notch, size: $0).width }
        XCTAssertEqual(widths, widths.sorted())
        XCTAssertEqual(Set(widths).count, 4)
        XCTAssertEqual(LockCard.cardSize(notch: notch, size: .large), CGSize(width: 507, height: 250))
        XCTAssertEqual(LockCard.cardSize(notch: notch, size: .small), CGSize(width: 332, height: 175))
    }

    func testContentAlwaysHasTheDefaultRoomOnceScaled() {
        // The content is laid out at Default's size, then scaled: the room
        // below the notch, divided by the scale, is the same for every size.
        for size in LockCard.CardSize.allCases {
            let card = LockCard.cardSize(notch: notch, size: size)
            let room = (card.height - notch.height - 24 * size.scale) / size.scale
            XCTAssertEqual(room, 144, accuracy: 1, "\(size)")
        }
    }

    func testSmallStillClearsAWideNotch() {
        let wide = CGSize(width: 330, height: 38)
        XCTAssertGreaterThanOrEqual(LockCard.cardSize(notch: wide, size: .small).width, wide.width + 80)
    }

    func testSizeSurvivesStorage() {
        for size in LockCard.CardSize.allCases {
            XCTAssertEqual(LockCard.CardSize(rawValue: size.rawValue), size)
        }
        XCTAssertEqual(LockCard.CardSize.allCases.map(\.label), ["Default", "Small", "Medium", "Large"])
        XCTAssertEqual(LockCard.CardSize.standard.rawValue, "default")
    }

    func testBiggerCardsWantBiggerPictures() {
        let small = LockCard.recommendedPicturePixels(card: LockCard.cardSize(notch: notch, size: .small), screenScale: 2)
        let large = LockCard.recommendedPicturePixels(card: LockCard.cardSize(notch: notch, size: .large), screenScale: 2)
        XCTAssertTrue(small == (670, 350))
        XCTAssertTrue(large == (1020, 500))
    }
}
