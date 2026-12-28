import Security
import SwiftUI

@main
struct RemoteiPhoneApp: App {
    @State private var client: RemoteClient
    @State private var store: ProStore
    @State private var idle = IdleManager()
    /// Coming to the front counts as an open after a launch or time in the background, not after an alert.
    @State private var openIsDue = true
    @State private var launched = false
    @Environment(\.scenePhase) private var scenePhase

    init() {
        #if DEBUG
        // Launched with -wipeKeychain: forget everything the Keychain keeps across deleting the
        // app (paired Macs, trial start, early-supporter check), for a true first run.
        if ProcessInfo.processInfo.arguments.contains("-wipeKeychain") {
            SecItemDelete([kSecClass: kSecClassGenericPassword] as CFDictionary)
        }
        #endif
        let client = RemoteClient()
        _client = State(initialValue: client)
        // Shortcuts run in the app when it's open: use its connection if it has one.
        MacLink.live = { [weak client] macID, messages, needsActions in
            client?.sendIfConnected(to: macID, messages, needsActions: needsActions) ?? false
        }
        MacLink.liveApps = { [weak client] macID in
            guard let client, client.phase == .connected(macID), client.apps.hasInstalled else { return nil }
            return client.apps.installed
        }
        let store = ProStore(hadPairedMacs: !client.pairedMacs.isEmpty)
        _store = State(initialValue: store)
        // The new Mac takes over the free plan's one place.
        client.onMacReplaced = { [weak store] in store?.freeMacID = $0 }
    }

    var body: some Scene {
        WindowGroup {
            RootView(client: client, idle: idle)
                .environment(store)
                .task {
                    #if DEBUG
                    // Test hook (simulator has no camera): pair from a URL given at launch, i.e.
                    // `SIMCTL_CHILD_COUCHREMOTE_DEBUG_PAIR_URL=… xcrun simctl launch …`.
                    // Goes through the same `handle(url:)` as the couchremote:// scheme.
                    if let string = ProcessInfo.processInfo.environment["COUCHREMOTE_DEBUG_PAIR_URL"],
                       let url = URL(string: string) {
                        client.handle(url: url, method: "debug")
                    }
                    #endif
                }
                .onChange(of: scenePhase, initial: true) { _, phase in
                    switch phase {
                    case .active:
                        idle.foregrounded()
                        client.start()
                        store.refresh()
                        if openIsDue {
                            openIsDue = false
                            // "free" can be a paying user until the App Store answers; ProLifecycle sets that one.
                            if store.access != .free { Analytics.plan = store.access.analyticsName }
                            AppUsage.opened(cold: !launched, pairedMacs: client.pairedMacs.count)
                            launched = true
                            Task { await AppUsage.snapshotIfNewDay(pairedMacs: client.pairedMacs.count) }
                        }
                    case .inactive:
                        // System alerts (including the Local Network permission prompt, which the
                        // first browse triggers) leave the app inactive, not backgrounded: keep
                        // discovery running so the prompt can appear and Macs show up behind it.
                        client.start()
                    case .background:
                        idle.backgrounded()
                        openIsDue = true
                        client.stop()
                        AppUsage.closed()
                    @unknown default:
                        break
                    }
                }
        }
    }
}
