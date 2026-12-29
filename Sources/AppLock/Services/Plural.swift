/// A count with its noun, as people say it: "1 app", "2 apps", "0 apps".
/// Used for on-screen text and VoiceOver labels alike, so they always agree.
enum Plural {
    static func count(_ n: Int, _ singular: String, plural: String? = nil) -> String {
        "\(n) \(n == 1 ? singular : plural ?? singular + "s")"
    }
}
