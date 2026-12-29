import Foundation

/// One anonymous usage report, exactly as it is sent. docs/TELEMETRY.md lists
/// every field; keep the two in step.
struct TelemetryReport: Codable, Equatable, Sendable {
    /// Bumped when a field changes meaning, so old and new reports can be told apart.
    static let currentSchema = 1

    enum Kind: String, Codable, Sendable {
        /// Sent once, right after the user says yes.
        case optIn = "opt_in"
        /// At most one a day while sharing is on.
        case daily
    }

    /// A setting's value: a switch, a number or a short word.
    enum Value: Codable, Equatable, Sendable {
        case bool(Bool)
        case int(Int)
        case text(String)

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .bool(let value): try container.encode(value)
            case .int(let value): try container.encode(value)
            case .text(let value): try container.encode(value)
            }
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let value = try? container.decode(Bool.self) {
                self = .bool(value)
            } else if let value = try? container.decode(Int.self) {
                self = .int(value)
            } else {
                self = .text(try container.decode(String.self))
            }
        }
    }

    var schema = Self.currentSchema
    var kind: Kind
    /// Random, made when sharing is turned on and thrown away when it's turned
    /// off. Not derived from the Mac, the user or their Apple ID.
    var installID: String
    var appVersion: String
    var build: String
    /// macOS major.minor, e.g. "15.2".
    var os: String
    /// "arm64" or "x86_64".
    var arch: String
    /// How Fortify is set up right now. No app names, no name, no PIN.
    var settings: [String: Value]
    /// How often things happened since the last report that got through.
    var counters: [String: Int]
}

/// When reports are due. Days are UTC, matching the server.
enum TelemetrySchedule {
    static func day(of date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// A daily report is due once per UTC day.
    static func isDue(lastSentDay: String?, now: Date) -> Bool {
        lastSentDay != day(of: now)
    }

    /// Counters left after a report got through: what happened while it was in flight.
    static func remaining(_ current: [String: Int], after sent: [String: Int]) -> [String: Int] {
        var left = current
        for (key, count) in sent {
            let value = (left[key] ?? 0) - count
            left[key] = value > 0 ? value : nil
        }
        return left
    }
}
