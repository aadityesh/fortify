import Foundation

/// What this version brings. Shown once after updating (What's New), and the
/// same text becomes the update window's notes: `make-dmg.sh` writes the
/// appcast from this file too, so the two never disagree.
///
/// Read from `WhatsNew.json` in the app bundle.
struct ReleaseNotes: Codable, Equatable {
    struct Feature: Codable, Equatable, Identifiable {
        /// SF Symbol name.
        let symbol: String
        let title: String
        let detail: String
        var id: String { title }
    }

    /// The marketing version these notes describe, like "2.0.0".
    let version: String
    /// One sentence under the title.
    let summary: String
    let features: [Feature]

    static func decode(_ data: Data) -> ReleaseNotes? {
        try? JSONDecoder().decode(ReleaseNotes.self, from: data)
    }
}

/// When to show What's New.
enum WhatsNew {
    /// The version whose What's New was last shown (or skipped).
    static let lastSeenKey = "whatsNewLastSeenVersion"

    /// - Parameters:
    ///   - current: this copy's version.
    ///   - lastSeen: the version last shown. Versions before 2.0 didn't record
    ///     one, so nil on a Mac that's already set up means it came from 1.x.
    ///   - isSetUp: a PIN exists. A fresh install has nothing new to tell.
    ///   - notesVersion: the version the bundled notes describe; notes left
    ///     over from an older release are never shown as this one's.
    static func shouldShow(current: String, lastSeen: String?, isSetUp: Bool, notesVersion: String?) -> Bool {
        guard isSetUp, let notesVersion, compare(notesVersion, current) == .orderedSame else { return false }
        guard let lastSeen else { return true }
        return compare(current, lastSeen) == .orderedDescending
    }

    /// Numeric, part by part: "2.10" is newer than "2.9", and "2.0" equals "2.0.0".
    static func compare(_ a: String, _ b: String) -> ComparisonResult {
        let x = parts(a), y = parts(b)
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l < r ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }

    private static func parts(_ version: String) -> [Int] {
        version.split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
    }
}
