import SwiftUI

@main
struct RemoteiPhoneApp: App {
    @State private var client: RemoteClient
    @State private var store: ProStore
    @State private var idle = IdleManager()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let client = RemoteClient()
        _client = State(initialValue: client)
        _store = State(initialValue: ProStore(hadPairedMacs: !client.pairedMacs.isEmpty))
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
                        client.handle(url: url)
                    }
                    #endif
                }
                .onChange(of: scenePhase, initial: true) { _, phase in
                    switch phase {
                    case .active:
                        idle.foregrounded()
                        client.start()
                        store.refresh()
                    case .inactive:
                        // System alerts (including the Local Network permission prompt, which the
                        // first browse triggers) leave the app inactive, not backgrounded: keep
                        // discovery running so the prompt can appear and Macs show up behind it.
                        client.start()
                    case .background:
                        idle.backgrounded()
                        client.stop()
                    @unknown default:
                        break
                    }
                }
        }
    }
}
