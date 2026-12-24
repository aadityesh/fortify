import Foundation

/// What the lock card says, as set in Settings → Lock card.
enum LockCard {
    /// The message fits the card's one line at this length.
    static let messageLimit = 60

    /// The message as shown: one line, trimmed, at most `messageLimit`
    /// characters. Empty means no message.
    static func cleaned(_ text: String) -> String {
        let oneLine = text.components(separatedBy: .newlines).joined(separator: " ")
        return String(oneLine.trimmingCharacters(in: .whitespaces).prefix(messageLimit))
    }

    /// The card's title. With the app hidden, people nearby can't see which app it is.
    static func title(appName: String, showsApp: Bool) -> String {
        showsApp ? "\(appName) is locked" : "This app is locked"
    }
}
