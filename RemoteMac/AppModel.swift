import Foundation
import Observation

@Observable
final class AppModel {
    static let shared = AppModel()

    let pairing: PairingStore
    let sleepTimer: SleepTimer
    let server: RemoteServer
    let launchAtLogin = LaunchAtLogin()
    let updates = UpdateChecker()
    private(set) var accessibilityGranted = AccessibilityPermission.isTrusted

    @ObservationIgnored private var started = false

    init() {
        let pairing = PairingStore()
        let sleepTimer = SleepTimer()
        self.pairing = pairing
        self.sleepTimer = sleepTimer
        server = RemoteServer(pairing: pairing, sleepTimer: sleepTimer)
        server.updateAvailable = { [updates] in updates.available }
        updates.onChange = { [server] in server.pushStatus() }
        // Quitting to update drops the phone and forgets a sleep timer or a pairing code: wait for none.
        updates.canRestartNow = { [server, sleepTimer] in
            !server.isClientConnected && server.pairingCode == nil && sleepTimer.remainingSeconds() == nil
        }
    }

    func start() {
        guard !started else { return }
        started = true
        server.start()
        updates.start()

        // First run: a welcome window, not a system dialog thrown at the user the moment the app opens.
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            OnboardingWindowController.shared.showIfNeeded(model: self)
        }

        #if DEBUG
        // Test hook: with COUCHREMOTE_DEBUG_PAIRING_URL_FILE set, open a pairing invite at
        // launch and write its URL to that file (lets the simulator pair without a camera).
        if let path = ProcessInfo.processInfo.environment["COUCHREMOTE_DEBUG_PAIRING_URL_FILE"] {
            let invite = server.beginPairing()
            try? invite.url.absoluteString.write(toFile: path, atomically: true, encoding: .utf8)
            // The 6-digit fallback code goes next to it, for testing pairing by code.
            try? (server.pairingCode ?? "").write(toFile: path + ".code", atomically: true, encoding: .utf8)
        }
        #endif

        Task {
            while !Task.isCancelled {
                accessibilityGranted = AccessibilityPermission.isTrusted
                server.setAccessibilityGranted(accessibilityGranted)
                server.tick()
                #if DEBUG
                if let path = ProcessInfo.processInfo.environment["COUCHREMOTE_DEBUG_PAIRING_URL_FILE"] {
                    try? (server.pairingCode ?? "").write(toFile: path + ".code", atomically: true, encoding: .utf8)
                }
                #endif
                if sleepTimer.consumeIfExpired() { server.sleepSystemNow() }
                updates.installIfIdle()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func beginPairing() {
        server.beginPairing()
        PairingWindowController.shared.show(model: self)
    }

    func cancelPairing() {
        server.cancelPairing()
    }
}
