// Writes the Sparkle appcast for one release to stdout. Called by make-dmg.sh.
//
// The update window's notes come from Resources/WhatsNew.json, the same file
// the app's What's New screen shows, so the two never disagree.
//
// Usage: swift scripts/make_appcast.swift <version> <build> <min-macos> <dmg-url> <enclosure-attributes> <WhatsNew.json>
//   <enclosure-attributes> is what `sign_update` prints for the DMG:
//   sparkle:edSignature="…" length="…"
import Foundation

let a = Array(CommandLine.arguments.dropFirst())
guard a.count == 6 else {
    FileHandle.standardError.write(Data("usage: make_appcast.swift <version> <build> <min-macos> <dmg-url> <enclosure-attributes> <WhatsNew.json>\n".utf8))
    exit(2)
}
let (version, build, minOS, url, enclosure, notesPath) = (a[0], a[1], a[2], a[3], a[4], a[5])

struct Feature: Decodable { let symbol: String; let title: String; let detail: String }
struct Notes: Decodable { let version: String; let summary: String; let features: [Feature] }

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("make_appcast: \(message)\n".utf8))
    exit(1)
}

guard let data = FileManager.default.contents(atPath: notesPath),
      let notes = try? JSONDecoder().decode(Notes.self, from: data) else { fail("can't read \(notesPath)") }
guard notes.version == version else {
    fail("WhatsNew.json describes \(notes.version), but this build is \(version). Update the notes first.")
}
guard enclosure.contains("sparkle:edSignature=\""), enclosure.contains("length=\"") else {
    fail("the enclosure has no EdDSA signature: \(enclosure)")
}

func escape(_ text: String) -> String {
    text.replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;")
        .replacingOccurrences(of: "\"", with: "&quot;")
}

let items = notes.features
    .map { "        <li><strong>\(escape($0.title))</strong>: \(escape($0.detail))</li>" }
    .joined(separator: "\n")

let date: String = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = TimeZone(identifier: "UTC")
    f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
    return f.string(from: Date())
}()

print("""
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Fortify: App Lock</title>
    <link>https://getfortify.app</link>
    <language>en</language>
    <item>
      <title>Version \(escape(version))</title>
      <pubDate>\(date)</pubDate>
      <sparkle:version>\(escape(build))</sparkle:version>
      <sparkle:shortVersionString>\(escape(version))</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>\(escape(minOS))</sparkle:minimumSystemVersion>
      <description><![CDATA[
        <p>\(escape(notes.summary))</p>
        <ul>
\(items)
        </ul>
      ]]></description>
      <enclosure url="\(escape(url))" type="application/octet-stream" \(enclosure)/>
    </item>
  </channel>
</rss>
""")
