import AppKit
import RemoteKit
import SwiftUI

/// First-run setup, in a window the user can read, instead of a system dialog at launch.
/// AppKit-owned for the same reason as the pairing window: a menu-bar app must not auto-open scenes.
@MainActor
final class OnboardingWindowController {
    static let shared = OnboardingWindowController()

    private static let seenKey = "onboardingSeen"
    private var window: NSWindow?

    /// At launch: only on the first run, and only while the Mac still needs setting up.
    func showIfNeeded(model: AppModel) {
        #if DEBUG
        // Test hook: COUCHREMOTE_DEBUG_ONBOARDING=1 always opens the window at launch.
        if ProcessInfo.processInfo.environment["COUCHREMOTE_DEBUG_ONBOARDING"] != nil { return show(model: model) }
        #endif
        guard !UserDefaults.standard.bool(forKey: Self.seenKey) else { return }
        guard !AccessibilityPermission.isTrusted || model.pairing.phones.isEmpty else { return }
        show(model: model)
    }

    func show(model: AppModel) {
        UserDefaults.standard.set(true, forKey: Self.seenKey)
        if window == nil {
            let hosting = NSHostingController(rootView: OnboardingView(model: model, close: { [weak self] in self?.close() }))
            let window = NSWindow(contentViewController: hosting)
            window.title = "Welcome to Couch Remote"
            window.styleMask = [.titled, .closable]
            window.adoptCouchRemoteLook()
            window.isReleasedWhenClosed = false
            self.window = window
        }
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        window?.close()
    }
}

/// Two steps, picked by what's actually true: Accessibility first, then pairing.
/// It updates by itself when the permission is granted in System Settings.
struct OnboardingView: View {
    let model: AppModel
    let close: () -> Void

    var body: some View {
        OnboardingContent(
            granted: model.accessibilityGranted,
            openSettings: {
                AccessibilityPermission.requestPrompt()   // also lists the app in System Settings
                AccessibilityPermission.openSettings()
            },
            pair: {
                model.beginPairing()
                close()
            },
            close: close
        )
        .onChange(of: model.accessibilityGranted) { _, granted in
            // The user is in System Settings when this flips: bring the next step to them.
            if granted { NSApp.activate(ignoringOtherApps: true) }
        }
    }
}

/// The welcome window's look, apart from the model (so it can be previewed and snapshotted).
struct OnboardingContent: View {
    let granted: Bool
    let openSettings: () -> Void
    let pair: () -> Void
    let close: () -> Void

    var body: some View {
        Themed { Inner(granted: granted, openSettings: openSettings, pair: pair, close: close) }
            .frame(width: 440, height: 600)
    }

    private struct Inner: View {
        let granted: Bool
        let openSettings: () -> Void
        let pair: () -> Void
        let close: () -> Void
        @Environment(\.macTheme) private var theme

        var body: some View {
            VStack(alignment: .leading, spacing: 18) {
                display

                VStack(alignment: .leading, spacing: 6) {
                    Text(granted ? "Now pair your iPhone" : "Let Couch Remote control this Mac")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(theme.foreground)
                    Text(granted
                         ? "Open Couch Remote on your iPhone. It finds this Mac by itself; then scan the code."
                         : "macOS asks once before an app can move the pointer or press keys. It only ever acts for an iPhone you've paired.")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 4)
                .id(granted)
                .transition(.opacity)

                MacShelf(title: "Setup") {
                    MonoLabel(text: granted ? "1 / 2 done" : "0 / 2")
                } content: {
                    row(1, "Allow control in Accessibility", done: granted, current: !granted)
                    row(2, "Pair your iPhone", done: false, current: granted)
                }

                Spacer(minLength: 0)

                VStack(spacing: 6) {
                    MacTray {
                        if granted {
                            Button(action: pair) { Label("Show pairing code", systemImage: "qrcode") }
                                .buttonStyle(PrimaryKeyStyle())
                                .keyboardShortcut(.defaultAction)
                        } else {
                            Button(action: openSettings) { Label("Open Accessibility Settings", systemImage: "lock.open") }
                                .buttonStyle(PrimaryKeyStyle())
                                .keyboardShortcut(.defaultAction)
                        }
                    }
                    Button(granted ? "Later" : "Not now", action: close)
                        .buttonStyle(QuietStyle())
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 44)
            .padding(.bottom, 16)
            .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.25), value: granted)
        }

        /// The glass shows the step itself: the Accessibility switch, then the iPhone waiting.
        private var display: some View {
            GlassDisplay(height: 210, wave: granted, waveCenter: UnitPoint(x: 0.5, y: 0.44)) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 7) {
                        MacLED(color: granted ? theme.good : theme.pending, blinking: !granted)
                        MonoLabel(text: granted ? "Accessibility is on" : "Waiting for your OK", color: theme.glassDim)
                    }
                    .onGlass(theme)
                    Spacer(minLength: 0)
                    HStack(alignment: .lastTextBaseline) {
                        Text("Couch Remote")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(theme.glassText)
                        Spacer()
                        MonoLabel(text: granted ? "Step 2 / 2" : "Step 1 / 2", color: theme.glassDim)
                    }
                    .onGlass(theme)
                }
                .padding(16)

                if granted {
                    Image(systemName: "iphone.gen3")
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(theme.glassText)
                        .frame(width: 58, height: 58)
                        .background(Circle().fill(.white.opacity(0.04)))
                        .overlay(Circle().strokeBorder(.white.opacity(0.08), lineWidth: 1))
                        .offset(y: -0.06 * 210) // the wave's centre: 44% down
                        .transition(.opacity)
                } else {
                    settingsRow
                        .transition(.opacity)
                }
            }
        }

        /// A miniature of the row in System Settings, switch off: the thing to go and turn on.
        private var settingsRow: some View {
            VStack(alignment: .leading, spacing: 10) {
                Text("PRIVACY & SECURITY › ACCESSIBILITY")
                    .font(MacFaces.label(8.5))
                    .tracking(0.9)
                    .foregroundStyle(theme.glassDim)
                HStack(spacing: 10) {
                    Image(nsImage: NSImage(named: NSImage.applicationIconName) ?? NSImage())
                        .resizable()
                        .frame(width: 24, height: 24)
                    Text("Couch Remote")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.glassText)
                    Spacer()
                    KeySwitch(isOn: false)
                        .environment(\.macTheme, MacTheme(dark: true))
                }
            }
            .padding(12)
            .frame(width: 250)
            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.07), lineWidth: 1))
        }

        private func row(_ number: Int, _ title: String, done: Bool, current: Bool) -> some View {
            HStack(spacing: 12) {
                ZStack {
                    if done {
                        Circle().fill(theme.good)
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
                    } else if current {
                        Circle().fill(theme.foreground)
                        Text("\(number)").font(MacFaces.label(11).weight(.semibold)).foregroundStyle(theme.background)
                    } else {
                        Circle().strokeBorder(theme.secondary.opacity(0.5), lineWidth: 1.5)
                        Text("\(number)").font(MacFaces.label(11).weight(.semibold)).foregroundStyle(theme.secondary)
                    }
                }
                .frame(width: 22, height: 22)
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(done || !current ? theme.secondary : theme.foreground)
                    .strikethrough(done, color: theme.secondary.opacity(0.6))
                Spacer()
                if current {
                    MonoLabel(text: "Now", size: 9.5)
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background {
                let shape = RoundedRectangle(cornerRadius: MacMetrics.keyRadius, style: .continuous)
                shape.fill(LinearGradient(colors: [theme.keyTop, theme.keyBottom], startPoint: .top, endPoint: .bottom))
                    .overlay(shape.strokeBorder(LinearGradient(colors: [theme.keyHighlight, .clear], startPoint: .top, endPoint: .center), lineWidth: 1))
            }
        }
    }
}
