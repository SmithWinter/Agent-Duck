import AppKit
import Combine

/// What the menu-bar label shows, derived from the app's live state. The label
/// observes only `look`, which republishes only when the drawn look changes, so
/// the status item is never re-set for an unrelated app state change.
///
/// Working, needs attention and update available each get their own look:
/// - working: the mark breathes between two cached variants, once every 0.6 s.
///   The pulse runs only while a conversion is going and Reduce Motion is off.
/// - needs attention: the red dot is part of the mark itself.
/// - update available: a teal dot, unless the red dot is already up. The dot
///   yields to the breathing mark while a conversion runs, as it always has.
@MainActor
final class MenuBarIconState: ObservableObject {
    static let shared = MenuBarIconState(
        mode: ModeStore.shared.$mode.eraseToAnyPublisher(),
        needsAttention: ExtensionHealthMonitor.shared.$issues
            .map { !$0.isEmpty }
            .eraseToAnyPublisher(),
        // Sparkle's delegate callbacks drive this; deliver on the main queue
        // so the main-actor state never sees a value from another thread.
        updateAvailable: Updater.shared.$updateAvailable
            .receive(on: DispatchQueue.main)
            .eraseToAnyPublisher(),
        working: ConverterViewModel.shared.$isRunning.eraseToAnyPublisher(),
        reduceMotion: NSWorkspace.shared.reduceMotionChanges
    )

    /// The look the status item shows. Republished only when it changes.
    @Published private(set) var look = MenuBarMark.Look(mode: .standard, badge: .none, dimmed: false)

    /// Whether the working pulse timer is running.
    var isPulsing: Bool { pulseSubscription != nil }

    /// The cached image for the current look. Returns the same instance for the same look.
    var image: NSImage { MenuBarMark.image(for: look) }

    private let pulseInterval: TimeInterval
    /// Current phase of the pulse. Flips on every tick while pulsing.
    private let pulsePhase = CurrentValueSubject<Bool, Never>(false)
    private var pulseSubscription: AnyCancellable?
    private var cancellables = Set<AnyCancellable>()

    init(
        mode: AnyPublisher<AppMode, Never>,
        needsAttention: AnyPublisher<Bool, Never>,
        updateAvailable: AnyPublisher<Bool, Never>,
        working: AnyPublisher<Bool, Never>,
        reduceMotion: AnyPublisher<Bool, Never>,
        pulseInterval: TimeInterval = 0.6
    ) {
        self.pulseInterval = pulseInterval

        let pulsing = Publishers.CombineLatest(working, reduceMotion)
            .map { isWorking, reduced in isWorking && !reduced }
            .removeDuplicates()
            .eraseToAnyPublisher()

        pulsing
            .sink { [weak self] running in self?.setPulsing(running) }
            .store(in: &cancellables)

        let inputs = Publishers.CombineLatest4(mode, needsAttention, updateAvailable, pulsing)
        Publishers.CombineLatest(inputs, pulsePhase)
            .map { inputs, dimmed in
                let (mode, needsAttention, updateAvailable, pulsing) = inputs
                return Self.look(mode: mode, needsAttention: needsAttention, updateAvailable: updateAvailable,
                                 pulsing: pulsing, dimmed: dimmed)
            }
            .removeDuplicates()
            .assign(to: &$look)

        // Recorded for the diagnostics export: a report of "the menu does not
        // open" needs to know whether the icon was being re-set at the time.
        $look
            .dropFirst()
            .sink { look in
                MenuBarDiagnostics.shared.record("icon \(look.mode) \(look.badge) dimmed=\(look.dimmed)")
            }
            .store(in: &cancellables)
    }

    /// The look for the given inputs. `pulsing` means a conversion is running
    /// with Reduce Motion off: the mark breathes and the update dot stays hidden.
    /// `dimmed` is the pulse's current phase and applies only while pulsing.
    static func look(
        mode: AppMode,
        needsAttention: Bool,
        updateAvailable: Bool,
        pulsing: Bool,
        dimmed: Bool
    ) -> MenuBarMark.Look {
        let badge: MenuBarMark.Badge
        if needsAttention {
            badge = .attention
        } else if updateAvailable && !pulsing {
            badge = .update
        } else {
            badge = .none
        }
        return MenuBarMark.Look(mode: mode, badge: badge, dimmed: pulsing && dimmed)
    }

    /// Starts or stops the pulse. Stopping cancels the timer and returns the
    /// phase to full opacity.
    private func setPulsing(_ running: Bool) {
        pulseSubscription = nil
        pulsePhase.send(false)
        guard running else { return }
        pulseSubscription = Timer.publish(every: pulseInterval, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self else { return }
                self.pulsePhase.send(!self.pulsePhase.value)
            }
    }
}

private extension NSWorkspace {
    /// The current Reduce Motion setting, then every change to it.
    var reduceMotionChanges: AnyPublisher<Bool, Never> {
        notificationCenter
            .publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)
            .map { _ in NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
            .prepend(accessibilityDisplayShouldReduceMotion)
            .eraseToAnyPublisher()
    }
}
