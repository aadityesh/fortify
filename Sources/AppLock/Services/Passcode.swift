import Foundation

/// What a PIN may contain: digits (4 or 6), or letters and numbers (6–12).
/// Letters aren't case-sensitive, so Caps Lock and Shift can't lock you out.
enum Passcode {
    static let minLength = 6
    static let maxLength = 12

    /// The key typed can go in the PIN.
    static func accepts(_ character: Character, letters: Bool) -> Bool {
        guard character.isASCII else { return false }
        return character.isNumber || (letters && character.isLetter)
    }

    /// The form that is hashed and checked.
    static func normalized(_ text: String) -> String { text.lowercased() }

    /// A letters-and-numbers passcode long enough to choose.
    static func isValid(_ text: String) -> Bool {
        (minLength...maxLength).contains(text.count) && text.allSatisfy { accepts($0, letters: true) }
    }

    static func hasLetters(_ text: String) -> Bool { text.contains { $0.isLetter } }

    /// "4 digits", or "8 letters and numbers".
    static func summary(length: Int, letters: Bool) -> String {
        letters ? "\(length) letters and numbers" : "\(length) digits"
    }
}
