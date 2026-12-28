import AppKit
import OSLog
import RemoteKit

/// The Mac half of the app launcher: lists the apps for the phone, sends their icons, and opens,
/// hides or quits one. Only regular apps (with a Dock icon) are listed; menu-bar and background
/// helpers aren't. Needs no permission: it's what the Dock and Launchpad do.
final class AppLauncher {
    /// Sends to the connected phone.
    var send: ([Message]) -> Void = { _ in }

    private var watching = false
    private var observers: [NSObjectProtocol] = []
    private var pendingRunning: Task<Void, Never>?
    private var installedScan: Task<Void, Never>?
    /// PNGs by bundle ID, kept while the app runs (icons rarely change).
    private var icons: [String: [UInt8]] = [:]
    private let log = Logger(subsystem: "com.adityakolte.couchremote.mac", category: "apps")

    private static let iconPixels = 96

    func handle(_ request: AppsRequest) {
        switch request {
        case .watch:
            startWatching()
        case .stopWatching:
            stopWatching()
        case .icon(let bundleID):
            sendIcon(bundleID)
        }
    }

    /// Answers a one-off request (from a widget's link) straight to `reply`, without touching what
    /// the app's link is watching: the installed list for `watch`, nothing for `stopWatching`.
    func answer(_ request: AppsRequest, reply: @escaping ([Message]) -> Void) {
        switch request {
        case .watch:
            Task {
                let apps = await Task.detached(priority: .userInitiated) { Self.installedApps() }.value
                if let messages = Self.dataMessages(.installed, MacApp.encodeList(apps)) { reply(messages) }
            }
        case .stopWatching:
            break
        case .icon(let bundleID):
            if let png = icons[bundleID] ?? makeIcon(bundleID) {
                icons[bundleID] = png
                if let messages = Self.dataMessages(.icon, AppIconData.encode(bundleID: bundleID, png: png)) { reply(messages) }
            }
        }
    }

    func perform(_ action: AppAction, bundleID: String) {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.activationPolicy == .regular }
        switch action {
        case .open:
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
                return log.error("No app with that bundle ID")
            }
            running.forEach { $0.unhide() }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            // Since macOS 14 an app comes to the front only if the one in front lets it. When that's
            // this app (its window is open), step aside; then ask once more in case it still didn't.
            NSApp.yieldActivation(toApplicationWithBundleIdentifier: bundleID)
            NSWorkspace.shared.openApplication(at: url, configuration: configuration) { [log] app, error in
                if let error { return log.error("Couldn't open the app: \(error.localizedDescription)") }
                if let app, !app.isActive { app.activate() }
            }
        case .hide:
            running.forEach { $0.hide() }
        case .quit:
            running.forEach { $0.terminate() }
        }
    }

    /// The phone went away.
    func stop() {
        stopWatching()
    }

    // MARK: Lists

    private func startWatching() {
        if !watching {
            watching = true
            let center = NSWorkspace.shared.notificationCenter
            let names: [Notification.Name] = [
                NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                NSWorkspace.didActivateApplicationNotification, NSWorkspace.didHideApplicationNotification,
                NSWorkspace.didUnhideApplicationNotification,
            ]
            observers = names.map { name in
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.runningChanged() }
                }
            }
        }
        sendRunning()
        installedScan?.cancel()
        installedScan = Task { [weak self] in
            let apps = await Task.detached(priority: .userInitiated) { Self.installedApps() }.value
            guard !Task.isCancelled, let self, self.watching else { return }
            self.sendData(.installed, MacApp.encodeList(apps))
        }
    }

    private func stopWatching() {
        watching = false
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers = []
        pendingRunning?.cancel()
        installedScan?.cancel()
    }

    /// Switching apps fires several notifications at once: send one list after them.
    private func runningChanged() {
        pendingRunning?.cancel()
        pendingRunning = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            self?.sendRunning()
        }
    }

    private func sendRunning() {
        guard watching else { return }
        let own = Bundle.main.bundleIdentifier
        let apps = NSWorkspace.shared.runningApplications.compactMap { app -> MacApp? in
            guard app.activationPolicy == .regular, let id = app.bundleIdentifier, id != own else { return nil }
            return MacApp(bundleID: id, name: app.localizedName ?? id, isActive: app.isActive, isHidden: app.isHidden)
        }
        sendData(.running, MacApp.encodeList(apps))
    }

    private func sendData(_ kind: AppDataKind, _ bytes: [UInt8]) {
        guard let messages = Self.dataMessages(kind, bytes) else {
            return log.error("App data too large to send")
        }
        send(messages)
    }

    private static func dataMessages(_ kind: AppDataKind, _ bytes: [UInt8]) -> [Message]? {
        Message.appDataMessages(kind, bytes: bytes, transferID: .random(in: .min ... .max))
    }

    /// Apps in the usual folders (and one folder down, for apps kept in their own folder), plus
    /// Finder. Skips apps without a Dock icon.
    nonisolated private static func installedApps() -> [MacApp] {
        let files = FileManager.default
        let home = files.homeDirectoryForCurrentUser.path
        let folders = ["/Applications", "/System/Applications", "/System/Applications/Utilities", "\(home)/Applications"]
        var urls = [URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")]
        for folder in folders {
            let base = URL(fileURLWithPath: folder)
            for item in (try? files.contentsOfDirectory(at: base, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [] {
                if item.pathExtension == "app" {
                    urls.append(item)
                } else if (try? item.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    let inner = (try? files.contentsOfDirectory(at: item, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
                    urls += inner.filter { $0.pathExtension == "app" }
                }
            }
        }
        var seen = Set<String>()
        var apps: [MacApp] = []
        for url in urls {
            guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier, !seen.contains(id) else { continue }
            let info = bundle.infoDictionary ?? [:]
            if (info["LSUIElement"] as? Bool) == true || (info["LSUIElement"] as? String) == "1"
                || (info["LSBackgroundOnly"] as? Bool) == true { continue }
            seen.insert(id)
            var name = files.displayName(atPath: url.path)
            if name.hasSuffix(".app") { name = String(name.dropLast(4)) }
            apps.append(MacApp(bundleID: id, name: name))
        }
        return apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    // MARK: Icons

    private func sendIcon(_ bundleID: String) {
        if let png = icons[bundleID] ?? makeIcon(bundleID) {
            icons[bundleID] = png
            sendData(.icon, AppIconData.encode(bundleID: bundleID, png: png))
        }
    }

    private func makeIcon(_ bundleID: String) -> [UInt8]? {
        let image: NSImage
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first, let icon = app.icon {
            image = icon
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            image = NSWorkspace.shared.icon(forFile: url.path)
        } else {
            return nil
        }
        let pixels = Self.iconPixels
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        rep.size = NSSize(width: pixels, height: pixels)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:]).map { [UInt8]($0) }
    }
}
