import SwiftUI
import AppKit

/// The first-launch checklist, drawn from plans/261106-2105-v170-ui-ux-redesign/design/mockups/setup-*: one card of
/// steps, the open step's explanation and fix, and the one primary below it.
/// Past the last step it becomes the welcome screen. The checks, their order and
/// "Later" on every step are the same as before; only the look and copy changed.
struct SetupView: View {
    @ObservedObject var vm: ConverterViewModel
    @ObservedObject var flow: SetupFlow
    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The step on screen and whether it's done, as last seen. A step that turns
    /// done while it's open moves setup on; picking a row that's already done doesn't.
    @State private var seen = Seen(step: .xcode, done: false)
    /// The ad-hoc guide, opened from "Later" on the Apple account step.
    @State private var showingAdHocGuide = false
    /// True while the installed Xcode is being looked up for "Open Xcode".
    @State private var openingXcode = false

    private var storeButtonOn: Bool { vm.storeButtonEnabled == true }
    private var current: Seen { Seen(step: flow.step, done: flow.isDone(flow.step)) }
    /// The checklist's spring. Reduce Motion swaps it for the 150 ms fade.
    private var setupAnimation: Animation? {
        Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion)
    }

    /// The narrowest a step's text may get before its pill wraps under it.
    private static let rowTextMinWidth: CGFloat = 280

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
            .frame(maxWidth: 480)
            .padding(Theme.Space.xl)
        }
        .frame(minWidth: 540, minHeight: 600)
        .animation(setupAnimation, value: flow.step)
        .animation(setupAnimation, value: current.done)
        .animation(setupAnimation, value: flow.showingWelcome)
        .animation(setupAnimation, value: flow.preparing)
        // Every fix happens in another app (App Store, Xcode, System Settings,
        // Safari), so coming back is when to look again.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            flow.refresh()
        }
        .task(id: vm.xcodeFixing) {
            if !vm.xcodeFixing { flow.refresh() }
        }
        .onAppear { seen = current }
        .task(id: current) {
            if current.done, !seen.done, current.step == seen.step, !flow.preparing {
                flow.stepCompleted()
            }
            seen = current
        }
        .sheet(isPresented: $showingAdHocGuide) {
            AdHocGuideSheet(dismissKey: "setup.action.skip") {
                showingAdHocGuide = false
                flow.next()
            }
        }
    }

    // MARK: - Checklist

    private var checklist: some View {
        VStack(spacing: Theme.Space.lg) {
            header
            card
            actions
        }
    }

    private var header: some View {
        VStack(spacing: Theme.Space.sm) {
            CopyText("setup.header.title")
                .font(Theme.Font.displayLG())
                .foregroundStyle(Theme.Colors.ink)
                .multilineTextAlignment(.center)
            if mode == .agent {
                CopyText("setup.badge.agent")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.primary)
                    .padding(.horizontal, Theme.Space.sm)
                    .padding(.vertical, 1)
                    .overlay(Capsule().strokeBorder(Theme.Colors.primary, lineWidth: 1))
            }
            CopyText("setup.header.subtitle")
                .font(Theme.Font.body())
                .foregroundStyle(Theme.Colors.mute)
                .multilineTextAlignment(.center)
            CopyText("setup.header.cost")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .multilineTextAlignment(.center)
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            ForEach(flow.steps.indices, id: \.self) { index in
                if index > 0 {
                    Rectangle().fill(Theme.Colors.hairline).frame(height: 1)
                }
                row(flow.steps[index], number: index + 1)
            }
        }
        .background(Color.clear.liquidGlass(radius: Theme.Radius.lg))
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
            .strokeBorder(Theme.Colors.hairline, lineWidth: 1))
    }

    private func row(_ step: SetupFlow.Step, number: Int) -> some View {
        let open = step == flow.step && !flow.preparing
        let done = flow.isDone(step)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Theme.Space.md) {
                stepHeader(step, number: number, open: open, done: done)
                    .frame(minWidth: Self.rowTextMinWidth, idealWidth: Self.rowTextMinWidth,
                           maxWidth: .infinity, alignment: .leading)
                trailing(step, open: open, done: done)
                    .fixedSize()
            }
            VStack(alignment: .leading, spacing: Theme.Space.sm) {
                stepHeader(step, number: number, open: open, done: done)
                HStack(spacing: Theme.Space.sm) {
                    trailing(step, open: open, done: done)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, Theme.Space.lg)
        .padding(.vertical, Theme.Space.md)
        .background(open ? Theme.Colors.primary.opacity(0.06) : Color.clear)
    }

    /// The step's number, title and explanation. The header is a real button, so
    /// rows are reachable by keyboard and VoiceOver. The fix sits beside it, not
    /// inside, so the two never nest.
    private func stepHeader(_ step: SetupFlow.Step, number: Int, open: Bool, done: Bool) -> some View {
        Button { flow.select(step) } label: {
            HStack(alignment: .top, spacing: Theme.Space.md) {
                StepBadge(number: number, done: done, open: open)
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    CopyText(Self.titleKey(step))
                        .font(open ? Theme.Font.bodyStrong() : Theme.Font.body())
                        // The open step rides a 6% primary tint; words on a
                        // primary tint read in primaryText, not plain primary.
                        .foregroundStyle(open ? Theme.Colors.primaryText : Theme.Colors.ink)
                    CopyText(Self.descriptionKey(step))
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                        .fixedSize(horizontal: false, vertical: true)
                    if open, step == .appleAccount {
                        accountInstructions
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(open ? .isSelected : [])
    }

    /// Done steps show a status, the open step its fix, a pending store button an
    /// "Optional" tag, and any other pending step its fix as an outline pill.
    @ViewBuilder
    private func trailing(_ step: SetupFlow.Step, open: Bool, done: Bool) -> some View {
        if done {
            StatusPill(text: copy("setup.row.ready", mode: mode), kind: .healthy)
                .fixedSize()
        } else if open {
            Button { perform(step) } label: { Text(verbatim: actionTitle(step)) }
                .buttonStyle(PillButtonStyle(filled: true))
                .disabled(actionDisabled(step))
        } else if step == .storeButton {
            TagPill(text: copy("setup.row.optional", mode: mode))
        } else {
            Button { flow.select(step) } label: { Text(verbatim: actionTitle(step)) }
                .buttonStyle(PillButtonStyle(filled: false))
        }
    }

    // MARK: - Primary

    private var actions: some View {
        VStack(spacing: Theme.Space.sm) {
            HStack(spacing: Theme.Space.md) {
                primary
                if !flow.preparing, !flow.isDone(flow.step) {
                    Button(action: later) { CopyText("setup.action.skip") }
                        .buttonStyle(.raycastGhost)
                }
            }
            // While the account step is open, say why its button may be off, and what
            // "Later" costs, before the user chooses either. The reason is about Xcode
            // only, so it stays off while Xcode is ready and only the button is busy.
            if flow.step == .appleAccount, !flow.preparing, !flow.isDone(flow.step) {
                VStack(spacing: Theme.Space.xxs) {
                    if flow.xcode != .ready {
                        CopyText("setup.account.blocked")
                    } else if flow.account == .needsCertificate {
                        CopyText("setup.account.auto_hint")
                    }
                    CopyText("setup.account.later_note")
                    if let tail = flow.certificateError {
                        CopyText("setup.account.create_failed")
                            .foregroundStyle(Theme.Colors.accentRedText)
                        codeBlock(tail)
                            .lineLimit(4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .multilineTextAlignment(.center)
            }
        }
    }

    /// The Apple account step's two halves: sign in to Xcode, then create the certificate.
    private var accountInstructions: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            CopyText("setup.account.signin_label")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
            codeBlock(copy("setup.code.account", mode: mode))
            CopyText("setup.account.cert_label")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
            codeBlock(copy("setup.code.certificate", mode: mode))
        }
    }

    private func codeBlock(_ text: String) -> some View {
        Text(verbatim: text)
            .font(Theme.Font.mono())
            .foregroundStyle(Theme.Colors.body)
            .padding(Theme.Space.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                .fill(Theme.Colors.surfaceElevated))
    }

    /// Skipping the Apple account step leaves extensions ad-hoc signed, and Safari
    /// then turns them off on every quit. That step's "Later" opens the guide first,
    /// which says so and shows how to turn them on; its button carries on with setup.
    private func later() {
        if flow.step == .appleAccount {
            showingAdHocGuide = true
        } else {
            flow.next()
        }
    }

    /// One full-width primary: the open step's fix until it's done, then Continue.
    @ViewBuilder
    private var primary: some View {
        if flow.creatingCertificate {
            Button {} label: {
                HStack(spacing: Theme.Space.sm) {
                    ProgressView().controlSize(.small)
                    CopyText("setup.action.account.creating")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
            .disabled(true)
        } else if flow.preparing || checking {
            Button {} label: {
                HStack(spacing: Theme.Space.sm) {
                    ProgressView().controlSize(.small)
                    CopyText("setup.action.checking")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
            .disabled(true)
        } else if flow.isDone(flow.step) {
            wideButton(copy("setup.action.continue", mode: mode)) { flow.next() }
                .keyboardShortcut(.defaultAction)
        } else {
            wideButton(actionTitle(flow.step)) { perform(flow.step) }
                .disabled(actionDisabled(flow.step))
        }
    }

    private func wideButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title).frame(maxWidth: .infinity)
        }
        .buttonStyle(.primary)
    }

    // MARK: - Actions

    private func actionTitle(_ step: SetupFlow.Step) -> String {
        switch step {
        case .xcode:
            switch flow.xcode {
            case .notSelected?:       return copy("setup.action.xcode.point", mode: mode)
            case .setupIncomplete?:   return copy("setup.action.xcode.finish", mode: mode)
            case .installIncomplete?: return copy("setup.action.xcode.reinstall", mode: mode)
            case .tooOld?:            return copy("setup.action.xcode.update", mode: mode)
            default:                  return copy("setup.action.xcode.get", mode: mode)
            }
        case .appleAccount:
            // Signed in but no certificate yet: the button creates it instead
            // of sending the user into Xcode to click through it.
            return flow.account == .needsCertificate
                ? copy("setup.action.account.create_cert", mode: mode)
                : copy("setup.action.account.open", mode: mode)
        case .diskAccess:
            return copy(flow.blockedBrowsers == nil ? "setup.action.disk.allow" : "setup.action.disk.open", mode: mode)
        case .storeButton:
            return copy("setup.action.store.on", mode: mode)
        }
    }

    private func actionDisabled(_ step: SetupFlow.Step) -> Bool {
        switch step {
        case .xcode:        return vm.xcodeFixing
        case .appleAccount: return flow.xcode != .ready || openingXcode || flow.creatingCertificate
        case .diskAccess, .storeButton: return false
        }
    }

    private func perform(_ step: SetupFlow.Step) {
        switch step {
        case .xcode:
            guard let status = flow.xcode else {
                vm.openXcodeInstall()
                return
            }
            switch status {
            case .notSelected:
                vm.xcodeStatus = status
                vm.fixXcodeSelection()
            case .setupIncomplete:
                vm.xcodeStatus = status
                vm.finishXcodeSetup()
            case .installIncomplete, .tooOld:
                vm.xcodeStatus = status
                vm.openXcodeInstall()
            default:
                vm.openXcodeInstall()
            }
        case .appleAccount:
            if flow.account == .needsCertificate {
                flow.createCertificate()
            } else {
                openXcode()
            }
        case .diskAccess:
            if flow.blockedBrowsers == nil {
                flow.checkDiskAccess()
            } else {
                NSWorkspace.shared.open(BrowserProfiles.privacySettingsURL)
            }
        case .storeButton:
            StoreButton.openSafariSettings()
        }
    }

    /// Only the open step shows a spinner, and only before its first answer.
    private var checking: Bool {
        switch flow.step {
        case .xcode:        return flow.xcode == nil
        case .appleAccount: return flow.account == nil
        case .diskAccess:   return flow.checkingDiskAccess
        case .storeButton:  return false
        }
    }

    private func openXcode() {
        guard !openingXcode else { return }
        openingXcode = true
        Task {
            defer { openingXcode = false }
            guard let app = await ToolchainProbe.shared.installedXcodeApp() else { return }
            NSWorkspace.shared.open(app)
        }
    }

    static func titleKey(_ step: SetupFlow.Step) -> String {
        switch step {
        case .xcode:        return "setup.step.xcode.title"
        case .appleAccount: return "setup.step.account.title"
        case .diskAccess:   return "setup.step.disk.title"
        case .storeButton:  return "setup.step.store.title"
        }
    }

    static func descriptionKey(_ step: SetupFlow.Step) -> String {
        switch step {
        case .xcode:        return "setup.step.xcode.desc"
        case .appleAccount: return "setup.step.account.desc"
        case .diskAccess:   return "setup.step.disk.desc"
        case .storeButton:  return "setup.step.store.desc"
        }
    }

    struct Seen: Equatable {
        let step: SetupFlow.Step
        let done: Bool
    }
}

/// A row's number: a ring that turns into a check once the step is done.
private struct StepBadge: View {
    let number: Int
    let done: Bool
    let open: Bool

    var body: some View {
        ZStack {
            if done {
                Circle()
                    .strokeBorder(Theme.Colors.accentGreen, lineWidth: 1.5)
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.Colors.accentGreen)
            } else {
                Circle()
                    .strokeBorder(open ? Theme.Colors.primary : Theme.Colors.hairlineStrong, lineWidth: 1.5)
                Text(verbatim: "\(number)")
                    .font(Theme.Font.caption())
                    .foregroundStyle(open ? Theme.Colors.primary : Theme.Colors.mute)
            }
        }
        .frame(width: 28, height: 28)
        .background(Circle().fill(open ? Theme.Colors.primary.opacity(0.12) : Color.clear))
    }
}

/// The small pill on a step row: filled for the open step, outlined otherwise.
private struct PillButtonStyle: ButtonStyle {
    let filled: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Font.button())
            .foregroundStyle(filled ? Theme.Colors.onPrimary : Theme.Colors.ink)
            .padding(.horizontal, Theme.Space.md)
            .frame(height: 26)
            .fixedSize()
            .background(Capsule().fill(filled ? Theme.Colors.primary : Color.clear))
            .overlay(Capsule().strokeBorder(filled ? Color.clear : Theme.Colors.hairlineStrong, lineWidth: 1))
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
    }
}

/// A plain tag, for a step that is optional. The tag has one meaning, so it owns
/// its own colour pair: the warning text token for the words and the warning fill
/// under them. Keeping both here means the tag cannot be handed one without the
/// other, which is how it ended up as olive text on an olive tint.
private struct TagPill: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(Theme.Font.caption())
            .foregroundStyle(Theme.Colors.accentYellowText)
            .padding(.horizontal, Theme.Space.sm)
            .frame(height: 20)
            .background(Capsule().fill(Theme.Colors.accentYellow.opacity(0.12)))
            .fixedSize()
    }
}

/// The screen that ends setup: the mark, the ways extensions get in on this Mac,
/// then Import from Chrome when there's anything to import.
private struct SetupWelcome: View {
    let flow: SetupFlow
    let storeButtonOn: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appMode) private var mode
    @State private var settled = false

    private struct Way: Identifiable {
        let symbol: String
        let title: String
        let detail: String
        var id: String { symbol }
    }

    /// Only the ways that work here: the store button once it's on, the import
    /// once there's a browser to read.
    private var ways: [Way] {
        var ways = [Way(symbol: "tray.and.arrow.down.fill",
                        title: copy("setup.welcome.way.drop.title", mode: mode),
                        detail: copy("setup.welcome.way.drop.detail", mode: mode))]
        if storeButtonOn {
            ways.append(Way(symbol: "safari.fill",
                            title: copy("setup.welcome.way.store.title", mode: mode),
                            detail: copy("setup.welcome.way.store.detail", mode: mode)))
        }
        if flow.canImport {
            ways.append(Way(symbol: "square.and.arrow.down.on.square.fill",
                            title: copy("setup.welcome.way.import.title", mode: mode),
                            detail: copy("setup.welcome.way.import.detail", mode: mode)))
        }
        return ways
    }

    private var leadKey: String {
        switch ways.count {
        case 1:  return "setup.welcome.lead.one"
        case 2:  return "setup.welcome.lead.two"
        default: return "setup.welcome.lead.three"
        }
    }

    var body: some View {
        VStack(spacing: Theme.Space.lg) {
            DuckMark(look: .followMode, size: 96)
                // Reduce Motion keeps the 150 ms fade and drops only the
                // scale, like every other entrance in the app.
                .scaleEffect(settled || reduceMotion ? 1 : 0.85)
                .opacity(settled ? 1 : 0)
                .padding(.bottom, Theme.Space.xs)
            VStack(spacing: Theme.Space.sm) {
                CopyText("setup.welcome.title")
                    .font(Theme.Font.displayLG())
                    .foregroundStyle(Theme.Colors.ink)
                    .multilineTextAlignment(.center)
                CopyText(leadKey)
                    .font(Theme.Font.body())
                    .foregroundStyle(Theme.Colors.body)
                    .multilineTextAlignment(.center)
            }
            if ways.count > 1 {
                waysCard
            }
            VStack(spacing: Theme.Space.sm) {
                if flow.canImport {
                    wideButton(copy("setup.welcome.action.import", mode: mode)) { flow.finish(openImport: true) }
                        .keyboardShortcut(.defaultAction)
                    Button { flow.finish(openImport: false) } label: { CopyText("setup.action.skip") }
                        .buttonStyle(.raycastGhost)
                } else {
                    wideButton(copy("setup.welcome.action.start", mode: mode)) { flow.finish(openImport: false) }
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.top, Theme.Space.xs)
        }
        .onAppear {
            withAnimation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion)) {
                settled = true
            }
        }
    }

    private var waysCard: some View {
        VStack(spacing: 0) {
            ForEach(ways) { way in
                if way.id != ways.first?.id {
                    Rectangle().fill(Theme.Colors.hairline).frame(height: 1)
                }
                HStack(alignment: .top, spacing: Theme.Space.md) {
                    Image(systemName: way.symbol)
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(Theme.Colors.primary)
                        .symbolRenderingMode(.hierarchical)
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                        Text(verbatim: way.title)
                            .font(Theme.Font.bodyStrong())
                            .foregroundStyle(Theme.Colors.ink)
                        Text(verbatim: way.detail)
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
        .background(Color.clear.liquidGlass(radius: Theme.Radius.lg))
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
            .strokeBorder(Theme.Colors.hairline, lineWidth: 1))
    }

    private func wideButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title).frame(maxWidth: .infinity)
        }
        .buttonStyle(.primary)
    }
}
