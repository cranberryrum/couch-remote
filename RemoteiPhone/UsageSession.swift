import RemoteKit
import SwiftUI
import WidgetKit

/// Counts what's used while a Mac is connected and sends it when the session ends: one event for
/// the session and one per thing used, instead of one per press.
final class UsageSession {
    enum Kind: String { case key, gesture, menu }
    private struct Action: Hashable { let kind: Kind; let name: String }

    private let began = ContinuousClock.now
    private var counts: [Action: Int] = [:]
    private var pages: Set<String> = []
    private var drops = 0

    private static let firstActionKey = "analytics.firstActionSent"

    func used(_ name: String, _ kind: Kind) {
        counts[Action(kind: kind, name: name), default: 0] += 1
        guard !UserDefaults.standard.bool(forKey: Self.firstActionKey) else { return }
        UserDefaults.standard.set(true, forKey: Self.firstActionKey)
        Analytics.capture(.firstActionSent, ["action": name, "kind": kind.rawValue, "seconds_after_connecting": Analytics.seconds(since: began)])
    }

    func opened(page: String) { pages.insert(page) }
    func dropped() { drops += 1 }

    /// Counts what the trackpad and air mouse send. Never looks at keys, which may be typing.
    func sent(_ message: Message) {
        switch message {
        case .click(.left, _): used("tap", .gesture)
        case .click(.right, _): used("right_click", .gesture)
        case .button(.left, .down): used("drag", .gesture)
        case .scroll(_, _, .ended): used("scroll", .gesture)
        default: break
        }
    }

    func end(_ reason: String, latencyMs: Double?) {
        for (action, count) in counts {
            Analytics.capture(.remoteActionUsed, ["action": action.name, "kind": action.kind.rawValue, "count": count])
        }
        var properties: [String: Any] = [
            "reason": reason,
            "seconds": Analytics.seconds(since: began),
            "actions": counts.values.reduce(0, +),
            "actions_used": counts.keys.map(\.name).sorted(),
            "pages_opened": pages.sorted(),
            "drops": drops,
        ]
        if let latencyMs { properties["latency_ms"] = Int(latencyMs.rounded()) }
        Analytics.capture(.remoteSessionEnded, properties)
    }
}

extension Access {
    /// The plan as events call it.
    var analyticsName: String {
        switch self {
        case .trialNotStarted: "not_started"
        case .trial: "trial"
        case .free: "free"
        case .pro(.earlySupporter): "early_supporter"
        case .pro: "pro"
        }
    }
}

/// App opens, updates, and once a day how the app is set up.
enum AppUsage {
    private static let defaults = UserDefaults.standard
    private static let firstOpenKey = "analytics.firstOpen"
    private static let versionKey = "analytics.version"
    private static let snapshotKey = "analytics.snapshotDay"

    static func opened(cold: Bool, pairedMacs: Int) {
        let now = Date().timeIntervalSince1970
        let saved = defaults.double(forKey: firstOpenKey)
        if saved == 0 { defaults.set(now, forKey: firstOpenKey) }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let previous = defaults.string(forKey: versionKey)
        defaults.set(version, forKey: versionKey)

        Analytics.capture(.appOpened, [
            // Someone with a Mac paired was here before events existed.
            "is_first_open": saved == 0 && pairedMacs == 0,
            "is_cold_start": cold,
            "days_since_first_open": saved == 0 ? 0 : Int((now - saved) / 86_400),
            "paired_macs": pairedMacs,
        ])
        if let previous, previous != version {
            Analytics.capture(.appUpdated, ["from_version": previous])
        }
    }

    /// Leaving the app ends the session: get its events out before iOS suspends us.
    static func closed() {
        guard Analytics.isOn else { return }
        Analytics.flush()
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        let end: @MainActor () -> Void = {
            guard task != .invalid else { return }
            app.endBackgroundTask(task)
            task = .invalid
        }
        task = app.beginBackgroundTask(expirationHandler: end)
        Task {
            try? await Task.sleep(for: .seconds(5))
            end()
        }
    }

    static func snapshotIfNewDay(pairedMacs: Int) async {
        let today = Date().formatted(.iso8601.year().month().day())
        guard defaults.string(forKey: snapshotKey) != today else { return }
        defaults.set(today, forKey: snapshotKey)

        let widgets = await widgetKinds()
        var controls = 0
        if #available(iOS 18, *) { controls = (try? await ControlCenter.shared.currentControls().count) ?? 0 }
        Analytics.capture(.dailySnapshot, [
            "paired_macs": pairedMacs,
            "widgets": widgets.count,
            "widget_kinds": Set(widgets).sorted(),
            "controls": controls,
            "night_mode": defaults.bool(forKey: "nightMode"),
            "air_mouse": defaults.bool(forKey: AirMouseSetting.key),
            "voice_over": UIAccessibility.isVoiceOverRunning,
        ])
    }

    /// Our own widgets on the Home and Lock Screens, e.g. "remote" or "mac-apps".
    private static func widgetKinds() async -> [String] {
        await withCheckedContinuation { continuation in
            WidgetCenter.shared.getCurrentConfigurations { result in
                let kinds = (try? result.get())?.map { $0.kind.components(separatedBy: ".").last ?? $0.kind } ?? []
                continuation.resume(returning: kinds)
            }
        }
    }
}
