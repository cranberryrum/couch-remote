import AppKit
import Observation
import OSLog
import RemoteKit
import Sparkle

/// Keeps the Mac app up to date with Sparkle. The iPhone app updates through the App Store; this one
/// is a DMG, so without this it would never change and the two would drift apart.
///
/// Once a day Sparkle reads the appcast attached to the latest GitHub release. A newer build is
/// downloaded in the background, its EdDSA signature checked against the key built into this app,
/// and installed without a click, but only while nothing is in use (no phone connected, no sleep
/// timer, no pairing): then the app quits, is replaced, and reopens. Otherwise it waits until then,
/// or installs when you quit. Nothing about this Mac is sent (system profiling is off). The menu's
/// "Update automatically" switch turns off the daily check.
@Observable
final class UpdateChecker: NSObject {
    /// The newer version, once one is found (shown in the menu and passed on to the phone).
    private(set) var available: String?
    private(set) var isEnabled: Bool

    /// Called when `available` changes, so the connected phone can be told.
    @ObservationIgnored var onChange: (() -> Void)?
    /// Whether the app is idle enough to quit and reopen right now.
    @ObservationIgnored var canRestartNow: () -> Bool = { true }

    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    /// Installs the downloaded update and reopens the app. Set once one is ready.
    @ObservationIgnored private var installNow: (() -> Void)?
    @ObservationIgnored private let log = Logger(subsystem: "com.adityakolte.couchremote.mac", category: "updates")

    /// Same key as the old GitHub check, so someone who turned that off stays off.
    private static let enabledKey = "checkForUpdates"

    static var current: AppVersion? {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init)
    }

    override init() {
        isEnabled = UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true
        super.init()
    }

    func start() {
        guard controller == nil else { return }
        #if DEBUG
        // Debug builds don't update themselves (they'd be replaced by the release).
        if ProcessInfo.processInfo.environment["COUCHREMOTE_DEBUG_SPARKLE"] == nil { return }
        #endif
        guard Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String != "" else {
            log.error("No SUPublicEDKey in this build; updates are off")
            return
        }
        let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
        self.controller = controller
        apply()
        do { try controller.updater.start() } catch { log.error("Sparkle didn't start: \(error.localizedDescription)") }
    }

    func setEnabled(_ on: Bool) {
        guard on != isEnabled else { return }
        isEnabled = on
        UserDefaults.standard.set(on, forKey: Self.enabledKey)
        apply()
        if on { controller?.updater.checkForUpdatesInBackground() }
    }

    /// The menu's Update key: install what's ready now, or look for an update and show Sparkle's window.
    func updateNow() {
        if let installNow {
            installNow()
        } else {
            controller?.checkForUpdates(nil)
        }
    }

    /// Called every second; installs a waiting update once nothing is in use.
    func installIfIdle() {
        guard isEnabled, let installNow, canRestartNow() else { return }
        log.info("Installing the downloaded update and relaunching")
        self.installNow = nil
        installNow()
    }

    private func apply() {
        guard let updater = controller?.updater else { return }
        updater.automaticallyChecksForUpdates = isEnabled
        updater.automaticallyDownloadsUpdates = isEnabled
    }

    private func set(_ version: String?) {
        guard version != available else { return }
        available = version
        onChange?()
    }
}

extension UpdateChecker: @preconcurrency SPUUpdaterDelegate {
    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        set(item.displayVersionString)
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        set(nil)
    }

    /// The update is downloaded and checked. Returning true keeps Sparkle from waiting for a quit:
    /// `installIfIdle` runs the block as soon as nothing is in use.
    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem, immediateInstallationBlock: @escaping () -> Void) -> Bool {
        set(item.displayVersionString)
        installNow = immediateInstallationBlock
        installIfIdle()
        return true
    }
}

/// A menu-bar app has no window to show Sparkle's alert behind, so Sparkle asks it to opt in to
/// "gentle reminders". Updates install on their own here; an alert only appears for a manual check.
extension UpdateChecker: @preconcurrency SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }
}
