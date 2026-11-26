import SwiftUI
import AppKit

/// Presentation state for the ⌘K palette. It hangs off the root view like the
/// other sheets, so any menu command can raise it over whatever window is up.
@MainActor
final class CommandPaletteState: ObservableObject {
    static let shared = CommandPaletteState()
    @Published var isPresented = false
    private init() {}
}

/// The ⌘K command palette: a search field over the registry's commands.
/// Arrow keys move the selection, Return runs it, Escape closes. Presented as a
/// sheet (not an in-window overlay) so the paste guard in `UserModeView` keeps
/// ⌘V inert while the palette's search field has focus.
struct CommandPaletteView: View {
    @ObservedObject var registry: CommandRegistry
    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var fieldFocused: Bool
    @State private var query = ""
    @State private var selection = 0

    private var titles: [String: String] { registry.titles() }

    private var filtered: [PaletteCommand] {
        CommandRegistry.filter(registry.commands, titles: titles, query: query)
    }

    var body: some View {
        VStack(spacing: 0) {
            searchField
            Divider()
            if filtered.isEmpty {
                Text(verbatim: copy("palette.no_results", mode: mode))
                    .font(Theme.Font.body())
                    .foregroundStyle(Theme.Colors.mute)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(Theme.Space.xl)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { index, command in
                            row(command, index: index)
                        }
                    }
                    .padding(Theme.Space.sm)
                }
            }
            Divider()
            Text(verbatim: copy("palette.hint", mode: mode))
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .padding(.vertical, Theme.Space.xs)
        }
        .frame(width: 560, height: 420)
        .background(AmbientBackground())
        .background(KeyHandling { handleKey($0) })
        .onAppear {
            query = ""
            selection = 0
            fieldFocused = true
        }
        .onChange(of: query) { _ in selection = 0 }
    }

    private var searchField: some View {
        HStack(spacing: Theme.Space.sm) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.Colors.mute)
            TextField(copy("palette.placeholder", mode: mode), text: $query)
                .textFieldStyle(.plain)
                .font(Theme.Font.body())
                .focused($fieldFocused)
                .accessibilityLabel(copy("palette.title", mode: mode))
        }
        .padding(.horizontal, Theme.Space.lg)
        .frame(height: 44)
    }

    private func row(_ command: PaletteCommand, index: Int) -> some View {
        let enabled = command.isEnabled()
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
        return Button {
            run(command)
        } label: {
            HStack(spacing: Theme.Space.sm) {
                Image(systemName: command.icon)
                    .foregroundStyle(enabled ? Theme.Colors.primary : Theme.Colors.mute)
                    .frame(width: 20)
                Text(verbatim: titles[command.id] ?? command.titleKey)
                    .font(Theme.Font.body())
                    .foregroundStyle(enabled ? Theme.Colors.ink : Theme.Colors.ashText)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.Space.md)
            .padding(.vertical, Theme.Space.xs + 2)
            .background(shape.fill(index == selection ? Theme.Colors.primary.opacity(0.16) : Color.clear))
            .overlay(shape.strokeBorder(index == selection ? Theme.Colors.primary.opacity(0.7) : Color.clear, lineWidth: 1))
            .clipShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(titles[command.id] ?? command.titleKey)
        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: selection)
    }

    private func handleKey(_ event: NSEvent) -> NSEvent? {
        switch event.keyCode {
        case 126: // up
            selection = CommandRegistry.movedSelection(filtered, from: selection, step: -1)
            return nil
        case 125: // down
            selection = CommandRegistry.movedSelection(filtered, from: selection, step: 1)
            return nil
        case 36, 76: // return
            if let command = CommandRegistry.runTarget(filtered, index: selection) { run(command) }
            return nil
        case 53: // escape
            CommandPaletteState.shared.isPresented = false
            return nil
        default:
            return event
        }
    }

    private func run(_ command: PaletteCommand) {
        CommandPaletteState.shared.isPresented = false
        command.run()
    }
}

/// A transparent view that forwards key-down events to `onEvent`; returning nil
/// swallows the key so the search field never sees Return or the arrows.
private struct KeyHandling: NSViewRepresentable {
    var onEvent: (NSEvent) -> NSEvent?

    func makeNSView(context: Context) -> NSView {
        let view = KeyView()
        view.onEvent = onEvent
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? KeyView)?.onEvent = onEvent
    }

    final class KeyView: NSView {
        var onEvent: ((NSEvent) -> NSEvent?)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil, monitor == nil {
                monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                    // Only the palette's own window: a local monitor sees every
                    // window's keys, and arrows/Return must not be swallowed elsewhere.
                    guard let self, let handler = self.onEvent, event.window === self.window else { return event }
                    return handler(event)
                }
            } else if window == nil, let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
    }
}
