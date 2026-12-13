import SwiftUI
import AppKit

/// The Welcome (standard) / Mission Briefing (agent) window: a tour of four
/// pages. Page one says why the app exists; pages two to four walk the three
/// steps in turn. The mark stays above the changing page and shrinks to a
/// companion once the tour leaves the hero, and the footer stays put so the
/// reader can always turn the page or close the window. A fresh install sees it
/// once after setup; upgraders get What's New instead (see `WhatsNewView`). It
/// can also be opened from the Help menu. Agent mode adds the CLASSIFIED stamp
/// under the hero subtitle.
struct IntroView: View {
    /// Closes the window that hosts the briefing.
    let dismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appMode) private var mode
    /// Flips once when the window's content appears; the mark and the footer key
    /// their reveal off it, while each page reveals its own blocks.
    @State private var shown = false
    /// 0 is the hero page, 1...3 are the three steps.
    @State private var currentPage = 0
    /// The edge the incoming page slides from. Set before the page changes, so the
    /// outgoing page reads the edge it leaves by.
    @State private var direction: PageDirection = .forward
    /// Each page turn adds one, so the mark pulses and drifts once per turn and
    /// rests at identity afterwards.
    @State private var markPulse: Double = 0
    @State private var markDrift: Double = 0

    private static let items: [IntroItem] = [
        IntroItem(symbol: "1.circle.fill",
                  titleKey: "briefing.item1.title", detailKey: "briefing.item1.desc"),
        IntroItem(symbol: "2.circle.fill",
                  titleKey: "briefing.item2.title", detailKey: "briefing.item2.desc"),
        IntroItem(symbol: "3.circle.fill",
                  titleKey: "briefing.item3.title", detailKey: "briefing.item3.desc"),
    ]

    /// The hero page plus one page per step.
    private static let pageCount = items.count + 1

    private var isLastPage: Bool { currentPage == Self.pageCount - 1 }

    var body: some View {
        VStack(spacing: Theme.Space.lg) {
            stage
            footer
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.Colors.canvas)
        .background(arrowKeys)
        .onAppear { shown = true }
    }

    /// The app's mascot above the page: full size on the hero, a smaller companion
    /// on the steps. Each turn pulses, drifts and tips it once, then it rests.
    private var mark: some View {
        DuckMark(look: .followMode, size: 88)
            .scaleEffect(currentPage == 0 ? 1 : 0.58)
            .animation(reduceMotion ? Theme.Motion.fade : Theme.Motion.gentle, value: currentPage)
            .rotationEffect(.degrees(markTilt))
            .animation(reduceMotion ? Theme.Motion.fade : Theme.Motion.bouncy, value: currentPage)
            .modifier(Pulse(phase: markPulse, amount: 0.10))
            .modifier(Drift(phase: markDrift, amount: 5))
            .frame(width: 88, height: 88)
            .accessibilityHidden(true)
            .modifier(Staggered(index: 0, shown: shown, reduceMotion: reduceMotion))
    }

    /// A small tip toward the step being read. Reduce Motion keeps it upright.
    private var markTilt: Double {
        guard !reduceMotion else { return 0 }
        switch currentPage {
        case 1: return -3
        case 2: return 3
        default: return 0
        }
    }

    /// The mark and the changing page, centered together between the title bar
    /// and the footer so they read as one cluster. The mark sits outside the
    /// page, so it never slides with it, and it scrolls only when the window is
    /// too short or the text too large.
    private var stage: some View {
        GeometryReader { geo in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    VStack(spacing: Theme.Space.lg) {
                        mark
                        page
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: geo.size.height)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    /// The page on screen. The identity changes with the page number, so SwiftUI
    /// swaps one page for the next and runs the transition between them.
    @ViewBuilder private var page: some View {
        Group {
            if currentPage == 0 {
                IntroHeroPage(titleKey: "briefing.header.title",
                              subtitleKey: "briefing.header.subtitle")
            } else {
                IntroStepPage(stepNumber: currentPage,
                              totalSteps: Self.items.count,
                              item: Self.items[currentPage - 1])
            }
        }
        .id(currentPage)
        .transition(pageTransition)
    }

    /// A page slides in from the edge the reader is heading toward and the old one
    /// leaves by the opposite edge. Reduce Motion keeps the cross-fade only.
    private var pageTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let entering: Edge = direction == .forward ? .trailing : .leading
        let leaving: Edge = direction == .forward ? .leading : .trailing
        return .asymmetric(insertion: .move(edge: entering).combined(with: .opacity),
                           removal: .move(edge: leaving).combined(with: .opacity))
    }

    /// Back, page dots and the primary action. It stays at the bottom of the
    /// window instead of travelling with the page.
    private var footer: some View {
        ZStack {
            HStack(spacing: Theme.Space.sm) {
                backButton
                Spacer(minLength: Theme.Space.sm)
                primaryAction
            }
            pageDots
        }
        .frame(height: 36)
        .modifier(Staggered(index: 2, shown: shown, reduceMotion: reduceMotion))
    }

    /// Hidden on the first page, where there is nowhere to go back to, but kept in
    /// place so the dots and the primary action do not shift.
    private var backButton: some View {
        Button { goTo(currentPage - 1) } label: {
            CopyText("briefing.page.back")
        }
        .buttonStyle(.secondary)
        .opacity(currentPage == 0 ? 0 : 1)
        .disabled(currentPage == 0)
        .accessibilityHidden(currentPage == 0)
        .animation(reduceMotion ? Theme.Motion.fade : Theme.Motion.micro, value: currentPage)
    }

    /// Turns the page on the first three pages and closes the window on the last,
    /// where the closing button already carries Return and Esc.
    private var primaryAction: some View {
        Group {
            if isLastPage {
                IntroCloseButton(titleKey: "briefing.action.cta", shown: shown, index: 0,
                                 expands: false, action: dismiss)
            } else {
                Button { goTo(currentPage + 1) } label: {
                    CopyText("briefing.page.next").frame(minWidth: 112)
                }
                .buttonStyle(.primary)
                .keyboardShortcut(.defaultAction)
                .background(escapeTwin)
            }
        }
        .transition(.opacity)
        .animation(reduceMotion ? Theme.Motion.fade : Theme.Motion.snappy, value: currentPage)
    }

    /// Esc closes the window from every page. The closing button carries its own
    /// twin on the last page, so only the earlier pages add one here.
    private var escapeTwin: some View {
        Button(action: dismiss) { EmptyView() }
            .keyboardShortcut(.cancelAction)
            .opacity(0)
            .accessibilityHidden(true)
    }

    /// One dot per page, the current one stretched and tinted. A dot is a button,
    /// so a reader can jump straight to a page instead of turning through them.
    private var pageDots: some View {
        HStack(spacing: Theme.Space.xs) {
            ForEach(0..<Self.pageCount, id: \.self) { index in
                Button { goTo(index) } label: {
                    Capsule()
                        // A dot is a button and a page indicator, so it is a UI
                        // component: 3:1 against the canvas, which `ash` at any
                        // opacity never reached. `mute` at 80% clears it in both
                        // schemes while staying quieter than the filled current dot.
                        .fill(index == currentPage
                              ? Theme.Colors.primary
                              : Theme.Colors.mute.opacity(0.80))
                        .frame(width: index == currentPage ? 22 : 8, height: 8)
                        .scaleEffect(index == currentPage && !reduceMotion ? 1.08 : 1)
                        .frame(minWidth: 20, minHeight: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: copy("briefing.page.dot",
                                                        mode: mode,
                                                        args: [index + 1, Self.pageCount])))
                .accessibilityAddTraits(index == currentPage ? .isSelected : [])
            }
        }
        .animation(reduceMotion ? Theme.Motion.fade : Theme.Motion.bouncy, value: currentPage)
    }

    /// The arrow keys turn the page from anywhere in the window, whatever holds
    /// focus. `goTo` clamps, so an arrow at either end is a no-op — the right arrow
    /// on the last page must not close the window.
    private var arrowKeys: some View {
        HStack(spacing: 0) {
            Button { goTo(currentPage - 1) } label: { EmptyView() }
                .keyboardShortcut(.leftArrow, modifiers: [])
            Button { goTo(currentPage + 1) } label: { EmptyView() }
                .keyboardShortcut(.rightArrow, modifiers: [])
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }

    /// Turns to `target`, clamped to the tour. The direction is set before the
    /// page changes, so the outgoing page leaves by the edge it came from.
    private func goTo(_ target: Int) {
        let next = min(max(target, 0), Self.pageCount - 1)
        guard next != currentPage else { return }
        direction = next > currentPage ? .forward : .backward
        withAnimation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion)) {
            currentPage = next
        }
        if !reduceMotion {
            withAnimation(Theme.Motion.bouncy) {
                markPulse += 1
                markDrift += 1
            }
        }
        announce(next)
    }

    /// Reads the page number and that page's title, so VoiceOver hears where the
    /// tour went without moving focus.
    private func announce(_ page: Int) {
        let titleKey = page == 0 ? "briefing.header.title" : Self.items[page - 1].titleKey
        Announcer.say([copy("briefing.page.dot", mode: mode, args: [page + 1, Self.pageCount]),
                       copy(titleKey, mode: mode)].joined(separator: ". "))
    }
}

/// One symbol-led row of an intro card.
struct IntroItem {
    let symbol: String
    let titleKey: String
    let detailKey: String
}

/// The mark, title and subtitle, plus the CLASSIFIED stamp in agent mode. Shared by
/// both intro windows, so they reveal in the same order.
struct IntroHeader: View {
    let titleKey: String
    let subtitleKey: String
    let markSize: CGFloat
    let shown: Bool

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Theme.Space.sm) {
            DuckMark(look: .followMode, size: markSize)
                .padding(.bottom, Theme.Space.xs)
                .accessibilityHidden(true)
                .modifier(Staggered(index: 0, shown: shown, reduceMotion: reduceMotion))
            CopyText(titleKey)
                .font(Theme.Font.displayLG())
                .foregroundStyle(Theme.Colors.ink)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .modifier(Staggered(index: 1, shown: shown, reduceMotion: reduceMotion))
            CopyText(subtitleKey)
                .font(Theme.Font.body())
                .foregroundStyle(Theme.Colors.mute)
                .multilineTextAlignment(.center)
                .modifier(Staggered(index: 2, shown: shown, reduceMotion: reduceMotion))
            if mode == .agent {
                stamp
                    .modifier(Staggered(index: 3, shown: shown, reduceMotion: reduceMotion))
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// The CLASSIFIED stamp, tilted as if struck on the page.
    private var stamp: some View {
        AgentStamp(presence: .regular)
            .padding(.top, Theme.Space.xs)
    }
}

/// The rounded card of symbol-led rows. Each row reveals one step after the one above.
struct IntroItemCard: View {
    let items: [IntroItem]
    let shown: Bool
    /// The stagger index of the first row. Each later row adds one.
    let firstIndex: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { index in
                if index > 0 {
                    Rectangle().fill(Theme.Colors.hairline).frame(height: 1)
                }
                itemRow(items[index])
                    .modifier(Staggered(index: firstIndex + index, shown: shown, reduceMotion: reduceMotion))
            }
        }
        .background(Theme.Colors.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
            .strokeBorder(Theme.Colors.hairline, lineWidth: 1))
    }

    private func itemRow(_ item: IntroItem) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.md) {
            Image(systemName: item.symbol)
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(Theme.Colors.primary)
                .symbolRenderingMode(.hierarchical)
                .frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                CopyText(item.titleKey)
                    .font(Theme.Font.bodyStrong())
                    .foregroundStyle(Theme.Colors.ink)
                CopyText(item.detailKey)
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Theme.Space.lg)
        .padding(.vertical, Theme.Space.md)
        .accessibilityElement(children: .combine)
    }
}

/// The primary action that closes an intro window. Return and Esc both close it.
struct IntroCloseButton: View {
    let titleKey: String
    let shown: Bool
    let index: Int
    /// False sizes the button to its label instead of filling the row, for a
    /// footer that shares the space with the Back button and the page dots.
    var expands: Bool = true
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            CopyText(titleKey).frame(maxWidth: expands ? .infinity : nil)
        }
        .buttonStyle(.primary)
        .keyboardShortcut(.defaultAction)
        // A button takes one shortcut, so Esc gets an invisible twin that only carries it.
        .background(
            Button(action: action) { EmptyView() }
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .accessibilityHidden(true)
        )
        .modifier(Staggered(index: index, shown: shown, reduceMotion: reduceMotion))
    }
}

/// Fades a block in and lifts it 8 pt, one step after the block above it. Reduce
/// Motion keeps the fade and drops the lift.
struct Staggered: ViewModifier {
    let index: Int
    let shown: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: (shown || reduceMotion) ? 0 : 8)
            .animation(reduceMotion
                       ? Theme.Motion.fade
                       : Theme.Motion.gentle.delay(Theme.Motion.entranceDelay(index: index,
                                                                              reduceMotion: reduceMotion)),
                       value: shown)
    }
}

/// The window chrome both intro windows share. The hosting controller must not
/// resize the window (sizingOptions is empty); host() clamps the content size to
/// the visible frame, and scrollable content keeps the buttons reachable.
@MainActor
enum IntroWindowChrome {
    static func makeWindow(size: NSSize) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false)
        // The controller owns the window; AppKit must not also release it on close,
        // or reopening after `shared = nil` would touch a freed window.
        window.isReleasedWhenClosed = false
        return window
    }

    static func host<Content: View>(_ root: Content, in window: NSWindow, size: NSSize) {
        let hosting = NSHostingController(rootView: root.tint(Theme.Colors.primary).withAppMode())
        hosting.sizingOptions = []
        window.contentViewController = hosting
        let frame = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame
        window.setContentSize(Self.clampedSize(size, visibleFrame: frame))
        window.center()
    }

    /// The content size capped to the screen's visible frame, which already excludes
    /// the menu bar and Dock. Without the cap, a window taller than the display —
    /// the 680 pt What's New window on a 720 pt screen — could push its buttons out
    /// of view. A window with no screen keeps its requested size.
    static func clampedSize(_ size: NSSize, visibleFrame: NSRect?) -> NSSize {
        guard let frame = visibleFrame else { return size }
        return NSSize(width: min(size.width, frame.width),
                     height: min(size.height, frame.height))
    }
}

/// Owns the Welcome window, built the same way as the Settings window. A fresh
/// install sees it once after setup; it can also be opened from the Help menu.
@MainActor
final class IntroWindow: NSWindowController, NSWindowDelegate {
    private static var shared: IntroWindow?
    private static let contentSize = NSSize(width: 560, height: 620)

    /// The running build's version. A missing value reads as 0.0.0, which keeps What's New hidden.
    private static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    /// Records how this install came to be. Call it once per launch, before setup
    /// runs: setup marks an existing install done, which would hide that it was an
    /// upgrade. Only the first launch of this build writes the value.
    static func recordLaunchLineage(hasHistory: Bool) {
        IntroRecords.recordLineage(setupMarked: SetupFlow.shared.isComplete,
                                   hasHistory: hasHistory, in: .standard)
    }

    /// Shows the intro window that is due, if any. It waits until setup is complete
    /// and no setup flow is on screen, so it never stacks on top of setup. What is
    /// shown is recorded before the window opens, so each one shows once.
    static func showIfDue() {
        let presentation = IntroRecords.claimDuePresentation(
            appVersion: appVersion,
            setupReady: SetupFlow.shared.isComplete && !SetupFlow.shared.isActive,
            in: .standard)
        switch presentation {
        case .none:
            return
        case .welcome:
            show()
        case .whatsNew:
            WhatsNewWindow.show()
        }
    }

    static func show() {
        if shared == nil { shared = IntroWindow() }
        shared?.window?.title = T("briefing.window.title")
        shared?.showWindow(nil)
    }

    private init() {
        let window = IntroWindowChrome.makeWindow(size: Self.contentSize)
        super.init(window: window)
        window.delegate = self
        IntroWindowChrome.host(
            IntroView(dismiss: { [weak window] in window?.close() }),
            in: window, size: Self.contentSize)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        // `.regular`, front and key, with the policy held up until the activation
        // lands: this window opens from the status menu and the Help menu, both
        // of which run while the app is in the menu bar.
        ActivationPolicy.present(window)
    }

    func windowWillClose(_ notification: Notification) {
        Self.shared = nil
    }
}
