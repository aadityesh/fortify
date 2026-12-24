import Foundation

/// A wrong PIN typed on the lock card or in Fortify's window. Settings lists
/// the most recent ones, so you can see if someone tried.
struct FailedUnlock: Codable, Equatable, Identifiable {
    let date: Date
    /// The app it was typed for, or "Fortify" for Fortify's own window.
    let app: String

    var id: Date { date }

    static let limit = 20

    /// Newest first, at most `limit`.
    static func adding(_ attempt: FailedUnlock, to list: [FailedUnlock]) -> [FailedUnlock] {
        Array(([attempt] + list).prefix(limit))
    }
}
