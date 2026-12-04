#if DEBUG
import AppKit
import SwiftUI

/// Test hook: COUCHREMOTE_DEBUG_SNAPSHOTS=<folder> renders every designed screen, in light and dark,
/// to PNGs in that folder and quits. For reviewing the design without clicking through the app.
@MainActor
enum DebugSnapshots {
    static func runIfRequested() {
        guard let folder = ProcessInfo.processInfo.environment["COUCHREMOTE_DEBUG_SNAPSHOTS"] else { return }
        let url = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)

        let none: () -> Void = {}
        let phones: [MenuPanelContent.Phone] = [.init(id: UUID(), name: "Aditya’s iPhone")]
        let base = MenuPanelContent.State(
            accessibility: true, accepting: true, listening: true, connectedPhone: nil, notice: nil, update: nil,
            phones: phones, sleepRemaining: nil, launchAtLogin: true, checkUpdates: true
        )
        let actions = MenuPanelContent.Actions(
            allowAccessibility: none, pair: none, disconnect: none, forget: { _ in }, cancelSleep: none,
            setAccepting: { _ in }, setLaunchAtLogin: { _ in }, setCheckUpdates: { _ in }, openUpdate: none, open: { _ in }, quit: none
        )
        var connected = base
        connected.connectedPhone = "Aditya’s iPhone"
        connected.sleepRemaining = 29 * 60 + 41
        var needsAccess = base
        needsAccess.accessibility = false
        needsAccess.phones = []

        let screens: [(String, AnyView)] = [
            ("1-welcome-accessibility", AnyView(OnboardingContent(granted: false, openSettings: none, pair: none, close: none))),
            ("2-welcome-pair", AnyView(OnboardingContent(granted: true, openSettings: none, pair: none, close: none))),
            ("3-pairing-code", AnyView(PairingContent(state: .code(url: "couchremote://pair?v=1&id=7B9EA867-C069-4254-91A0-64BB7325DF09&k=demo-key-not-real&n=MacBook", digits: "042917", expiresAt: .now.addingTimeInterval(287)), newCode: none, cancel: none, close: none))),
            ("4-pairing-done", AnyView(PairingContent(state: .paired("Aditya’s iPhone"), newCode: none, cancel: none, close: none))),
            ("5-pairing-expired", AnyView(PairingContent(state: .expired, newCode: none, cancel: none, close: none))),
            ("6-menu-ready", AnyView(MenuPanelContent(state: base, actions: actions))),
            ("7-menu-connected", AnyView(MenuPanelContent(state: connected, actions: actions))),
            ("8-menu-needs-access", AnyView(MenuPanelContent(state: needsAccess, actions: actions))),
        ]
        for (name, view) in screens {
            for scheme in [ColorScheme.light, .dark] {
                let renderer = ImageRenderer(content: view.environment(\.colorScheme, scheme))
                renderer.scale = 2
                guard let image = renderer.cgImage else { continue }
                let rep = NSBitmapImageRep(cgImage: image)
                let file = url.appendingPathComponent("\(name)-\(scheme == .dark ? "dark" : "light").png")
                try? rep.representation(using: .png, properties: [:])?.write(to: file)
            }
        }
        exit(0)
    }
}
#endif
