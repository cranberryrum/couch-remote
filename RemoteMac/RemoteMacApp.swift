import AppKit
import RemoteKit
import SwiftUI

@main
struct RemoteMacApp: App {
    private let model = AppModel.shared

    init() {
        #if DEBUG
        DebugSnapshots.runIfRequested()
        #endif
        model.start()
    }

    var body: some Scene {
        MenuBarExtra {
            MenuPanel(model: model)
        } label: {
            Image(systemName: !model.accessibilityGranted
                ? "exclamationmark.triangle"
                : (model.server.isClientConnected ? "iphone.radiowaves.left.and.right" : "iphone"))
        }
        .menuBarExtraStyle(.window)
    }
}

/// The menu-bar panel, built from the model.
private struct MenuPanel: View {
    let model: AppModel

    var body: some View {
        let server = model.server
        MenuPanelContent(
            state: .init(
                accessibility: model.accessibilityGranted,
                accepting: server.isAccepting,
                listening: server.isListening,
                connectedPhone: server.connectedPhone?.name,
                notice: server.notice,
                update: model.updates.available?.description,
                phones: model.pairing.phones.map { .init(id: $0.pairingID, name: $0.name) },
                sleepRemaining: model.sleepTimer.remainingSeconds(),
                launchAtLogin: model.launchAtLogin.isEnabled,
                checkUpdates: model.updates.isEnabled
            ),
            actions: .init(
                allowAccessibility: { OnboardingWindowController.shared.show(model: model) },
                pair: { model.beginPairing() },
                disconnect: { server.disconnectActive(reason: .userRequested) },
                forget: { server.forgetPhone($0) },
                cancelSleep: {
                    model.sleepTimer.cancel()
                    server.pushStatus()
                },
                setAccepting: { server.setAccepting($0) },
                setLaunchAtLogin: { model.launchAtLogin.set($0) },
                setCheckUpdates: { model.updates.setEnabled($0) },
                openUpdate: { NSWorkspace.shared.open(Creator.macAppDownload) },
                open: { NSWorkspace.shared.open($0) },
                quit: { NSApplication.shared.terminate(nil) }
            )
        )
    }
}

/// The menu-bar panel's look, apart from the model (so it can be snapshotted): the glass display says
/// what the Mac is doing, keys do the next thing, and the rest sits in titled trays.
struct MenuPanelContent: View {
    struct Phone: Identifiable { let id: UUID; let name: String }

    struct State {
        var accessibility: Bool
        var accepting: Bool
        var listening: Bool
        var connectedPhone: String?
        var notice: String?
        var update: String?
        var phones: [Phone]
        var sleepRemaining: Int?
        var launchAtLogin: Bool
        var checkUpdates: Bool
    }

    struct Actions {
        var allowAccessibility: () -> Void
        var pair: () -> Void
        var disconnect: () -> Void
        var forget: (UUID) -> Void
        var cancelSleep: () -> Void
        var setAccepting: (Bool) -> Void
        var setLaunchAtLogin: (Bool) -> Void
        var setCheckUpdates: (Bool) -> Void
        var openUpdate: () -> Void
        var open: (URL) -> Void
        var quit: () -> Void
    }

    let state: State
    let actions: Actions

    var body: some View {
        Themed { Inner(state: state, actions: actions) }
            .frame(width: 320)
    }

    private struct Inner: View {
        let state: State
        let actions: Actions
        @Environment(\.macTheme) private var theme

        var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                display

                if let notice = state.notice {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(theme.pending)
                        Text(notice).foregroundStyle(theme.foreground)
                    }
                    .font(.system(size: 12))
                    .padding(.horizontal, 4)
                }

                if !state.accessibility {
                    MacTray {
                        Button(action: actions.allowAccessibility) { Label("Allow Accessibility…", systemImage: "lock.open") }
                            .buttonStyle(PrimaryKeyStyle())
                    }
                } else {
                    MacTray {
                        HStack(spacing: MacMetrics.gap) {
                            key("qrcode", "Pair iPhone", action: actions.pair)
                            if state.connectedPhone != nil {
                                key("xmark.circle", "Disconnect", action: actions.disconnect)
                            }
                            if state.update != nil {
                                key("arrow.down.circle", "Update", action: actions.openUpdate)
                            }
                        }
                    }
                }

                if let remaining = state.sleepRemaining {
                    MacShelf(title: "Sleep timer") {
                        MonoLabel(text: String(format: "%d:%02d", remaining / 60, remaining % 60), color: theme.foreground)
                            .monospacedDigit()
                    } content: {
                        Button(action: actions.cancelSleep) {
                            row(symbol: "moon.zzz", title: "Cancel sleep timer") { EmptyView() }
                        }
                        .buttonStyle(KeyStyle())
                    }
                }

                MacShelf(title: "Paired iPhones") {
                    MonoLabel(text: "\(state.phones.count)")
                } content: {
                    if state.phones.isEmpty {
                        row(symbol: "iphone.slash", title: "None yet", dim: true) { EmptyView() }
                            .background(keyFace)
                    } else {
                        ForEach(state.phones) { phone in
                            row(symbol: "iphone.gen3", title: phone.name) {
                                Button { actions.forget(phone.id) } label: {
                                    MonoLabel(text: "Forget", size: 9.5)
                                }
                                .buttonStyle(.plain)
                                .help("Forget “\(phone.name)”")
                            }
                            .background(keyFace)
                        }
                    }
                }

                MacShelf("Settings") {
                    toggle("Accept connections", state.accepting, actions.setAccepting)
                    toggle("Launch at login", state.launchAtLogin, actions.setLaunchAtLogin)
                    toggle("Check for updates", state.checkUpdates, actions.setCheckUpdates)
                }

                HStack(spacing: 14) {
                    Button("iPhone app") { actions.open(Creator.iPhoneAppStore) }
                    Button("By \(Creator.name)") { actions.open(Creator.website) }
                        .lineLimit(1)
                    Spacer()
                    Button("Quit", action: actions.quit)
                        .keyboardShortcut("q")
                }
                .buttonStyle(QuietStyle())
                .padding(.horizontal, 4)
            }
            .padding(12)
        }

        // MARK: The display

        private enum Mode { case needsAccess, off, connected, waiting }

        private var mode: Mode {
            if !state.accessibility { return .needsAccess }
            if state.connectedPhone != nil { return .connected }
            if !state.accepting { return .off }
            return .waiting
        }

        private var display: some View {
            GlassDisplay(height: 150) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 7) {
                        MacLED(color: ledColor, blinking: mode == .needsAccess)
                        MonoLabel(text: statusLabel, color: theme.glassDim)
                        Spacer()
                        MonoLabel(text: Self.version, color: theme.glassDim)
                    }
                    .onGlass(theme)
                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(headline)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(theme.glassText)
                            .lineLimit(1)
                        Text(detail)
                            .font(.system(size: 11.5))
                            .foregroundStyle(theme.glassDim)
                            .lineLimit(1)
                    }
                    .onGlass(theme)
                }
                .padding(14)

                Image(systemName: symbol)
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(theme.glassText.opacity(mode == .off ? 0.5 : 0.95))
                    .frame(width: 50, height: 50)
                    .background(Circle().fill(.white.opacity(0.04)))
                    .overlay(Circle().strokeBorder(.white.opacity(0.08), lineWidth: 1))
                    .offset(y: -12)
            }
        }

        private static var version: String {
            Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        }

        private var ledColor: Color {
            switch mode {
            case .needsAccess: theme.pending
            case .off: theme.glassDim
            case .connected, .waiting: theme.good
            }
        }

        private var statusLabel: String {
            switch mode {
            case .needsAccess: "Needs one switch"
            case .off: "Not accepting"
            case .connected: "Connected"
            case .waiting: state.listening ? "Ready" : "Starting"
            }
        }

        private var symbol: String {
            switch mode {
            case .needsAccess: "lock"
            case .off: "antenna.radiowaves.left.and.right.slash"
            case .connected: "iphone.radiowaves.left.and.right"
            case .waiting: "iphone.gen3"
            }
        }

        private var headline: String {
            switch mode {
            case .needsAccess: "Allow Accessibility"
            case .off: "Off for now"
            case .connected: state.connectedPhone ?? "iPhone"
            case .waiting: "Waiting for your iPhone"
            }
        }

        private var detail: String {
            switch mode {
            case .needsAccess: "So your iPhone can move the pointer."
            case .off: "Turn on “Accept connections” to use the remote."
            case .connected: "Controlling this Mac."
            case .waiting: state.phones.isEmpty ? "Pair an iPhone to start." : "Open Couch Remote on your iPhone."
            }
        }

        // MARK: Pieces

        private var keyFace: some View {
            let shape = RoundedRectangle(cornerRadius: MacMetrics.keyRadius, style: .continuous)
            return shape.fill(LinearGradient(colors: [theme.keyTop, theme.keyBottom], startPoint: .top, endPoint: .bottom))
                .overlay(shape.strokeBorder(LinearGradient(colors: [theme.keyHighlight, .clear], startPoint: .top, endPoint: .center), lineWidth: 1))
        }

        private func key(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
            Button(action: action) {
                VStack(spacing: 7) {
                    Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
                    MonoLabel(text: title, size: 9, color: theme.foreground)
                }
                .frame(maxWidth: .infinity, minHeight: 58)
            }
            .buttonStyle(KeyStyle())
        }

        private func row<Trailing: View>(symbol: String, title: String, dim: Bool = false, @ViewBuilder trailing: () -> Trailing) -> some View {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 13))
                    .frame(width: 18)
                    .foregroundStyle(dim ? theme.secondary : theme.foreground)
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(dim ? theme.secondary : theme.foreground)
                    .lineLimit(1)
                Spacer(minLength: 8)
                trailing()
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 40)
        }

        private func toggle(_ title: String, _ isOn: Bool, _ set: @escaping (Bool) -> Void) -> some View {
            Button { set(!isOn) } label: {
                HStack {
                    Text(title)
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    KeySwitch(isOn: isOn)
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 40)
            }
            .buttonStyle(KeyStyle())
            .accessibilityAddTraits(isOn ? .isSelected : [])
        }
    }
}
