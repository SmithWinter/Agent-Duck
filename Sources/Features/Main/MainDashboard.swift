import SwiftUI

/// The thin line under the main window: engine version, Xcode state and the
/// signing team. Each value is set in Settings → General, so the whole line
/// opens that page.
struct MainStatusBar: View {
    @ObservedObject var vm: ConverterViewModel
    /// The engine version is read from disk, so it is read here once and refreshed
    /// when a run ends or the window goes idle, which is when an install can land.
    @State private var engineVersion: String?

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            Button {
                HealthNotifications.openSettings(.general)
            } label: {
                HStack(spacing: Theme.Space.lg) {
                    if let version = engineVersion {
                        CopyText("main.status.engine", NSString(string: version))
                    } else {
                        CopyText("main.status.engine_missing")
                    }
                    xcodeItem
                    teamItem
                    Spacer(minLength: 0)
                }
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .padding(.horizontal, Theme.Space.lg)
                .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .onAppear { engineVersion = CLIRunner.cliVersion }
        .onReceive(vm.$phase) { phase in
            if phase == .idle || phase == .done {
                engineVersion = CLIRunner.cliVersion
            }
        }
    }

    @ViewBuilder
    private var xcodeItem: some View {
        if vm.xcodeStatus == .ready {
            Label {
                CopyText("main.status.xcode_ready")
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.Colors.accentGreen)
            }
        } else {
            Label {
                CopyText("main.status.xcode_attention")
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.Colors.accentYellow)
            }
        }
    }

    @ViewBuilder
    private var teamItem: some View {
        if let team = vm.signingTeam {
            CopyText("main.status.team", NSString(string: team.id))
        } else {
            CopyText("main.status.adhoc")
        }
    }
}
