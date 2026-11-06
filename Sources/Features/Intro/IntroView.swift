import SwiftUI
import AppKit

/// The mission briefing: what Agent Duck does, in four short groups. Shown once
/// after setup or an update, and on demand from Help and About.
struct IntroView: View {
    /// Closes the window that hosts the briefing.
    let dismiss: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.lg) {
                header
                ForEach(IntroGroup.all.indices, id: \.self) { index in
                    let group = IntroGroup.all[index]
                    SettingsSection(title: group.title, symbol: group.symbol) {
                        VStack(alignment: .leading, spacing: Theme.Space.md) {
                            ForEach(group.items.indices, id: \.self) { itemIndex in
                                IntroItemRow(item: group.items[itemIndex])
                            }
                        }
                    }
                }
                // Signing is the one thing the briefing cannot do for the user,
                // so it is stated plainly here as well as in the setup flow.
                HStack(alignment: .top, spacing: Theme.Space.sm) {
                    Image(systemName: "exclamationmark.shield")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.Colors.accentYellow)
                    Text("Field requirement: the full Xcode. Sign in at Xcode → Settings → Accounts so every extension carries proper papers.")
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button("Accept the mission") { dismiss() }
                    .buttonStyle(.raycastPrimary)
                    .keyboardShortcut(.defaultAction)
                    .frame(maxWidth: .infinity)
            }
            .padding(Theme.Space.xl)
        }
        .frame(width: 560)
        .background(Theme.Colors.canvas)
    }

    private var header: some View {
        VStack(spacing: Theme.Space.sm) {
            Image(nsImage: NSImage(named: NSImage.applicationIconName) ?? NSImage())
                .resizable()
                .frame(width: 96, height: 96)
            Text("Your undercover operative inside Safari. Mission: get your Chrome extensions across the border, safely and quietly.")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .multilineTextAlignment(.center)
            Text("Agent Duck reporting for duty.")
                .font(Theme.Font.displayLG())
                .foregroundStyle(Theme.Colors.ink)
                .multilineTextAlignment(.center)
            Text("CLASSIFIED")
                .font(Theme.Font.caption())
                .tracking(1.2)
                .foregroundStyle(Theme.Colors.primary)
                .padding(.horizontal, Theme.Space.sm)
                .padding(.vertical, 2)
                .overlay(Capsule().stroke(Theme.Colors.primary, lineWidth: 1))
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, Theme.Space.sm)
    }
}

private struct IntroItemRow: View {
    let item: IntroItem

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.md) {
            Image(systemName: item.symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.Colors.primary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                Text(item.detail)
                    .font(Theme.Font.body())
                    .foregroundStyle(Theme.Colors.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct IntroItem {
    let symbol: String
    let detail: LocalizedStringKey
}

private struct IntroGroup {
    let title: LocalizedStringKey
    let symbol: String
    let items: [IntroItem]

    static let all: [IntroGroup] = [
        IntroGroup(title: "Mission 1: Extraction", symbol: "shippingbox.fill", items: [
            IntroItem(symbol: "tray.and.arrow.down.fill",
                      detail: "Drop a .crx, .zip or .xpi, a folder, or a Chrome Web Store link. The agent handles the rest."),
            IntroItem(symbol: "square.and.arrow.down.on.square.fill",
                      detail: "Raids Chrome, Brave, Arc, Edge, Vivaldi and Opera to bring a whole squad over at once."),
            IntroItem(symbol: "gearshape.2",
                      detail: "Brings each extension's settings along. Nothing gets left behind."),
            IntroItem(symbol: "safari.fill",
                      detail: "Plants an Add to Safari button right on the Chrome Web Store."),
            IntroItem(symbol: "checkmark.seal",
                      detail: "Scouts every extension for compatibility before the operation."),
        ]),
        IntroGroup(title: "Mission 2: Field Security", symbol: "shield.lefthalf.filled", items: [
            IntroItem(symbol: "stethoscope",
                      detail: "Patrols your extensions at launch and every 6 hours, and reports anything Safari can't load."),
            IntroItem(symbol: "wrench.and.screwdriver.fill",
                      detail: "Fix all re-signs or re-registers every casualty in one go."),
            IntroItem(symbol: "signature",
                      detail: "Forges nothing: re-signs with your own Apple Development certificate."),
            IntroItem(symbol: "bell.badge",
                      detail: "Warns you 30 days before your credentials expire."),
            IntroItem(symbol: "trash",
                      detail: "Covers its tracks when you remove an extension."),
        ]),
        IntroGroup(title: "Mission 3: Gadget Lab", symbol: "wrench.and.screwdriver.fill", items: [
            IntroItem(symbol: "ladybug",
                      detail: "Debug builds with a log you can actually read."),
            IntroItem(symbol: "sidebar.right",
                      detail: "Side-panel query overrides and page scripts for the tricky targets."),
        ]),
        IntroGroup(title: "Mission 4: Cover Story", symbol: "theatermasks.fill", items: [
            IntroItem(symbol: "character.bubble",
                      detail: "Fluent in English and Tiếng Việt."),
            IntroItem(symbol: "shippingbox",
                      detail: "Carries its own Node. The engine updates itself."),
            IntroItem(symbol: "arrow.down.app",
                      detail: "New orders arrive by secure drop, through Sparkle."),
        ]),
    ]
}

/// Owns the briefing window, built the same way as the Settings window. It opens
/// once, automatically, after setup or an update, and on demand from Help and About.
@MainActor
final class IntroWindow: NSWindowController, NSWindowDelegate {
    /// The release that introduced the briefing. The automatic showing stops once a
    /// user has seen it at this version or later.
    static let introducedIn = "1.6.0"
    private static let seenVersionKey = "intro.seenVersion"
    private static var shared: IntroWindow?

    /// Shows the briefing automatically when it is due. It waits until setup is
    /// complete and no setup flow is on screen, so it never stacks on top of setup.
    static func showIfDue() {
        guard SetupFlow.shared.isComplete, !SetupFlow.shared.isActive else { return }
        let defaults = UserDefaults.standard
        let seen = defaults.string(forKey: seenVersionKey) ?? "0"
        guard CLIUpdater.semverLess(seen, introducedIn) else { return }
        defaults.set(introducedIn, forKey: seenVersionKey)
        show()
    }

    static func show() {
        if shared == nil { shared = IntroWindow() }
        // Quitting to the menu bar drops the Dock icon; a window needs it back.
        NSApp.setActivationPolicy(.regular)
        shared?.showWindow(nil)
    }

    private init() {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: CGSize(width: 560, height: 640)),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false)
        super.init(window: window)
        window.title = String(localized: "Mission Briefing")
        window.center()
        window.delegate = self
        window.contentViewController = NSHostingController(
            rootView: IntroView(dismiss: { [weak window] in window?.close() })
                .tint(Theme.Colors.primary))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        Self.shared = nil
    }
}
