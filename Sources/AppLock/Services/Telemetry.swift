import AppKit
import Observation
import OSLog

private let telemetryLog = Logger(subsystem: "com.aadi.applock", category: "telemetry")

/// Anonymous usage reports, only after the user says yes (off by default).
///
/// While sharing is on, Fortify counts how often features are used, on this
/// Mac, and sends the counts with a snapshot of its settings at most once a
/// day. Never sent: which apps are locked, app names, the user's name, the
/// PIN or anything about it, the lock card message, or anything that
/// identifies the Mac. docs/TELEMETRY.md lists every field; "What's sent"
/// in the app shows the same, with this Mac's own report.
@MainActor
@Observable
final class Telemetry {
    static let shared = Telemetry()

    /// Where reports go: the Worker in telemetry/. nil sends nothing.
    /// Debug builds use FORTIFY_TELEMETRY_URL instead (e.g. `wrangler dev`),
    /// and only log the report when it isn't set.
    static let productionEndpoint: URL? = URL(string: "https://telemetry.getfortify.app/v1/report")

    /// Things worth counting. The raw value is the name sent to the server.
    enum Counter: String, CaseIterable {
        case lockCardShown
        case unlockCardTouchID, unlockCardPIN
        case unlockMainTouchID, unlockMainPIN
        case touchIDFailed, wrongPIN
        case pinReset, pinChanged
        case lockShortcut, lockAllShortcut
        case lockAllMenu, lockAppMenu
        case appLocked, appUnlocked
        case lockAllInList, unlockAllInList
    }

    private enum Key {
        static let enabled = "telemetry.enabled"
        static let answered = "telemetry.answered"
        static let installID = "telemetry.installID"
        static let counters = "telemetry.counters"
        static let lastSentDay = "telemetry.lastSentDay"
    }

    /// The user agreed to share anonymous usage.
    private(set) var isEnabled: Bool
    /// The user has said yes or no (in the prompt or in Settings).
    private(set) var hasAnswered: Bool

    /// Show the "Help make Fortify better" card.
    var shouldAsk: Bool { isActive && !hasAnswered }

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private weak var state: AppState?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var sending = false
    /// Previews and screenshot renders never count or send.
    @ObservationIgnored private let isActive = !isRunningForPreviews && !isRenderingScreenshots

    private init() {
        isEnabled = defaults.bool(forKey: Key.enabled)
        hasAnswered = defaults.bool(forKey: Key.answered)
    }

    // MARK: Consent

    func setEnabled(_ enabled: Bool) {
        hasAnswered = true
        defaults.set(true, forKey: Key.answered)
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        defaults.set(enabled, forKey: Key.enabled)
        if enabled {
            defaults.set(UUID().uuidString.lowercased(), forKey: Key.installID)
            telemetryLog.notice("Anonymous usage sharing turned on")
            send(.optIn)
        } else {
            // Nothing is kept or sent once it's off: a later yes starts as a new install.
            defaults.removeObject(forKey: Key.installID)
            defaults.removeObject(forKey: Key.counters)
            defaults.removeObject(forKey: Key.lastSentDay)
            telemetryLog.notice("Anonymous usage sharing turned off")
        }
    }

    // MARK: Counting

    func count(_ counter: Counter) {
        guard isEnabled, isActive else { return }
        var counters = storedCounters
        counters[counter.rawValue, default: 0] += 1
        defaults.set(counters, forKey: Key.counters)
    }

    // MARK: Sending

    /// Starts the daily check. A first look a minute after launch, once the
    /// app list has loaded; then hourly, sending when a new UTC day has begun.
    func start(state: AppState) {
        guard isActive else { return }
        self.state = state
        timer?.invalidate()
        let timer = Timer(timeInterval: 60 * 60, repeats: true) { _ in
            MainActor.assumeIsolated { Telemetry.shared.sendDailyIfDue() }
        }
        timer.tolerance = 5 * 60
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in
            self?.sendDailyIfDue()
        }
    }

    private func sendDailyIfDue() {
        guard isEnabled,
              TelemetrySchedule.isDue(lastSentDay: defaults.string(forKey: Key.lastSentDay), now: Date())
        else { return }
        send(.daily)
    }

    private func send(_ kind: TelemetryReport.Kind) {
        guard isActive, isEnabled, !sending, let report = makeReport(kind) else { return }
        guard let body = try? JSONEncoder().encode(report) else { return }

        guard let endpoint = Self.endpoint else {
            #if DEBUG
            telemetryLog.notice("Would send (no endpoint): \(String(decoding: body, as: UTF8.self), privacy: .public)")
            #endif
            return
        }

        var request = URLRequest(url: endpoint, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        sending = true
        let sentCounters = report.counters
        let day = TelemetrySchedule.day(of: Date())

        Self.session.dataTask(with: request) { _, response, error in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let errorText = error?.localizedDescription
            DispatchQueue.main.async {
                Telemetry.shared.finished(status: status, error: errorText, sentCounters: sentCounters, day: day)
            }
        }.resume()
    }

    private func finished(status: Int, error: String?, sentCounters: [String: Int], day: String) {
        sending = false
        // Turned off while it was in flight: what's left was already cleared.
        guard isEnabled else { return }
        guard (200..<300).contains(status) else {
            telemetryLog.notice("Usage report not sent (status \(status), \(error ?? "no error", privacy: .public)); trying again later")
            return
        }
        defaults.set(TelemetrySchedule.remaining(storedCounters, after: sentCounters), forKey: Key.counters)
        defaults.set(day, forKey: Key.lastSentDay)
        telemetryLog.notice("Usage report sent")
    }

    /// No cookies, no cache, nothing kept between requests.
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    private static var endpoint: URL? {
        #if DEBUG
        return ProcessInfo.processInfo.environment["FORTIFY_TELEMETRY_URL"].flatMap(URL.init(string:))
        #else
        return productionEndpoint
        #endif
    }

    // MARK: The report

    private var storedCounters: [String: Int] {
        defaults.dictionary(forKey: Key.counters) as? [String: Int] ?? [:]
    }

    /// The next daily report from this Mac, exactly as it would be sent, for
    /// "What's sent". Before sharing is on there's no ID yet; a note stands in.
    func previewReport() -> String {
        let installID = defaults.string(forKey: Key.installID) ?? "(made when you turn sharing on)"
        guard let report = makeReport(.daily, installID: installID) else { return "" }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(report)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    private func makeReport(_ kind: TelemetryReport.Kind, installID: String? = nil) -> TelemetryReport? {
        guard let installID = installID ?? defaults.string(forKey: Key.installID) else { return nil }
        let info = Bundle.main.infoDictionary ?? [:]
        let os = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "x86_64"
        #endif
        return TelemetryReport(
            kind: kind,
            installID: installID,
            appVersion: info["CFBundleShortVersionString"] as? String ?? "?",
            build: info["CFBundleVersion"] as? String ?? "?",
            os: "\(os.majorVersion).\(os.minorVersion)",
            arch: arch,
            settings: settingsSnapshot(),
            counters: storedCounters
        )
    }

    /// Fortify's setup as counts, switches and short words.
    private func settingsSnapshot() -> [String: TelemetryReport.Value] {
        var settings: [String: TelemetryReport.Value] = [
            "accessibility": .bool(AppHider.hasAccessibility),
            "startAtLogin": .bool(LoginItem.isEnabled),
            "touchID": .text(String(describing: Biometrics.status)),
        ]
        guard let state else { return settings }
        let store = state.store

        settings["lockedApps"] = .int(store.lockedIDs.count)
        // Which kinds of apps get locked, by category only: never which apps.
        let installed = Dictionary(state.catalog.apps.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var byCategory: [String: Int] = [:]
        for id in store.lockedIDs {
            let category = installed[id].map { state.category(of: $0).rawValue } ?? "notInstalled"
            byCategory[category, default: 0] += 1
        }
        for (category, count) in byCategory { settings["locked.\(category)"] = .int(count) }

        settings["useTouchID"] = .bool(store.useTouchID)
        settings["relockWhenLeaving"] = .bool(store.relockWhenLeaving)
        settings["awayLockMinutes"] = .int(Int(store.awayLockAfter / 60))
        settings["lockShortcut"] = .text(Self.describe(store.lockShortcut, default: .lockAppDefault))
        settings["lockAllShortcut"] = .text(Self.describe(store.lockAllShortcut, default: .lockAllDefault))
        settings["cardShowsApp"] = .bool(store.cardShowsApp)
        settings["cardHasMessage"] = .bool(!store.cardMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        settings["hasName"] = .bool(!state.userName.isEmpty)
        settings["theme"] = .text(state.theme.rawValue)
        settings["layout"] = .text(state.appListLayout.rawValue)
        settings["groupByCategory"] = .bool(state.groupByCategory)
        settings["menuBarIcon"] = .bool(state.showMenuBarIcon)
        return settings
    }

    /// "off", "default" or "custom": never the keys themselves.
    private static func describe(_ combo: KeyCombo?, default standard: KeyCombo) -> String {
        guard let combo else { return "off" }
        return combo.sameKeys(as: standard) ? "default" : "custom"
    }
}
