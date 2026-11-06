import SwiftUI
import AppKit

/// The first-launch setup screen: every step as a row in one glass card, the
/// current one open with its explanation, and the step's fix as the one
/// full-width primary underneath. Past the last step it becomes the welcome
/// screen.
struct SetupView: View {
    @ObservedObject var vm: ConverterViewModel
    @ObservedObject var flow: SetupFlow

    /// The step on screen and whether it's done, as last seen. A step that
    /// turns done while it's open moves setup on; picking a row that's
    /// already done doesn't.
    @State private var seen = Seen(step: .xcode, done: false)

    private var storeButtonOn: Bool { vm.storeButtonEnabled == true }
    private var current: Seen { Seen(step: flow.step, done: flow.isDone(flow.step)) }

    var body: some View {
        ZStack {
            AmbientBackground()
            Group {
                if flow.showingWelcome {
                    SetupWelcome(flow: flow, storeButtonOn: storeButtonOn)
                        .transition(.opacity)
                } else {
                    checklist
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: 440)
            .padding(Theme.Space.xl)
        }
        .frame(minWidth: 540, minHeight: 600)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: flow.step)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: current.done)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: flow.showingWelcome)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: flow.preparing)
        // Every fix happens in another app (App Store, Xcode, System Settings,
        // Safari), so coming back is when to look again.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            flow.refresh()
        }
        .onChange(of: vm.xcodeFixing) { fixing in if !fixing { flow.refresh() } }
        .onAppear { seen = current }
        .onChange(of: current) { now in
            if now.done, !seen.done, now.step == seen.step, !flow.preparing { flow.stepCompleted() }
            seen = now
        }
    }

    // MARK: - Checklist

    private var checklist: some View {
        VStack(spacing: Theme.Space.lg) {
            Text("Before we roll")
                .heading()
                .font(Theme.Font.headingMD())
                .foregroundStyle(Theme.Colors.ink)
            VStack(spacing: 0) {
                ForEach(flow.steps) { step in
                    if step != flow.steps.first {
                        Rectangle().fill(Theme.Colors.hairline).frame(height: 1)
                    }
                    row(step)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.xl, style: .continuous))
            .background(Color.clear.liquidGlass(radius: Theme.Radius.xl))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.xl, style: .continuous)
                .strokeBorder(Theme.Colors.hairlineStrong, lineWidth: 1))
            VStack(spacing: Theme.Space.sm) {
                primary
                // Skipping is a real button under the primary, the same pair
                // the welcome screen ends on.
                if !flow.preparing, !flow.isDone(flow.step) {
                    Button { flow.next() } label: {
                        Text("Later").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.raycastTertiary)
                }
            }
        }
    }

    private func row(_ step: SetupFlow.Step) -> some View {
        let open = step == flow.step && !flow.preparing
        let done = flow.isDone(step)
        return VStack(alignment: .leading, spacing: Theme.Space.sm) {
            HStack(alignment: .top, spacing: Theme.Space.md) {
                // The header is a real button so rows are reachable by
                // keyboard and VoiceOver.
                Button { flow.select(step) } label: {
                    HStack(alignment: .top, spacing: Theme.Space.md) {
                        StepGlyph(symbol: Self.symbol(step), open: open,
                                  waiting: !open && !done)
                        VStack(alignment: .leading, spacing: Theme.Space.xs) {
                            Text(title(step))
                                .font(open ? Theme.Font.bodyStrong() : Theme.Font.body())
                                .foregroundStyle(open || done ? Theme.Colors.ink : Theme.Colors.mute)
                            if open, let explanation = explanation(step) {
                                Text(explanation)
                                    .font(Theme.Font.body())
                                    .foregroundStyle(Theme.Colors.body)
                                    .lineSpacing(2)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .transition(.opacity)
                            }
                        }
                        .padding(.top, 7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(open ? .isSelected : [])
                if done {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white, Theme.Colors.accentGreen)
                        .padding(.top, 7)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                        .accessibilityLabel("Done")
                }
            }
            // Ready to type in as soon as setup reaches this step. It sits
            // outside the header button so it can take focus, and lines up
            // under the title.
        }
        .padding(.horizontal, Theme.Space.lg)
        .padding(.vertical, Theme.Space.md)
        .background(open ? Theme.Colors.primary.opacity(0.06) : .clear)
    }



    // MARK: - Primary

    /// One full-width primary, the way User mode does it: the open step's fix
    /// until it's done, then Continue.
    @ViewBuilder
    private var primary: some View {
        if flow.preparing || checking {
            Button {} label: {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Checking")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.raycastPrimary)
            .disabled(true)
        } else if flow.isDone(flow.step) {
            wide("Next") { flow.next() }
                .keyboardShortcut(.defaultAction)
        } else {
            switch flow.step {
            case .xcode:
                xcodeAction
            case .appleAccount:
                wide("Open Xcode") { openXcode() }
                    .disabled(flow.xcode != .ready)
            case .diskAccess:
                if flow.blockedBrowsers == nil {
                    wide("Let me in") { flow.checkDiskAccess() }
                } else {
                    wide("Open Full Disk Access") {
                        NSWorkspace.shared.open(BrowserProfiles.privacySettingsURL)
                    }
                }
            case .storeButton:
                wide("Turn On in Safari") { StoreButton.openSafariSettings() }

            }
        }
    }

    @ViewBuilder
    private var xcodeAction: some View {
        switch flow.xcode {
        case let status? where status != .ready:
            switch status {
            case .notSelected:
                wide(vm.xcodeFixing ? "Switching" : "Point macOS at Xcode") {
                    vm.xcodeStatus = status
                    vm.fixXcodeSelection()
                }
                .disabled(vm.xcodeFixing)
            case .setupIncomplete:
                wide(vm.xcodeFixing ? "Finishing setup" : "Finish Xcode Setup") {
                    vm.xcodeStatus = status
                    vm.finishXcodeSetup()
                }
                .disabled(vm.xcodeFixing)
            case .installIncomplete:
                wide("Reinstall Xcode") { vm.openXcodeInstall() }
            default:
                wide("Get Xcode") { vm.openXcodeInstall() }
            }
        default:
            EmptyView()
        }
    }

    // MARK: - Copy

    /// Only the open step shows a spinner, and only before its first answer.
    private var checking: Bool {
        switch flow.step {
        case .xcode:        return flow.xcode == nil
        case .appleAccount: return flow.account == nil
        case .diskAccess:   return flow.checkingDiskAccess
        case .storeButton: return false
        }
    }

    /// Says where things stand, not what the step is called: "Xcode is ready"
    /// once it is, never "Get me Xcode" beside a done mark.
    private func title(_ step: SetupFlow.Step) -> LocalizedStringKey {
        switch step {
        case .xcode:
            switch flow.xcode {
            case .ready?:             return "Xcode is ready"
            case .notSelected?:       return "Point macOS at Xcode"
            case .setupIncomplete?:   return "Finish setting up Xcode"
            case .installIncomplete?: return "Xcode needs reinstalling"
            default:                  return "Get me Xcode"
            }
        case .appleAccount:
            switch flow.account {
            case .signedIn?:         return "Papers in order"
            case .needsCertificate?: return "Make your papers"
            default:                 return "Sign in to Xcode"
            }
        case .diskAccess:
            return flow.isDone(.diskAccess) ? "I can see into Chromium City" : "Let me into Chromium City"
        case .storeButton:
            return storeButtonOn ? "Add to Safari is on" : "Plant the Add to Safari button"

        }
    }

    /// Nil when the title says enough.
    private func explanation(_ step: SetupFlow.Step) -> LocalizedStringKey? {
        switch step {
        case .xcode:
            switch flow.xcode {
            case .ready?:
                return "I use it to build and sign every crate."
            case .notSelected?:
                return "Xcode is here, but macOS is still using the Command Line Tools. Give me your password and I'll switch it over."
            case .setupIncomplete?:
                return "I can accept the license and install what's missing. Takes a few minutes, and I'll need your password."
            case .installIncomplete?:
                return "This copy is missing the parts I need to build Safari extensions."
            default:
                return "Safari only runs extensions Xcode has built and signed. It's free but huge, so carry on and come back to this later."
            }
        case .appleAccount:
            if flow.xcode != .ready, flow.account != .signedIn {
                return "Once Xcode is in, sign in with your Apple ID so Safari keeps your extensions on after it quits."
            }
            switch flow.account {
            case .signedIn?:
                return "Your extensions stay on when Safari quits."
            case .needsCertificate?:
                return "In Xcode, open Settings, then Accounts. Pick your Apple ID, click Manage Certificates, then + and Apple Development."
            default:
                return "In Xcode, open Settings, then Accounts, and add your Apple ID. A free one is fine."
            }
        case .diskAccess:
            switch flow.blockedBrowsers {
            case nil:
                return "So I can see the extensions in Chrome and your other browsers, and bring their settings along. macOS asks you once."
            case let blocked? where blocked.isEmpty:
                return "Your extensions and their settings can come over to Safari."
            case let blocked?:
                return "macOS is still keeping Vibeduck out of \(ListFormatter.localizedString(byJoining: blocked.map(\.name))). Turn Vibeduck on under Full Disk Access, then come back."
            }
        case .storeButton:
            return storeButtonOn
                ? "The button is waiting on every Chrome Web Store page."
                : "Puts a button on Chrome Web Store pages, so you can grab extensions straight from the store."

        }
    }

    // MARK: - Helpers

    private func openXcode() {
        guard let app = CLIRunner.installedXcodeApp() else { return }
        NSWorkspace.shared.open(app)
    }

    static func symbol(_ step: SetupFlow.Step) -> String {
        switch step {
        case .xcode:        return "hammer.fill"
        case .appleAccount: return "person.crop.circle.fill"
        case .diskAccess:   return "lock.open.fill"
        case .storeButton:  return "safari.fill"
        }
    }

    struct Seen: Equatable {
        let step: SetupFlow.Step
        let done: Bool
    }
}

/// The full-width primary every User-mode CTA uses. The style sizes to its
/// label, so the label is what has to stretch.
private func wide(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Text(title).frame(maxWidth: .infinity)
    }
    .buttonStyle(.raycastPrimary)
}

/// A row's glyph: a small glass tile, teal-edged on the open row, dimmed on
/// rows still waiting their turn.
private struct StepGlyph: View {
    let symbol: String
    let open: Bool
    let waiting: Bool

    var body: some View {
        ZStack {
            Color.clear.liquidGlass(radius: Theme.Radius.md)
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                    .strokeBorder(open ? Theme.Colors.primary.opacity(0.55) : Theme.Colors.hairline,
                                  lineWidth: 1))
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(waiting ? Theme.Colors.mute : Theme.Colors.primary)
                .symbolRenderingMode(.hierarchical)
        }
        .frame(width: 32, height: 32)
    }
}

/// The screen that ends setup: the arch mark, then the ways extensions get in
/// on this Mac, then Import from Chrome when there's anything to import.
private struct SetupWelcome: View {
    let flow: SetupFlow
    let storeButtonOn: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settled = false

    private static let mark = Bundle.main.url(forResource: "icon", withExtension: "png")
        .flatMap { NSImage(contentsOf: $0) }

    private struct Way: Identifiable {
        let symbol: String
        let title: String
        let detail: String
        var id: String { title }
    }

    /// Only the ways that work here: the store button once it's on, the
    /// import once there's a browser to read.
    private var ways: [Way] {
        var ways = [Way(symbol: "tray.and.arrow.down.fill",
                        title: String(localized: "Drop a crate on the window"),
                        detail: String(localized: "A .zip, .crx or an unpacked folder."))]
        if storeButtonOn {
            ways.append(Way(symbol: "safari.fill",
                            title: String(localized: "Add to Safari on the Chrome Web Store"),
                            detail: String(localized: "The button sits on every extension's page.")))
        }
        if flow.canImport {
            ways.append(Way(symbol: "square.and.arrow.down.on.square.fill",
                            title: String(localized: "Raid the ones already in Chrome"),
                            detail: String(localized: "Pick the ones you actually use.")))
        }
        return ways
    }

    private var lead: String {
        switch ways.count {
        case 1:  return String(localized: "Drop a crate on the window to start.")
        case 2:  return String(localized: "Two ways to get the goods in.")
        default: return String(localized: "Three ways to get the goods in.")
        }
    }

    var body: some View {
        VStack(spacing: Theme.Space.lg) {
            if let mark = Self.mark {
                Image(nsImage: mark)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 88, height: 88)
                    .glowRing(Theme.Colors.primary, diameter: 120, opacity: 0.22)
                    .scaleEffect(settled ? 1 : 0.85)
                    .opacity(settled ? 1 : 0)
                    .accessibilityHidden(true)
                    .padding(.bottom, Theme.Space.xs)
            }
            VStack(spacing: Theme.Space.sm) {
                Text("Agent D, at your service")
                    .font(Theme.Font.displayLG())
                    .foregroundStyle(Theme.Colors.ink)
                Text(lead)
                    .font(Theme.Font.body())
                    .foregroundStyle(Theme.Colors.body)
            }
            if ways.count > 1 {
                VStack(spacing: 0) {
                    ForEach(ways) { way in
                        if way.id != ways.first?.id {
                            Rectangle().fill(Theme.Colors.hairline).frame(height: 1)
                        }
                        HStack(alignment: .top, spacing: Theme.Space.md) {
                            StepGlyph(symbol: way.symbol, open: false, waiting: false)
                            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                                Text(way.title)
                                    .font(Theme.Font.bodyStrong())
                                    .foregroundStyle(Theme.Colors.ink)
                                Text(way.detail)
                                    .font(Theme.Font.body())
                                    .foregroundStyle(Theme.Colors.body)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, Theme.Space.lg)
                        .padding(.vertical, Theme.Space.md)
                        .accessibilityElement(children: .combine)
                    }
                }
                .background(Color.clear.liquidGlass(radius: Theme.Radius.xl))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.xl, style: .continuous)
                    .strokeBorder(Theme.Colors.hairlineStrong, lineWidth: 1))
            }
            VStack(spacing: Theme.Space.sm) {
                if flow.canImport {
                    wide("Raid Chromium City") { flow.finish(openImport: true) }
                        .keyboardShortcut(.defaultAction)
                    Button { flow.finish(openImport: false) } label: {
                        Text("Later").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.raycastTertiary)
                } else {
                    wide("Let's get to work") { flow.finish(openImport: false) }
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.top, Theme.Space.xs)
        }
        .onAppear {
            if reduceMotion {
                settled = true
            } else {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) { settled = true }
            }
        }
    }
}
