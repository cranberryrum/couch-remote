import RemoteKit
import SwiftUI

/// Test builds only (Xcode and TestFlight): flip the trial and plan state and open every Pro
/// screen, so each state can be checked without waiting a week or spending money.
struct DebugPanel: View {
    let client: RemoteClient?

    var body: some View {
        // The presenter wraps the content so the buttons inside open screens on top of this sheet.
        DebugContent(client: client)
            .proPresenter(client: client)
    }
}

private struct DebugContent: View {
    let client: RemoteClient?

    @Environment(ProStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Environment(\.presentPro) private var presentPro
    @AppStorage(ProFlags.trialEndedShown) private var trialEndedShown = false
    @AppStorage(ProFlags.earlySupporterThanked) private var earlySupporterThanked = false
    @AppStorage("nightMode") private var night = false

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section("Right now") {
                    row("Access", accessText)
                    row("Trial started", store.trialStartedAt?.formatted(date: .abbreviated, time: .shortened) ?? "Not yet")
                    row("Store purchases", store.purchased.isEmpty ? "None" : store.purchased.map(\.title).sorted().joined(separator: ", "))
                    row("Early supporter flag", store.isEarlySupporter ? "Yes" : "No")
                    row("Original build", store.originalBuild ?? "Unknown")
                    row("Store environment", store.storeEnvironment ?? "Unknown")
                    row("Prices loaded", store.products.isEmpty ? (store.productsFailed ? "Failed" : "Loading") : "\(store.products.count) of 3")
                }

                Section {
                    ForEach(ProStore.DebugTrial.allCases) { state in
                        Button(state.rawValue) {
                            store.debugSetTrial(state)
                            if state != .expired { trialEndedShown = false }
                        }
                    }
                } header: {
                    Text("Trial")
                } footer: {
                    Text("Moves the real trial start date. \"Expired\" shows the trial-ended paywall the next time you're on My Macs.")
                }

                Section {
                    Picker("Pretend to own", selection: $store.debugOwned) {
                        Text("Nothing (use App Store)").tag(ProSource?.none)
                        ForEach(ProSource.allCases) { Text($0.title).tag(ProSource?.some($0)) }
                    }
                    Toggle("Early supporter flag", isOn: Binding(
                        get: { store.isEarlySupporter },
                        set: { store.debugSetEarlySupporter($0) }
                    ))
                } header: {
                    Text("Plan")
                } footer: {
                    Text("Real test purchases go through the StoreKit configuration when you run from Xcode. \"Pretend to own\" overrides everything.")
                }

                Section("Screens") {
                    Button("Paywall") { presentPro(.paywall(.browse)) }
                    Button("Paywall: tapped a locked feature") { presentPro(.paywall(.locked(.sleepTimer))) }
                    Button("Paywall: trial ended") { presentPro(.paywall(.trialEnded)) }
                    Button("Trial started") { presentPro(.trialStarted) }
                    Button("Bought Pro") { presentPro(.purchased) }
                    Button("Early supporter thank-you") { presentPro(.earlySupporter) }
                    Button("Pick your free Mac") { presentPro(.chooseFreeMac(macsForPicker)) }
                    Button("Remote screen (no Mac needed)") { presentPro(.remotePreview) }
                    Button("Controls sheet (as on the remote)") { presentPro(.controlsPreview) }
                }

                #if DEBUG
                Section {
                    Button("Add 3 sample Macs") { client?.debugAddSampleMacs() }
                    Button("Setup: no Mac on the Wi-Fi") { client?.debugNearby = [] }
                    Button("Setup: Mac found, Accessibility off") { client?.debugNearby = [.init(id: UUID(), name: "Aditya’s MacBook Air", accessibility: false, showingCode: false)] }
                    Button("Setup: Mac ready to pair") { client?.debugNearby = [.init(id: UUID(), name: "Aditya’s MacBook Air", accessibility: true, showingCode: false)] }
                    Button("Setup: what's really on the Wi-Fi") { client?.debugNearby = nil }
                } footer: {
                    Text("Made-up Macs that show as offline, for reviewing My Macs and the free plan's one-Mac limit. Swipe to forget them. The Setup rows fake an unpaired Mac on the Wi-Fi (seen with no Macs paired).")
                }
                #endif

                Section("Reset") {
                    Button("Show the one-time screens again") {
                        trialEndedShown = false
                        earlySupporterThanked = false
                    }
                    Button("Forget the chosen free Mac") { store.freeMacID = nil }
                    Button("Fresh install (no trial, no overrides)", role: .destructive) {
                        store.debugOwned = nil
                        store.debugSetEarlySupporter(false)
                        store.debugSetTrial(.notStarted)
                        store.freeMacID = nil
                        trialEndedShown = false
                        earlySupporterThanked = false
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(theme.sheetBackground)
            .navigationTitle("Debug")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(theme.pro)
    }

    /// Real paired Macs when there are at least two, otherwise made-up ones.
    private var macsForPicker: [PairedMac] {
        if let macs = client?.pairedMacs, macs.count > 1 { return macs }
        return ["Living room Mac mini", "MacBook Pro", "Studio iMac"].map {
            PairedMac(macID: UUID(), macName: $0, pairingID: UUID(), key: Data())
        }
    }

    private var accessText: String {
        switch store.access {
        case .trialNotStarted: "Trial not started"
        case .trial: "Trial, \(store.trialDaysLeft ?? 0) days left"
        case .free: "Free"
        case .pro(let source): "Pro (\(source.title))"
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        LabeledContent(title) {
            Text(value).foregroundStyle(theme.secondary)
        }
    }
}

/// One-time screens, remembered per install.
enum ProFlags {
    static let trialEndedShown = "pro.trialEndedShown"
    static let earlySupporterThanked = "pro.earlySupporterThanked"
}
