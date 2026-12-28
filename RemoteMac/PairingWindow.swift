import AppKit
import RemoteKit
import SwiftUI

/// An AppKit-owned window: SwiftUI `Window` scenes auto-open at launch, which a
/// menu-bar-only app must not do.
@MainActor
final class PairingWindowController: NSObject, NSWindowDelegate {
    static let shared = PairingWindowController()

    private var window: NSWindow?
    private weak var model: AppModel?

    func show(model: AppModel) {
        self.model = model
        if window == nil {
            let hosting = NSHostingController(rootView: PairingView(model: model, close: { [weak self] in self?.close() }))
            let window = NSWindow(contentViewController: hosting)
            window.title = "Pair New iPhone"
            window.styleMask = [.titled, .closable]
            window.adoptCouchRemoteLook()
            window.isReleasedWhenClosed = false
            window.delegate = self
            self.window = window
        }
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        window?.close()
    }

    /// However it's closed, a code nobody can see any more stops working. Not once an iPhone has
    /// typed it: that one is about to connect with it.
    func windowWillClose(_ notification: Notification) {
        guard let model, model.pairing.pending != nil, !model.server.isPairingCodeUsed else { return }
        model.cancelPairing()
    }
}

struct PairingView: View {
    let model: AppModel
    let close: () -> Void

    var body: some View {
        let pairing = model.pairing
        let state: PairingContent.State = if let pending = pairing.pending {
            .code(url: pending.invite.url.absoluteString, digits: model.server.pairingCode, isUsed: model.server.isPairingCodeUsed, expiresAt: pending.expiresAt)
        } else if let name = pairing.lastPairedPhoneName {
            .paired(name)
        } else {
            .expired
        }
        PairingContent(state: state, newCode: { model.beginPairing() }, cancel: {
            model.cancelPairing()
            close()
        }, close: close)
    }
}

/// The pairing window's look, apart from the model (so it can be previewed and snapshotted).
struct PairingContent: View {
    enum State {
        /// `digits` is the 6-digit fallback code, or nil once an iPhone has typed it (`isUsed`) or
        /// too many wrong codes locked it.
        case code(url: String, digits: String?, isUsed: Bool = false, expiresAt: Date)
        case paired(String)
        case expired
    }

    let state: State
    let newCode: () -> Void
    let cancel: () -> Void
    let close: () -> Void

    var body: some View {
        Themed { Inner(state: state, newCode: newCode, cancel: cancel, close: close) }
            .frame(width: 400, height: 660)
    }

    private struct Inner: View {
        let state: State
        let newCode: () -> Void
        let cancel: () -> Void
        let close: () -> Void
        @Environment(\.macTheme) private var theme

        var body: some View {
            VStack(alignment: .leading, spacing: 18) {
                switch state {
                case .code(let url, let digits, let isUsed, let expiresAt): code(url, digits, isUsed, expiresAt)
                case .paired(let name): paired(name)
                case .expired: expired
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 44)
            .padding(.bottom, 16)
        }

        // MARK: Showing the code

        private func code(_ url: String, _ digits: String?, _ isUsed: Bool, _ expiresAt: Date) -> some View {
            Group {
                GlassDisplay(height: 300) {
                    VStack(spacing: 0) {
                        HStack(spacing: 7) {
                            MacLED(color: theme.good, blinking: true)
                            MonoLabel(text: "Pairing code", color: theme.glassDim)
                            Spacer()
                            TimelineView(.periodic(from: .now, by: 1)) { context in
                                let left = max(0, Int(expiresAt.timeIntervalSince(context.date)))
                                MonoLabel(text: "Expires \(left / 60):\(String(format: "%02d", left % 60))", color: theme.glassDim)
                                    .monospacedDigit()
                            }
                        }
                        .onGlass(theme)
                        Spacer(minLength: 0)
                        if let image = QRCode.image(for: url) {
                            Image(nsImage: image)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 196, height: 196)
                                .padding(12)
                                .background(Color(hex: 0xF4F4F1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .accessibilityLabel("Pairing code")
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(16)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Scan this with your iPhone")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(theme.foreground)
                    Text("In Couch Remote on the iPhone, tap “Scan pairing code”. The Camera app works too.")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 4)

                MacShelf("No camera? Type this code instead") {
                    TypedCode(digits: digits, isUsed: isUsed)
                }

                Spacer(minLength: 0)

                VStack(spacing: 6) {
                    MacTray {
                        Button(action: cancel) {
                            Text("Cancel")
                                .font(.system(size: 14, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: 42)
                        }
                        .buttonStyle(KeyStyle())
                        .keyboardShortcut(.cancelAction)
                    }
                    Button("No iPhone app yet? Get it on the App Store") { NSWorkspace.shared.open(Creator.iPhoneAppStore) }
                        .buttonStyle(QuietStyle())
                        .frame(maxWidth: .infinity)
                }
            }
        }

        // MARK: Done

        private func paired(_ name: String) -> some View {
            Group {
                GlassDisplay(height: 330, wave: true, waveCenter: UnitPoint(x: 0.5, y: 0.45)) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 7) {
                            MacLED(color: theme.good)
                            MonoLabel(text: "Paired", color: theme.glassDim)
                        }
                        .onGlass(theme)
                        Spacer(minLength: 0)
                        Text(name)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(theme.glassText)
                            .onGlass(theme)
                    }
                    .padding(16)
                    Image(systemName: "checkmark")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(theme.glassText)
                        .frame(width: 58, height: 58)
                        .background(Circle().fill(theme.good.opacity(0.9)))
                        .offset(y: -0.05 * 330)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("You're all set")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(theme.foreground)
                    Text("Your iPhone is now a remote for this Mac. Couch Remote waits in the menu bar.")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 4)
                Spacer(minLength: 0)
            }
            .task {
                try? await Task.sleep(for: .seconds(1.8))
                // Cancelled: a new code is showing in this window already.
                guard !Task.isCancelled else { return }
                close()
            }
        }

        // MARK: Expired

        private var expired: some View {
            Group {
                GlassDisplay(height: 330) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 7) {
                            MacLED(color: theme.pending)
                            MonoLabel(text: "Code expired", color: theme.glassDim)
                        }
                        .onGlass(theme)
                        Spacer(minLength: 0)
                    }
                    .padding(16)
                    Image(systemName: "qrcode")
                        .font(.system(size: 56, weight: .ultraLight))
                        .foregroundStyle(theme.glassDim)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("This code expired")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(theme.foreground)
                    Text("Codes last five minutes, so an old one can't be used later. Get a fresh one.")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 4)
                Spacer(minLength: 0)
                VStack(spacing: 6) {
                    MacTray {
                        Button(action: newCode) { Label("New code", systemImage: "arrow.clockwise") }
                            .buttonStyle(PrimaryKeyStyle())
                            .keyboardShortcut(.defaultAction)
                    }
                    Button("Close", action: close)
                        .buttonStyle(QuietStyle())
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

/// The fallback code, set like keys: "123 456". Changes with a soft cross-fade when a wrong
/// attempt retires it, so the change is noticed without being alarming.
private struct TypedCode: View {
    let digits: String?
    let isUsed: Bool
    @Environment(\.macTheme) private var theme

    var body: some View {
        Group {
            if let digits {
                Text(digits.prefix(3) + " " + digits.suffix(3))
                    .font(.system(size: 30, weight: .semibold, design: .monospaced))
                    .tracking(3)
                    .foregroundStyle(theme.foreground)
                    .contentTransition(.opacity)
                    .textSelection(.enabled)
                    .accessibilityLabel("Pairing code \(digits.map(String.init).joined(separator: " "))")
            } else {
                Text(isUsed ? "Connecting to your iPhone…" : "Too many wrong codes. Cancel and pair again for a new one.")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 58)
        .padding(.horizontal, 12)
        .background(
            LinearGradient(colors: [theme.keyTop, theme.keyBottom], startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: MacMetrics.keyRadius, style: .continuous)
        )
        .animation(.easeOut(duration: 0.2), value: digits)
    }
}
