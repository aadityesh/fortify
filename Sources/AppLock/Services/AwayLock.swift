import Foundation

/// "Lock when I'm away": with no keyboard, mouse or trackpad input for this
/// long, every unlocked app locks again, even if it's on screen.
enum AwayLock {
    /// What a new install (and an upgrade from 1.x) starts with.
    static let standard: TimeInterval = 300

    /// The times the menu offers; 0 is "Never". Anything else is custom.
    static let presets: [TimeInterval] = [0, 60, 300, 900, 1800]

    /// A custom time is whole minutes in this range.
    static let customMinutes = 1...1440

    /// No input for `idleSeconds`, and the setting isn't "Never".
    static func isDue(idleSeconds: TimeInterval, after threshold: TimeInterval) -> Bool {
        threshold > 0 && idleSeconds >= threshold
    }

    /// How long the user has seemed away: since their last input, or since a
    /// call (camera or microphone in use) was last seen, whichever is sooner.
    /// On a video call nobody touches the keyboard, but they're there; and the
    /// full away time starts again when the call ends.
    static func awaySeconds(sinceInput: TimeInterval, sinceCall: TimeInterval?) -> TimeInterval {
        guard let sinceCall else { return sinceInput }
        return min(sinceInput, max(0, sinceCall))
    }

    static func isPreset(_ seconds: TimeInterval) -> Bool { presets.contains(seconds) }

    /// Typed minutes as seconds, kept in range.
    static func customSeconds(minutes: Int) -> TimeInterval {
        TimeInterval(min(max(minutes, customMinutes.lowerBound), customMinutes.upperBound) * 60)
    }

    static func title(_ seconds: TimeInterval) -> String {
        seconds > 0 ? "After \(DurationText.text(seconds))" : "Never"
    }
}

enum DurationText {
    /// "30 seconds", "1 minute", "15 minutes", "1 hour", "2 hours", "90 minutes".
    static func text(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        if s < 60 { return s == 1 ? "1 second" : "\(s) seconds" }
        if s < 3600 || s % 3600 != 0 {
            let m = s / 60
            return m == 1 ? "1 minute" : "\(m) minutes"
        }
        let h = s / 3600
        return h == 1 ? "1 hour" : "\(h) hours"
    }
}
