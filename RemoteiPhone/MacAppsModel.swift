import Observation
import RemoteKit
import UIKit

/// The iPhone half of the app launcher: the connected Mac's running and installed apps, and their
/// icons. Lists come only while something on screen watches them (the Apps page or sheet).
@Observable
final class MacAppsModel {
    /// In the Mac's order (launch order).
    private(set) var running: [MacApp] = []
    /// The Apps page's keys: up to `deckSize` open apps. An app keeps its key while it's open, the
    /// app in front always has one, and when there are more apps than keys, the one used least
    /// recently gives its key up.
    private(set) var deck: [MacApp] = []
    static let deckSize = 7
    /// Alphabetical.
    private(set) var installed: [MacApp] = []
    private(set) var hasInstalled = false
    private(set) var icons: [String: UIImage] = [:]

    @ObservationIgnored var send: (Message) -> Void = { _ in }
    @ObservationIgnored private var watchers = 0
    /// Icons asked for over this connection.
    @ObservationIgnored private var requested: Set<String> = []
    @ObservationIgnored private var assembler = AppDataAssembler()
    /// When each app was last seen in front (a counter, not a time).
    @ObservationIgnored private var lastInFront: [String: Int] = [:]
    @ObservationIgnored private var updates = 0

    func watch() {
        watchers += 1
        if watchers == 1 { send(.apps(.watch)) }
    }

    func unwatch() {
        guard watchers > 0 else { return }
        watchers -= 1
        if watchers == 0 { send(.apps(.stopWatching)) }
    }

    /// A new connection: ask again if something is still watching.
    func connected() {
        if watchers > 0 { send(.apps(.watch)) }
    }

    /// The link ended. Icons stay (they're the same next time).
    func reset() {
        running = []
        deck = []
        installed = []
        hasInstalled = false
        requested = []
        assembler.reset()
    }

    /// Shows a saved icon at once and asks the Mac for a fresh one, once per connection.
    func needIcon(_ bundleID: String) {
        if icons[bundleID] == nil, let saved = Self.savedIcon(bundleID) { icons[bundleID] = saved }
        guard !requested.contains(bundleID) else { return }
        requested.insert(bundleID)
        send(.apps(.icon(bundleID: bundleID)))
    }

    func perform(_ action: AppAction, _ app: MacApp) {
        send(.appAction(action, bundleID: app.bundleID))
        Analytics.capture(.macAppAction, ["action": String(describing: action)])
    }

    func receive(_ part: AppDataPart) {
        guard let bytes = assembler.add(part) else { return }
        switch part.kind {
        case .running:
            if let apps = MacApp.decodeList(bytes) {
                running = apps
                deck = nextDeck(apps)
            }
        case .installed:
            if let apps = MacApp.decodeList(bytes) {
                installed = apps
                hasInstalled = true
            }
        case .icon:
            guard let (bundleID, png) = AppIconData.decode(bytes), let image = UIImage(data: Data(png), scale: 3) else { return }
            icons[bundleID] = image
            Self.saveIcon(png, bundleID)
        }
    }

    private func nextDeck(_ apps: [MacApp]) -> [MacApp] {
        updates += 1
        let front = apps.first { $0.isActive }
        if let front { lastInFront[front.bundleID] = updates }
        let byID = Dictionary(apps.map { ($0.bundleID, $0) }, uniquingKeysWith: { first, _ in first })

        // Apps that still run keep their keys (with their new state); then the rest, in the Mac's order.
        var keys = deck.compactMap { byID[$0.bundleID] }
        let kept = Set(keys.map(\.bundleID))
        keys += apps.filter { !kept.contains($0.bundleID) }.prefix(max(0, Self.deckSize - keys.count))

        if let front, !keys.contains(where: { $0.bundleID == front.bundleID }),
           let oldest = keys.indices.min(by: { lastInFront[keys[$0].bundleID, default: 0] < lastInFront[keys[$1].bundleID, default: 0] }) {
            keys[oldest] = front
        }
        return keys
    }

    // MARK: Icon cache (Caches/AppIcons; the system may clear it)

    private static let folder: URL? = {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let folder = caches.appendingPathComponent("AppIcons", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }()

    private static func file(_ bundleID: String) -> URL? {
        let safe = bundleID.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || $0 == "." || $0 == "-" ? String($0) : "_" }.joined()
        return folder?.appendingPathComponent(safe).appendingPathExtension("png")
    }

    private static func savedIcon(_ bundleID: String) -> UIImage? {
        file(bundleID).flatMap { try? Data(contentsOf: $0) }.flatMap { UIImage(data: $0, scale: 3) }
    }

    private static func saveIcon(_ png: [UInt8], _ bundleID: String) {
        guard let url = file(bundleID) else { return }
        try? Data(png).write(to: url, options: .atomic)
    }
}
