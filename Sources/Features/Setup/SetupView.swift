import SwiftUI
import AppKit

/// The first-launch checklist: one card of steps, the open step's explanation and
/// fix, and the one primary below it. The steps are whether this copy can convert
/// at all, disk access when a Chromium browser is installed, the store button, and
/// paid signing — the one optional extras step, last. Past the last step it becomes
/// the welcome screen.
struct SetupView: View {
    @ObservedObject var vm: ConverterViewModel
    @ObservedObject var flow: SetupFlow
    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The step on screen and whether it's done, as last seen. A step that turns
    /// done while it's open moves setup on; picking a row that's already done doesn't.
    @State private var seen = Seen(step: .engine, done: false)
    /// The ad-hoc guide, opened from "Later" on the signing step.
    @State private var showingAdHocGuide = false
    /// True while the installed Xcode is being looked up for "Open Xcode".
    @State private var openingXcode = false
    /// True for the beat the header's duck hops over a step that just landed.
    @State private var celebrating = false

    private var storeButtonOn: Bool { vm.storeButtonEnabled == true }
    private var current: Seen { Seen(step: flow.step, done: flow.isDone(flow.step)) }
    /// The checklist's spring. Reduce Motion swaps it for the 150 ms fade.
    private var setupAnimation: Animation? {
        Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion)
    }

    /// The narrowest a step's text may get before its pill wraps under it.
    private static let rowTextMinWidth: CGFloat = 280

    /// The readiness row's three states: still measuring, whole, or a broken install.
    private enum ReadinessRow { case checking, ready, failed }

    private var readinessRow: ReadinessRow {
        guard let readiness = flow.readiness else { return .checking }
        return readiness.isReady ? .ready : .failed
    }

    /// The header duck's pose for the flow as it stands: working while the checks
    /// run, folded when the engine step is the one that failed, hopped once when a
    /// step lands, standing by otherwise.
    private var duckState: DuckState {
        SetupDuck.state(preparing: flow.preparing,
                        checking: readinessRow == .checking,
                        engineFailed: readinessRow == .failed && flow.step == .engine,
                        celebrating: celebrating)
    }

    /// Which part of the signing row to show: the Xcode leg, the Apple ID leg, the
    /// certificate leg, or done. Each leg shows its own guidance and nothing of the
    /// legs already behind it, which is what keeps the row inside the window.
    private enum SigningStage { case xcode, signIn, certificate, signedIn, checking }

    private var signingStage: SigningStage {
        guard flow.xcode == .ready else { return .xcode }
        switch flow.account {
        case .signedIn?:         return .signedIn
        case .needsCertificate?: return .certificate
        case .signedOut?:        return .signIn
        case nil:                return .checking
        }
    }

    var body: some View {
        ZStack {
            AmbientBackground()
            // A safety net, not a scroll view by design: at the minimum window
            // every state fits and the bar stays hidden, and only a long failed
            // build's output or a much larger system font makes it scroll instead
            // of cutting the primary button off. The content is held to the
            // window's height, so a short screen keeps the vertical centring it
            // had before the net instead of hanging off the top edge.
            GeometryReader { geo in
                ScrollView(.vertical) {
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
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: geo.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .frame(minWidth: 540, minHeight: 600)
        .animation(setupAnimation, value: flow.step)
        .animation(setupAnimation, value: current.done)
        .animation(setupAnimation, value: flow.showingWelcome)
        .animation(setupAnimation, value: flow.preparing)
        .animation(setupAnimation, value: flow.readiness)
        .animation(setupAnimation, value: flow.xcode)
        .animation(setupAnimation, value: flow.account)
        .animation(setupAnimation, value: flow.certificateError != nil)
        // Every fix happens in another app (the browser, Xcode, System Settings,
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
                celebrate()
            }
            seen = current
        }
        .onChange(of: flow.readiness) { _, readiness in
            announce(readiness)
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
            // The duck the setup is for, above the titles it has to keep in the
            // 540×600 window: it works while the checks run, folds over a broken
            // engine, and hops once when a step lands.
            DuckStageView(state: duckState, look: .followMode, size: SetupDuck.size,
                          prop: SetupDuck.prop(duckState, agent: mode == .agent))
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
        }
    }

    /// The step on screen just landed: the header duck hops once, then stands by
    /// again. Reduce Motion keeps it at the standing pose — the row's own check and
    /// the move to the next step already say what happened.
    @MainActor
    private func celebrate() {
        guard !reduceMotion else { return }
        withAnimation(Theme.Motion.bouncy) { celebrating = true }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(SetupDuck.celebrationLength * 1_000_000_000))
            withAnimation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion)) {
                celebrating = false
            }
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
    @ViewBuilder
    private func stepHeader(_ step: SetupFlow.Step, number: Int, open: Bool, done: Bool) -> some View {
        // The readiness row carries a status the words don't say, so it names that
        // status as its value; the other rows read from their label alone.
        if step == .engine {
            engineHeader(number: number, open: open, done: done)
                .accessibilityValue(engineValue)
        } else {
            headerButton(step, number: number, open: open, done: done)
        }
    }

    private func headerButton(_ step: SetupFlow.Step, number: Int, open: Bool, done: Bool) -> some View {
        Button { flow.select(step) } label: {
            HStack(alignment: .top, spacing: Theme.Space.md) {
                StepBadge(number: number, done: done, open: open, failed: failed(step))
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
                    extra(step, open: open, done: done)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(open ? .isSelected : [])
    }

    /// What the open row adds below its description: the readiness diagnosis when
    /// the install is broken, the current signing leg's guidance.
    @ViewBuilder
    private func extra(_ step: SetupFlow.Step, open: Bool, done: Bool) -> some View {
        switch step {
        case .engine:
            if open, let readiness = flow.readiness, !readiness.isReady {
                diagnostic(readiness)
                    .transition(.opacity)
            }
        case .signing:
            if open, !done {
                signingInstructions
                    .transition(.opacity)
            }
        case .diskAccess, .storeButton:
            EmptyView()
        }
    }

    /// A broken install says which part is wrong and that the fault is the
    /// installer's, on a calm surface rather than a red slab: the warning text
    /// tokens hold their contrast on `surfaceElevated`.
    private func diagnostic(_ readiness: ConvertReadiness.Snapshot) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.accentRed)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                CopyText(Self.diagnosticKey(readiness))
                    .font(Theme.Font.captionStrong())
                    .foregroundStyle(Theme.Colors.accentRedText)
                    .fixedSize(horizontal: false, vertical: true)
                CopyText("setup.engine.diag.reassurance")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Theme.Space.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
            .fill(Theme.Colors.surfaceElevated))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
            .strokeBorder(Theme.Colors.accentRed.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    /// The signing row's guidance, one leg at a time: the download cost while
    /// Xcode is missing, how to sign in once it's there, how to create the
    /// certificate once the account exists — and nothing once it's done.
    @ViewBuilder
    private var signingInstructions: some View {
        switch signingStage {
        case .xcode:
            CopyText("setup.step.signing.cost")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .fixedSize(horizontal: false, vertical: true)
        case .signIn:
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                CopyText("setup.signing.signin_hint")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .fixedSize(horizontal: false, vertical: true)
                codeBlock(copy("setup.code.account", mode: mode))
            }
        case .certificate:
            CopyText("setup.account.auto_hint")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .fixedSize(horizontal: false, vertical: true)
        case .signedIn, .checking:
            EmptyView()
        }
    }

    /// Done steps show a status; the open step offers its fix; a pending optional
    /// step wears its tag; any other pending step shows its fix as an outline pill.
    @ViewBuilder
    private func trailing(_ step: SetupFlow.Step, open: Bool, done: Bool) -> some View {
        switch step {
        case .engine:
            switch readinessRow {
            case .checking:
                // Same height as the pills, so the row doesn't jump when the
                // answer lands.
                ProgressView()
                    .controlSize(.small)
                    .frame(height: 26)
                    .accessibilityHidden(true)
            case .ready:
                readyPill
            case .failed:
                // Open, the fix starts the reinstall; closed, the pill reopens the
                // row that explains it.
                Button { open ? reinstall() : flow.select(.engine) } label: {
                    CopyText("setup.action.engine.reinstall")
                }
                .buttonStyle(PillButtonStyle(filled: open))
            }
        case .signing:
            if done {
                readyPill
            } else if open {
                switch signingStage {
                case .checking:
                    ProgressView()
                        .controlSize(.small)
                        .frame(height: 26)
                        .accessibilityHidden(true)
                default:
                    Button { perform(.signing) } label: { Text(verbatim: actionTitle(.signing)) }
                        .buttonStyle(PillButtonStyle(filled: true))
                        .disabled(actionDisabled(.signing))
                }
            } else {
                TagPill(text: copy("setup.row.optional", mode: mode))
            }
        case .diskAccess, .storeButton:
            if done {
                readyPill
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
    }

    private var readyPill: some View {
        StatusPill(text: copy("setup.row.ready", mode: mode), kind: .healthy)
            .fixedSize()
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
            // A failed certificate is the one thing worth reporting here: the row
            // above already says what skipping signing costs.
            if flow.step == .signing, !flow.preparing, let tail = flow.certificateError {
                VStack(spacing: Theme.Space.xxs) {
                    CopyText("setup.account.create_failed")
                        .foregroundStyle(Theme.Colors.accentRedText)
                    codeBlock(tail)
                        .lineLimit(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(Theme.Font.caption())
                .multilineTextAlignment(.center)
                .transition(.opacity)
            }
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

    /// Skipping paid signing leaves extensions ad-hoc signed, and Safari then
    /// turns them off on every quit. That step's "Later" opens the guide first,
    /// which says so and shows how to turn them on; its button carries on with setup.
    private func later() {
        if flow.step == .signing {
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
        case .engine:
            return copy("setup.action.engine.reinstall", mode: mode)
        case .signing:
            // The row carries the whole signing errand, so its button is the Xcode
            // fix until Xcode is there, and the signing step after that.
            guard flow.xcode == .ready else { return xcodeActionTitle }
            return flow.account == .needsCertificate
                ? copy("setup.action.account.create_cert", mode: mode)
                : copy("setup.action.account.open", mode: mode)
        case .diskAccess:
            return copy(flow.blockedBrowsers == nil ? "setup.action.disk.allow" : "setup.action.disk.open", mode: mode)
        case .storeButton:
            return copy("setup.action.store.on", mode: mode)
        }
    }

    private var xcodeActionTitle: String {
        switch flow.xcode {
        case .notSelected?:       return copy("setup.action.xcode.point", mode: mode)
        case .setupIncomplete?:   return copy("setup.action.xcode.finish", mode: mode)
        case .installIncomplete?: return copy("setup.action.xcode.reinstall", mode: mode)
        case .tooOld?:            return copy("setup.action.xcode.update", mode: mode)
        default:                  return copy("setup.action.xcode.get", mode: mode)
        }
    }

    private func actionDisabled(_ step: SetupFlow.Step) -> Bool {
        switch step {
        case .engine:
            return false
        case .signing:
            guard flow.xcode == .ready else { return vm.xcodeFixing }
            return openingXcode || flow.creatingCertificate || flow.account == nil
        case .diskAccess, .storeButton:
            return false
        }
    }

    private func perform(_ step: SetupFlow.Step) {
        switch step {
        case .engine:
            reinstall()
        case .signing:
            guard flow.xcode == .ready else {
                fixXcode()
                return
            }
            // Signed in but no certificate yet: the button creates it instead
            // of sending the user into Xcode to click through it.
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

    /// The Xcode leg of the signing row: one action per state Xcode can be in.
    private func fixXcode() {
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
    }

    /// A broken install is fixed by installing the app again, so the fix is the
    /// releases page rather than anything this build can do in place.
    private func reinstall() {
        NSWorkspace.shared.open(VibeduckLinks.troubleshooting)
    }

    /// Only the open step shows a spinner, and only before its first answer.
    private var checking: Bool {
        switch flow.step {
        case .engine:      return flow.readiness == nil
        case .diskAccess:  return flow.checkingDiskAccess
        case .storeButton: return false
        case .signing:     return flow.account == nil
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

    // MARK: - VoiceOver

    private func failed(_ step: SetupFlow.Step) -> Bool {
        step == .engine && readinessRow == .failed
    }

    private var engineLabel: String {
        "\(copy("setup.step.engine.title", mode: mode)). "
            + copy("setup.step.engine.desc", mode: mode)
    }

    /// The engine row's button, carrying its own VoiceOver label: a label on a
    /// button replaces the words of everything inside it, and the open failed
    /// row's diagnosis lives inside that button — so the label carries it, or
    /// the row is read without ever naming what is wrong.
    private func engineHeader(number: Int, open: Bool, done: Bool) -> some View {
        var label = engineLabel
        if open, let diagnosis = failedDiagnosis {
            label += ". \(diagnosis)"
        }
        return headerButton(.engine, number: number, open: open, done: done)
            .accessibilityLabel(label)
    }

    /// The failed row's diagnosis and its reassurance, as one sentence for
    /// VoiceOver. Nil while the install is healthy or still measuring.
    private var failedDiagnosis: String? {
        guard let readiness = flow.readiness, !readiness.isReady else { return nil }
        return "\(copy(Self.diagnosticKey(readiness), mode: mode)). "
            + copy("setup.engine.diag.reassurance", mode: mode)
    }

    /// What the readiness row found, for VoiceOver: the pill's colour is the only
    /// visual cue, and a spinner alone says nothing.
    private var engineValue: String {
        switch readinessRow {
        case .checking: return copy("setup.row.checking", mode: mode)
        case .failed:   return copy("setup.row.failed", mode: mode)
        case .ready:    return copy("setup.row.ready", mode: mode)
        }
    }

    /// The auto-check runs on its own, so a broken install is announced instead of
    /// waiting to be found by moving through the card.
    private func announce(_ readiness: ConvertReadiness.Snapshot?) {
        guard let readiness, !readiness.isReady else { return }
        Announcer.say("\(copy(Self.diagnosticKey(readiness), mode: mode)) "
            + copy("setup.engine.diag.reassurance", mode: mode))
    }

    // MARK: - Copy keys

    /// Which component the readiness check found wrong. Named in the order a
    /// conversion would need them.
    static func diagnosticKey(_ readiness: ConvertReadiness.Snapshot) -> String {
        guard readiness.engineReady else { return "setup.engine.diag.engine_missing" }
        switch readiness.templateState {
        case .missing: return "setup.engine.diag.template_missing"
        case .broken:  return "setup.engine.diag.template_broken"
        case .ok:      break
        }
        return "setup.engine.diag.codesign_missing"
    }

    static func titleKey(_ step: SetupFlow.Step) -> String {
        switch step {
        case .engine:       return "setup.step.engine.title"
        case .diskAccess:   return "setup.step.disk.title"
        case .storeButton:  return "setup.step.store.title"
        case .signing:      return "setup.step.signing.title"
        }
    }

    static func descriptionKey(_ step: SetupFlow.Step) -> String {
        switch step {
        case .engine:       return "setup.step.engine.desc"
        case .diskAccess:   return "setup.step.disk.desc"
        case .storeButton:  return "setup.step.store.desc"
        case .signing:      return "setup.step.signing.desc"
        }
    }

    struct Seen: Equatable {
        let step: SetupFlow.Step
        let done: Bool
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
            // The tag sits on the setup card's glass, where a 12% warning tint let
            // the yellow words fall under AA. An opaque `surface` under the tint
            // gives the words the same ground they get inside a list row, so the
            // pair clears AA whatever it is drawn on.
            .background {
                Capsule()
                    .fill(Theme.Colors.surface)
                    .overlay(Capsule().fill(Theme.Colors.accentYellow.opacity(0.12)))
            }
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
    /// The welcome's duck: it lands the setup with one hop on arrival, then stands
    /// under the ways out.
    @State private var duckPose: DuckState = SetupDuck.welcomeArrival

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
            DuckStageView(state: duckPose, look: .followMode, size: SetupDuck.welcomeSize)
                // Reduce Motion keeps the 150 ms fade and drops only the
                // scale, like every other entrance in the app.
                .scaleEffect(settled || reduceMotion ? 1 : 0.85)
                .opacity(settled ? 1 : 0)
                .padding(.bottom, Theme.Space.xs)
                .task { await settleDuck() }
            VStack(spacing: Theme.Space.sm) {
                CopyText(Self.titleKey)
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

    /// The one hop the duck gives on arrival, then the standing pose that stays
    /// under the ways out. Reduce Motion arrives at the standing pose directly: the
    /// change is a cross-fade, never a hop.
    @MainActor
    private func settleDuck() async {
        guard !reduceMotion else {
            duckPose = SetupDuck.welcomeRest
            return
        }
        try? await Task.sleep(nanoseconds: UInt64(SetupDuck.celebrationLength * 1_000_000_000))
        guard !Task.isCancelled else { return }
        withAnimation(Theme.Motion.gentle) { duckPose = SetupDuck.welcomeRest }
    }

    private static let titleKey = "setup.welcome.title"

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

// MARK: - Header duck

/// The duck above the setup checklist: one rule for which pose setup wears as it
/// moves, and the welcome screen's own arrival. Pure, so the mapping is pinned by a
/// test rather than inspected by eye.
enum SetupDuck {
    /// The header's duck. The lower half of the 52–56 pt band the 540×600 window
    /// leaves the header, so at the default text size the duck never pushes the
    /// primary button below the fold.
    static let size: CGFloat = 52
    /// The welcome screen's duck, where the window has the room for the full mark it
    /// replaces.
    static let welcomeSize: CGFloat = 96
    /// The pose the welcome screen arrives on, and the one it rests at.
    static let welcomeArrival: DuckState = .success
    static let welcomeRest: DuckState = .idle
    /// How long a celebration stays on before the duck stands again.
    static var celebrationLength: Double { DuckState.success.oneShotDuration ?? 0 }

    /// The pose for the flow as it stands. The order is the point: measuring
    /// outranks a failure, so a stale reading never shows while the checks run; a
    /// step that just landed celebrates; everything else simply stands by.
    static func state(preparing: Bool, checking: Bool, engineFailed: Bool,
                      celebrating: Bool) -> DuckState {
        if preparing || checking { return .working }
        if engineFailed { return .fail }
        if celebrating { return .success }
        return .idle
    }

    /// The prop beside the pose: a working duck sweeps its radar in agent mode and
    /// turns a gear otherwise, and every settled pose keeps the prop it asks for.
    static func prop(_ state: DuckState, agent: Bool) -> DuckProp {
        if state == .working { return agent ? .radar : .gear }
        return state.suggestedProp(agent: agent)
    }
}
