#if DEBUG
import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Renders the listing screenshots (scripts/screenshots.sh): Mac screens of
/// 1440 × 900 points at 2x, so 2880 × 1800 pixels. The windows are the app's
/// real views with a set of demo apps, captured offscreen and placed on a
/// wallpaper with a menu bar. Debug builds only.
@MainActor
enum ScreenshotStudio {
    static let screen = CGSize(width: 1440, height: 900)
    static let windowSize = CGSize(width: 1060, height: 760)
    static let menuBarHeight: CGFloat = 24

    static func run(state: AppState) {
        // Rendering changes the app's settings (name, locked apps); never the real ones.
        guard Bundle.main.bundleIdentifier != "com.aadi.applock" else {
            print("Build with another bundle ID; scripts/screenshots.sh does this.")
            exit(1)
        }
        let args = CommandLine.arguments
        let out = args.firstIndex(of: "--render-screenshots")
            .flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
            .map { URL(fileURLWithPath: $0) } ?? URL(fileURLWithPath: "Assets")
        // FORTIFY_SCREENSHOTS=themes renders every screen in light and dark instead.
        let bothThemes = ProcessInfo.processInfo.environment["FORTIFY_SCREENSHOTS"] == "themes"
        Task {
            do {
                if bothThemes {
                    try await renderBothThemes(state: state, to: out)
                } else {
                    try await render(state: state, to: out)
                }
                exit(0)
            } catch {
                print("Screenshots failed: \(error)")
                exit(1)
            }
        }
    }

    // MARK: - The screenshots

    private static func render(state: AppState, to out: URL) async throws {
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let apps = setUpDemo(state)
        func icon(_ name: String) -> NSImage? {
            apps.first { $0.name == name }.map { state.catalog.icon(for: $0) }
        }

        // 1. The app list, grouped by category.
        state.appListLayout = .list
        state.phase = .unlocked
        var window = try await captureWindow(state: state, dark: false)
        try save(Desktop(dark: false) { AppWindow(image: window) }, dark: false, to: out, "01-protect-your-apps")

        // 2. A locked app opened: the screen is covered and the card asks for the PIN.
        try await saveLockCard(app: "WhatsApp", icon: icon("WhatsApp"), entered: 3, dark: false, to: out, "02-lock-card")

        // 3. Grid, dark.
        state.appListLayout = .grid
        window = try await captureWindow(state: state, dark: true)
        try save(Desktop(dark: true) { AppWindow(image: window) }, dark: true, to: out, "03-grid-dark")

        // 4. The card in dark, waiting for Touch ID.
        try await saveLockCard(app: "Messages", icon: icon("Messages"), entered: 0, dark: true, to: out, "04-lock-card-dark")

        // 5. Cards, with Lock All open in the menu bar.
        state.appListLayout = .cards
        window = try await captureWindow(state: state, dark: false)
        try save(Desktop(dark: false, menuBarIconHighlighted: true) {
            AppWindow(image: window)
        } overlay: {
            StatusMenu(dark: false)
        }, dark: false, to: out, "05-lock-all-from-menu-bar")

        // 6. Settings, dark: the sidebar and the Lock Card page.
        state.appListLayout = .list
        UserDefaults.standard.set(SettingsPage.lockCard.rawValue, forKey: "settingsPage")
        state.showSettings = true
        window = try await captureWindow(state: state, dark: true)
        state.showSettings = false
        try save(Desktop(dark: true) { AppWindow(image: window) }, dark: true, to: out, "06-settings-dark")

        // 7. Onboarding: the PIN.
        state.phase = .setup
        window = try await captureWindow(state: state, dark: false)
        try save(Desktop(dark: false) { AppWindow(image: window) }, dark: false, to: out, "07-create-pin")

        // 8. Onboarding: the name, dark.
        state.phase = .name
        window = try await captureWindow(state: state, dark: true)
        try save(Desktop(dark: true) { AppWindow(image: window) }, dark: true, to: out, "08-greets-you-by-name-dark")
    }

    /// Every screen, once in light and once in dark, into `light/` and `dark/`.
    private static func renderBothThemes(state: AppState, to out: URL) async throws {
        let apps = setUpDemo(state)
        func icon(_ name: String) -> NSImage? {
            apps.first { $0.name == name }.map { state.catalog.icon(for: $0) }
        }
        for dark in [false, true] {
            let folder = out.appendingPathComponent(dark ? "dark" : "light", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            func shot(_ name: String) async throws {
                let window = try await captureWindow(state: state, dark: dark)
                try save(Desktop(dark: dark) { AppWindow(image: window) }, dark: dark, to: folder, name)
            }
            state.phase = .unlocked
            state.showSettings = false

            // The app list in its three layouts.
            state.appListLayout = .grid
            try await shot("01-apps-grid")
            state.appListLayout = .cards
            try await shot("02-apps-cards")
            state.appListLayout = .list
            try await shot("03-apps-list")

            // Lock All from the menu bar.
            state.appListLayout = .grid
            let window = try await captureWindow(state: state, dark: dark)
            try save(Desktop(dark: dark, menuBarIconHighlighted: true) {
                AppWindow(image: window)
            } overlay: {
                StatusMenu(dark: dark)
            }, dark: dark, to: folder, "04-menu-bar")

            // Lock cards: standard, with a colour and a message, and private.
            try await saveLockCard(app: "WhatsApp", icon: icon("WhatsApp"), entered: 3, dark: dark, to: folder, "05-lock-card")
            try await saveLockCard(
                app: "Messages", icon: icon("Messages"), entered: 2, dark: dark, to: folder, "06-lock-card-colour",
                background: .color(dark ? 0x1C2541 : 0xE9C46A), note: "Ask Aadi before opening"
            )
            try await saveLockCard(
                app: "Photos", icon: icon("Photos"), entered: 0, dark: dark, to: folder, "07-lock-card-private",
                showsApp: false
            )

            // Every Settings page.
            for (index, page) in SettingsPage.allCases.enumerated() {
                UserDefaults.standard.set(page.rawValue, forKey: "settingsPage")
                state.showSettings = true
                try await shot(String(format: "%02d-settings-%@", 10 + index, page.rawValue))
            }
            state.showSettings = false

            // Onboarding.
            state.phase = .name
            try await shot("20-onboarding-name")
            state.phase = .setup
            try await shot("21-onboarding-pin")
            state.phase = .unlocked
        }
    }

    /// A tidy Mac: well-known apps, some of them protected.
    private static func setUpDemo(_ state: AppState) -> [InstalledApp] {
        let shown: Set<String> = [
            "Safari", "Google Chrome", "Brave Browser", "Microsoft Edge",
            "Messages", "Mail", "WhatsApp", "Slack", "FaceTime", "zoom.us",
            "Notes", "Notion", "Calendar", "Reminders", "Keynote",
            "Photos", "Music", "TV", "Podcasts", "Books", "Preview",
            "Visual Studio Code", "Xcode", "Postman", "ChatGPT", "Claude", "System Settings",
        ]
        let locked: Set<String> = [
            "Safari", "Google Chrome", "Messages", "Mail", "WhatsApp", "Slack",
            "Notes", "Notion", "Photos", "ChatGPT", "Claude",
        ]
        let apps = AppCatalog.scan().filter { shown.contains($0.name) }
        state.catalog.showForScreenshots(apps)
        for app in apps { state.store.setLocked(app.id, locked.contains(app.name)) }
        state.userName = "Aadi"
        state.groupByCategory = true
        state.store.useTouchID = true
        state.store.lockShortcut = .lockAppDefault
        return apps
    }

    private static func saveLockCard(
        app: String, icon: NSImage?, entered: Int, dark: Bool, to out: URL, _ name: String,
        background: LockCard.Background = .standard, showsApp: Bool = true, note: String? = nil
    ) async throws {
        let shield = ShieldView()
        // As ShieldView.identity: the private card's shield doesn't name the app either.
        shield.update(name: showsApp ? app : "This app", icon: showsApp ? icon : NSApp.applicationIconImage)
        let shieldImage = try await capture(view: shield, size: screen, dark: dark)

        let model = NotchModel()
        model.expanded = true
        model.visible = true
        model.hasNotch = false
        model.appName = app
        model.showsApp = showsApp
        model.icon = showsApp ? icon : nil
        model.note = note
        model.background = background
        model.pinLength = 6
        model.entered = String(repeating: "1", count: entered)
        model.biometricsAvailable = true
        model.notchSize = CGSize(width: 190, height: 30)
        model.expandedSize = CGSize(width: 390, height: 198)
        // Room around the card for its own shadow.
        let margin: CGFloat = 60
        let cardArea = CGSize(width: model.expandedSize.width + margin * 2, height: model.expandedSize.height + margin)
        let card = try await capture(
            NotchLockView(model: model).frame(width: cardArea.width, height: cardArea.height),
            size: cardArea, dark: dark
        )

        try save(ZStack(alignment: .top) {
            Image(nsImage: shieldImage).resizable()
            Image(nsImage: card)
                .resizable()
                .frame(width: cardArea.width, height: cardArea.height)
        }, dark: dark, to: out, name)
    }

    // MARK: - Capturing

    /// The main window's content, laid out in a window like the app's own
    /// (transparent title bar over the content), without its frame.
    private static func captureWindow(state: AppState, dark: Bool) async throws -> NSImage {
        try await capture(RootView().environment(state), size: windowSize, dark: dark, titled: true)
    }

    private static func capture<V: View>(_ view: V, size: CGSize, dark: Bool, titled: Bool = false) async throws -> NSImage {
        try await capture(view: NSHostingView(rootView: view), size: size, dark: dark, titled: titled)
    }

    private static func capture(view: NSView, size: CGSize, dark: Bool, titled: Bool = false) async throws -> NSImage {
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: titled ? [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView] : [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.isOpaque = titled
        window.backgroundColor = titled ? .windowBackgroundColor : .clear
        window.contentView = view
        window.setContentSize(size)
        window.orderFrontRegardless()
        window.setFrameOrigin(NSPoint(x: -6000, y: -6000))
        // Lets .task / onAppear run and lazy stacks fill in.
        try await Task.sleep(for: .milliseconds(900))
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()

        let bounds = view.bounds
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * 2), pixelsHigh: Int(bounds.height * 2),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { throw StudioError.bitmap }
        rep.size = bounds.size
        view.cacheDisplay(in: bounds, to: rep)
        window.orderOut(nil)
        window.contentView = nil

        let image = NSImage(size: bounds.size)
        image.addRepresentation(rep)
        return image
    }

    private static func save<V: View>(_ scene: V, dark: Bool, to dir: URL, _ name: String) throws {
        let renderer = ImageRenderer(content: scene
            .frame(width: screen.width, height: screen.height)
            .clipped()
            .environment(\.colorScheme, dark ? .dark : .light))
        renderer.scale = 2
        guard let image = renderer.cgImage else { throw StudioError.render(name) }
        let url = dir.appendingPathComponent("\(name).png")
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw StudioError.write(url) }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw StudioError.write(url) }
        print("Saved \(url.path) (\(image.width) × \(image.height))")
    }

    enum StudioError: Error {
        case bitmap
        case render(String)
        case write(URL)
    }
}

// MARK: - Scene pieces

/// Wallpaper and menu bar, with the window centered below the menu bar.
private struct Desktop<Content: View, Overlay: View>: View {
    let dark: Bool
    var menuBarIconHighlighted = false
    @ViewBuilder let content: Content
    @ViewBuilder let overlay: Overlay

    var body: some View {
        ZStack(alignment: .top) {
            Wallpaper(dark: dark)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, ScreenshotStudio.menuBarHeight)
            MenuBar(dark: dark, iconHighlighted: menuBarIconHighlighted)
            overlay
        }
    }
}

extension Desktop where Overlay == EmptyView {
    init(dark: Bool, menuBarIconHighlighted: Bool = false, @ViewBuilder content: () -> Content) {
        self.init(dark: dark, menuBarIconHighlighted: menuBarIconHighlighted, content: content, overlay: { EmptyView() })
    }
}

/// Soft forest-and-lime light, in Fortify's colors.
private struct Wallpaper: View {
    let dark: Bool

    var body: some View {
        ZStack {
            LinearGradient(
                colors: dark ? [.hex(0x0D1610), .hex(0x070A08)] : [.hex(0xF3F2EA), .hex(0xDCE8D3)],
                startPoint: .top, endPoint: .bottom
            )
            glow(dark ? 0x3E5F22 : 0xC9E39A, at: UnitPoint(x: 0.3, y: 0.62), radius: 760, opacity: dark ? 0.55 : 0.85)
            glow(dark ? 0x1C4630 : 0x9CC7A6, at: UnitPoint(x: 0.92, y: 0.9), radius: 820, opacity: dark ? 0.6 : 0.75)
            glow(dark ? 0x162A1E : 0xF7F4E8, at: UnitPoint(x: 0.85, y: 0.05), radius: 640, opacity: dark ? 0.7 : 0.9)
            glow(dark ? 0x0F3B2E : 0x7FAE8C, at: UnitPoint(x: 0.0, y: 1.0), radius: 620, opacity: dark ? 0.55 : 0.55)
        }
    }

    private func glow(_ color: UInt32, at center: UnitPoint, radius: CGFloat, opacity: Double) -> some View {
        RadialGradient(
            colors: [Color.hex(color, alpha: opacity), Color.hex(color, alpha: 0)],
            center: center, startRadius: 0, endRadius: radius
        )
    }
}

private struct MenuBar: View {
    let dark: Bool
    var iconHighlighted = false

    private var clock: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE d MMM  h:mm a"
        return formatter.string(from: Date())
    }

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 22) {
                Image(systemName: "apple.logo").font(.system(size: 14, weight: .medium))
                Text(AppInfo.name).fontWeight(.bold)
                Text("Edit")
                Text("Window")
            }
            Spacer()
            HStack(spacing: 18) {
                FortressShape()
                    .fill(style: FillStyle(eoFill: true))
                    .frame(width: 26, height: 26)
                    .frame(width: 30, height: 20)
                    .background {
                        if iconHighlighted {
                            Capsule().fill(Color.primary.opacity(0.14))
                        }
                    }
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                Image(systemName: "switch.2")
                Text(clock)
            }
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(dark ? Color.white : Color.black.opacity(0.85))
        .padding(.horizontal, 20)
        .frame(height: ScreenshotStudio.menuBarHeight)
    }
}

/// A captured window with macOS's frame: rounded corners, hairline edge,
/// traffic lights and shadow.
private struct AppWindow: View {
    let image: NSImage
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        Image(nsImage: image)
            .resizable()
            .frame(width: ScreenshotStudio.windowSize.width, height: ScreenshotStudio.windowSize.height)
            .overlay(alignment: .topLeading) { TrafficLights().padding(.leading, 16).padding(.top, 16) }
            .clipShape(shape)
            .overlay(shape.strokeBorder(colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.12), lineWidth: 0.5))
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.55 : 0.22), radius: 50, y: 28)
            .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
    }
}

private struct TrafficLights: View {
    var body: some View {
        HStack(spacing: 8) {
            ForEach([0xFF5F57, 0xFEBC2E, 0x28C840] as [UInt32], id: \.self) { color in
                Circle()
                    .fill(Color.hex(color))
                    .overlay(Circle().strokeBorder(Color.black.opacity(0.12), lineWidth: 0.5))
                    .frame(width: 12, height: 12)
            }
        }
    }
}

/// The menu bar icon's menu (AppDelegate.setMenuBarIcon), open on Lock All.
private struct StatusMenu: View {
    let dark: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            item("Open \(AppInfo.name)")
            item("Lock All Apps Now", highlighted: true)
            separator
            item("Settings…")
            separator
            item("Quit \(AppInfo.name)…")
        }
        .padding(5)
        .frame(width: 236)
        .background(dark ? Color.hex(0x2A2D2A, alpha: 0.97) : Color.hex(0xF6F6F4, alpha: 0.97), in: shape)
        .overlay(shape.strokeBorder(dark ? Color.white.opacity(0.14) : Color.black.opacity(0.1), lineWidth: 0.5))
        .shadow(color: .black.opacity(dark ? 0.5 : 0.2), radius: 18, y: 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        // Under the Fortify icon in MenuBar.
        .padding(.top, ScreenshotStudio.menuBarHeight + 4)
        .padding(.trailing, 236 - 30)
    }

    private func item(_ title: String, highlighted: Bool = false) -> some View {
        Text(title)
            .font(.system(size: 13))
            .foregroundStyle(highlighted ? Color.white : (dark ? Color.white : Color.black.opacity(0.88)))
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
            .background(highlighted ? Color.hex(0x0A84FF) : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private var separator: some View {
        Rectangle()
            .fill(dark ? Color.white.opacity(0.12) : Color.black.opacity(0.1))
            .frame(height: 1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
    }
}
#endif
