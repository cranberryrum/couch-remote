import Foundation
import OSLog
import PostHog
import RemoteKit

/// Usage events, sent to PostHog from the app, the widgets and the share sheet. No names, but not
/// anonymous: PostHog stores the sender's IP address with each one.
/// What each event is for: docs/ANALYTICS.md. What people are told: PRIVACY.md.
///
/// Never put in a property: anything typed, copied, linked or searched; a Mac's, app's or sound
/// output's name; an app's bundle ID; `SharedPairings.deviceID` (that one is for pairing).
enum Analytics {
    /// Couch Remote's PostHog project token (`phc_…`). It's a public client key, fine to commit.
    /// nil: nothing is sent.
    private static let projectToken: String? = "phc_prs9Qdqn5NkAg2yG2nxQknxGQo8qec4VDG4FhVwFvpyY"
    private static let host = "https://us.i.posthog.com"

    enum Event: String {
        // Opening the app
        case appOpened = "app_opened"
        case appUpdated = "app_updated"
        case linkOpened = "link_opened"
        case dailySnapshot = "daily_snapshot"
        // Setup and pairing
        case setupStageReached = "setup_stage_reached"
        case setupHelpOpened = "setup_help_opened"
        case macAppSheetOpened = "mac_app_sheet_opened"
        case macAppLinkSent = "mac_app_link_sent"
        case scannerOpened = "scanner_opened"
        case cameraPermissionAnswered = "camera_permission_answered"
        case localNetworkDenied = "local_network_denied"
        case qrRejected = "qr_rejected"
        case codeEntryOpened = "code_entry_opened"
        case codeSubmitted = "code_submitted"
        case pairingStarted = "pairing_started"
        case macPaired = "mac_paired"
        case firstActionSent = "first_action_sent"
        // Connecting
        case macConnected = "mac_connected"
        case connectionFailed = "connection_failed"
        case connectionDropped = "connection_dropped"
        // The remote
        case remoteSessionEnded = "remote_session_ended"
        case remoteActionUsed = "remote_action_used"
        case sleepTimerSet = "sleep_timer_set"
        case sleepTimerCancelled = "sleep_timer_cancelled"
        case nightModeChanged = "night_mode_changed"
        case airMouseChanged = "air_mouse_changed"
        case pointerSizeChanged = "pointer_size_changed"
        case soundOutputSelected = "sound_output_selected"
        case sentToMac = "sent_to_mac"
        case macAppAction = "mac_app_action"
        case powerActionUsed = "power_action_used"
        // My Macs
        case macRenamed = "mac_renamed"
        case macForgotten = "mac_forgotten"
        case freeMacChosen = "free_mac_chosen"
        // Outside the app: widgets, controls, Shortcuts, the share sheet
        case quickActionUsed = "quick_action_used"
        // Pro
        case trialStarted = "trial_started"
        case paywallShown = "paywall_shown"
        case paywallFeatureViewed = "paywall_feature_viewed"
        case paywallClosed = "paywall_closed"
        case paywallPriceFailed = "paywall_price_failed"
        case purchaseStarted = "purchase_started"
        case purchaseCompleted = "purchase_completed"
        case purchaseFailed = "purchase_failed"
        case purchaseRefunded = "purchase_refunded"
        case purchasesRestored = "purchases_restored"
        // Growth
        case aboutOpened = "about_opened"
        case aboutLinkTapped = "about_link_tapped"
        case reviewPromptRequested = "review_prompt_requested"
        case featureRequested = "feature_requested"
    }

    private static let log = Logger(subsystem: "com.adityakolte.couchremote.ios", category: "analytics")
    private static let idAccount = "analytics.id"
    private static let offAccount = "analytics.off"
    private static let planAccount = "analytics.plan"
    private static var started = false
    private static var once: Set<String> = []

    /// Which part of Couch Remote is sending.
    private static let surface: String = {
        let id = Bundle.main.bundleIdentifier ?? ""
        return id.hasSuffix(".widgets") ? "widget_extension" : id.hasSuffix(".share") ? "share_extension" : "app"
    }()

    // MARK: Sending

    static func capture(_ event: Event, _ properties: [String: Any] = [:]) {
        guard isOn, start() else { return }
        var all = properties
        all["surface"] = surface
        all["plan"] = plan
        #if DEBUG
        all["build_type"] = "debug"
        log.debug("\(event.rawValue, privacy: .public) \(String(describing: properties), privacy: .public)")
        #else
        all["build_type"] = "release"
        #endif
        PostHogSDK.shared.capture(event.rawValue, properties: all)
    }

    /// For things that can happen over and over while a screen is up: sent the first time per launch.
    static func captureOncePerLaunch(_ event: Event, _ properties: [String: Any] = [:]) {
        let key = event.rawValue + properties.map { "\($0.key)=\($0.value)" }.sorted().joined()
        guard once.insert(key).inserted else { return }
        capture(event, properties)
    }

    /// Runs one action from outside the app and records how it went. The action's own result or
    /// error passes through untouched.
    static func quickAction<T>(_ action: String, from source: String, _ details: [String: Any] = [:], _ work: () async throws -> T) async throws -> T {
        let began = ContinuousClock.now
        var properties = details
        properties["action"] = action
        properties["source"] = source
        do {
            let value = try await work()
            properties["result"] = "ok"
            properties["seconds"] = seconds(since: began)
            capture(.quickActionUsed, properties)
            flush()
            return value
        } catch {
            properties["result"] = (error as? MacLinkError)?.reason ?? "error"
            properties["seconds"] = seconds(since: began)
            capture(.quickActionUsed, properties)
            flush()
            throw error
        }
    }

    /// Seconds since `start`, to a tenth.
    static func seconds(since start: ContinuousClock.Instant) -> Double {
        let elapsed = (ContinuousClock.now - start).components
        return ((Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18) * 10).rounded() / 10
    }

    /// Sends what's waiting now. Unsent events stay on disk and go out next time.
    static func flush() {
        if started { PostHogSDK.shared.flush() }
    }

    // MARK: Shared with the extensions (through the Keychain group)

    /// The switch in About. Off: nothing is sent from any part of the app.
    static var isOn: Bool {
        get { SharedPairings.store.read(offAccount) == nil }
        set {
            if newValue {
                SharedPairings.store.delete(offAccount)
                if start() { PostHogSDK.shared.optIn() }
            } else {
                try? SharedPairings.store.write(Data("1".utf8), account: offAccount)
                if started { PostHogSDK.shared.optOut() }
            }
        }
    }

    /// not_started, trial, free, pro or early_supporter: last known, written by the app.
    static var plan: String {
        get { SharedPairings.store.read(planAccount).flatMap { String(data: $0, encoding: .utf8) } ?? "unknown" }
        set {
            guard newValue != plan else { return }
            try? SharedPairings.store.write(Data(newValue.utf8), account: planAccount)
        }
    }

    /// One random ID for the app and its extensions, so a widget tap counts as the same person as
    /// the app. Made up for this; tied to nothing else. nil when the Keychain can't be used, as
    /// before the first unlock after a restart.
    private static func sharedID() -> UUID? {
        let store = SharedPairings.store
        if let id = store.read(idAccount).flatMap({ String(data: $0, encoding: .utf8) }).flatMap(UUID.init) { return id }
        let id = UUID()
        do { try store.write(Data(id.uuidString.utf8), account: idAccount) } catch { return nil }
        return id
    }

    // MARK: Setup

    /// Starts PostHog on the first event. False when there's no project to send to.
    private static func start() -> Bool {
        if started { return true }
        var token = projectToken
        var server = host
        #if DEBUG
        if let test = debugHost { (token, server) = ("phc_local_test", test) }
        #endif
        guard let token, !token.isEmpty else {
            #if DEBUG
            if once.insert("no-token").inserted {
                log.error("Analytics.projectToken variable required by PostHog is missing or un-configured, this causes events to be silently missed. This error stops appearing once Analytics.projectToken is configured")
            }
            #endif
            return false
        }
        // Without the Keychain there's no telling whether the person turned this off, so send nothing.
        guard let id = sharedID() else { return false }
        started = true
        let config = PostHogConfig(projectToken: token, host: server)
        config.personProfiles = .never
        config.getAnonymousId = { _ in id }
        config.disableGeoIp = true
        // Only the events above: nothing automatic.
        config.captureApplicationLifecycleEvents = false
        config.captureScreenViews = false
        config.captureElementInteractions = false
        config.enableSwizzling = false
        config.capturePushNotificationSubscriptions = false
        config.capturePushNotificationOpened = false
        config.preloadFeatureFlags = false
        config.sendFeatureFlagEvent = false
        config.setDefaultPersonProperties = false
        config.sessionReplay = false
        config.surveys = false
        // Always "iPhone" for apps like this one, but a name has no business here.
        config.setBeforeSend { event in
            event.properties["$device_name"] = nil
            return event
        }
        // An extension may be suspended right after its action. Events wait on disk either way.
        if surface != "app" { config.flushAt = 1 }
        PostHogSDK.shared.setup(config)
        // An earlier opt-out is remembered by the SDK in this process; the switch is what counts.
        if PostHogSDK.shared.isOptOut() { PostHogSDK.shared.optIn() }
        return true
    }

    #if DEBUG
    private static let debugHostAccount = "analytics.debugHost"
    /// Launch the app with COUCHREMOTE_DEBUG_ANALYTICS_HOST=http://… to send to a local server
    /// instead of PostHog (or "off" to stop). Shared, so the extensions follow.
    static var debugHost: String? {
        if let value = ProcessInfo.processInfo.environment["COUCHREMOTE_DEBUG_ANALYTICS_HOST"] {
            if value == "off" { SharedPairings.store.delete(debugHostAccount); return nil }
            try? SharedPairings.store.write(Data(value.utf8), account: debugHostAccount)
            return value
        }
        return SharedPairings.store.read(debugHostAccount).flatMap { String(data: $0, encoding: .utf8) }
    }
    #endif
}

extension MacLinkError {
    /// The case alone: the cases carry the Mac's name, which is never sent.
    var reason: String {
        switch self {
        case .noMac: "no_mac"
        case .notFound: "not_reachable"
        case .rejected: "rejected"
        case .ended(_, let reason): "mac_\(reason.map { String(describing: $0) } ?? "closed")"
        case .blocked: "accessibility_off"
        case .macTooOld: "mac_too_old"
        case .tooLong: "too_long"
        case .needsPro: "needs_pro"
        }
    }
}
