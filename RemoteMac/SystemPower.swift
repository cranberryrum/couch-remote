import AppKit
import CoreServices
import os

/// Display off, lock, restart and shut down, as the phone's Power page asks. (Sleep is
/// `SystemSleep`.) None of these need root.
nonisolated enum SystemPower {
    private static let log = Logger(subsystem: "com.adityakolte.couchremote.mac", category: "power")

    /// Turns the screens off. The Mac stays awake and the phone stays connected; moving the
    /// pointer wakes the screens again.
    static func displayOff() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["displaysleepnow"]
        do { try process.run() } catch { log.error("pmset displaysleepnow failed: \(error)") }
    }

    /// Locks the screen like  ▸ Lock Screen. Uses the call behind that menu item (in the private
    /// login framework; fine outside the Mac App Store). Returns false if it isn't there, so the
    /// caller can fall back to pressing ⌃⌘Q.
    static func lockScreen() -> Bool {
        typealias Lock = @convention(c) () -> Int32
        guard let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
              let symbol = dlsym(handle, "SACLockScreenImmediate") else {
            log.error("SACLockScreenImmediate not found; falling back to ⌃⌘Q")
            return false
        }
        let result = unsafeBitCast(symbol, to: Lock.self)()
        if result != 0 { log.error("SACLockScreenImmediate returned \(result)") }
        return result == 0
    }

    /// The same as  ▸ Restart… without its dialog (the phone already asked). Apps are asked to
    /// quit, so one with unsaved work can still stop it.
    @discardableResult
    static func restart() -> Bool { askLoginWindow(AEEventID(kAERestart)) }

    /// The same as  ▸ Shut Down… without its dialog (the phone already asked). Apps are asked to
    /// quit, so one with unsaved work can still stop it.
    @discardableResult
    static func shutDown() -> Bool { askLoginWindow(AEEventID(kAEShutDown)) }

    /// macOS may ask once whether Couch Remote can control "loginwindow" (Privacy & Security ▸
    /// Automation); until it's allowed this returns false.
    private static func askLoginWindow(_ eventID: AEEventID) -> Bool {
        let target = NSAppleEventDescriptor(bundleIdentifier: "com.apple.loginwindow")
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass),
            eventID: eventID,
            targetDescriptor: target,
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        do {
            try event.sendEvent(options: [.noReply], timeout: 10)
            return true
        } catch {
            log.error("loginwindow refused the event: \(error)")
            return false
        }
    }
}
