import Foundation
import Observation
import OSLog
import RemoteKit

/// Notices when a newer Mac app has been released. The iPhone app updates itself through the App
/// Store; this one is a DMG, so without this it would never change, and the two drift apart.
///
/// Once a day it asks GitHub for the tag of the latest release and compares it with this build.
/// Nothing about this Mac is sent beyond what any web request carries. It only *tells* you: the
/// download is a link, never installed behind your back. Can be switched off in the menu.
@Observable
final class UpdateChecker {
    /// The newer version, when there is one.
    private(set) var available: AppVersion?
    private(set) var isEnabled: Bool

    /// Called when `available` changes, so the connected phone can be told.
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private let log = Logger(subsystem: "com.adityakolte.couchremote.mac", category: "updates")

    private static let enabledKey = "checkForUpdates"
    private static let interval: Duration = .seconds(24 * 60 * 60)
    private static let firstCheckDelay: Duration = .seconds(10)

    static var current: AppVersion? {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init)
    }

    init() {
        isEnabled = UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    func start() {
        loop?.cancel()
        guard isEnabled else { return }
        loop = Task { [weak self] in
            try? await Task.sleep(for: Self.firstCheckDelay)
            while !Task.isCancelled {
                await self?.check()
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    func setEnabled(_ on: Bool) {
        guard on != isEnabled else { return }
        isEnabled = on
        UserDefaults.standard.set(on, forKey: Self.enabledKey)
        if on {
            start()
        } else {
            loop?.cancel()
            loop = nil
            set(nil)
        }
    }

    private func check() async {
        #if DEBUG
        // Test hook: COUCHREMOTE_DEBUG_UPDATE_VERSION=9.9.9 pretends that version was just released.
        if let fake = ProcessInfo.processInfo.environment["COUCHREMOTE_DEBUG_UPDATE_VERSION"] {
            return set(AppVersion(fake))
        }
        #endif
        guard let current = Self.current else { return }
        var request = URLRequest(url: Creator.latestReleaseAPI, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await Self.session.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return }
            let release = try JSONDecoder().decode(Release.self, from: data)
            guard !release.draft, !release.prerelease, let latest = AppVersion(release.tag_name) else { return }
            set(latest > current ? latest : nil)
        } catch {
            // Offline, rate-limited, GitHub down: stay quiet and try again tomorrow.
            log.info("Update check failed: \(error.localizedDescription)")
        }
    }

    private func set(_ version: AppVersion?) {
        guard version != available else { return }
        available = version
        onChange?()
    }

    /// No cookies, no cache, no stored credentials: each check is a bare request.
    private static let session = URLSession(configuration: .ephemeral)

    private struct Release: Decodable {
        let tag_name: String
        let draft: Bool
        let prerelease: Bool
    }
}
