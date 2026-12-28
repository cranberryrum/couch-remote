import RemoteKit
import SwiftUI

/// Home screen. The Mac you'll most likely use sits on a glass display at the top; the rest are keys
/// on a tray under it. Nothing connects by itself: tap a Mac to open the remote out of it, pull the
/// remote down to put it back. Long press a Mac for more; swipe one on the tray left to forget it.
struct MyMacsView: View {
    let client: RemoteClient
    @Binding var night: Bool
    let home: HomePull

    @Environment(\.theme) private var theme
    @Environment(ProStore.self) private var store
    @Environment(\.presentPro) private var presentPro
    @State private var showScanner = false
    @State private var scannerStartsWithCode = false
    /// Free plan: asking whether the new Mac replaces this one, then the one being replaced.
    @State private var askingToReplace: PairedMac?
    @State private var replacing: UUID?
    #if DEBUG
    // Test hooks: COUCHREMOTE_DEBUG_OPEN_ABOUT=1 / COUCHREMOTE_DEBUG_OPEN_GET_MAC=1 opens the sheet at launch (simulator screenshots).
    @State private var showAbout = ProcessInfo.processInfo.environment["COUCHREMOTE_DEBUG_OPEN_ABOUT"] != nil
    @State private var showGetMac = ProcessInfo.processInfo.environment["COUCHREMOTE_DEBUG_OPEN_GET_MAC"] != nil
    #else
    @State private var showAbout = false
    @State private var showGetMac = false
    #endif
    @State private var renaming: PairedMac?
    @State private var renameText = ""
    @State private var forgetting: PairedMac?
    /// The row swiped open to show its Forget key (one at a time).
    @State private var openRow: UUID?
    /// A row is being swiped: its tap (which ends with the same touch) stands down.
    @State private var swiping = false
    /// The Mac-app update the user already waved away, so each version is mentioned once.
    @AppStorage("dismissedMacUpdate") private var dismissedMacUpdate = ""
    @AppStorage("dismissedLegacyMacNotice") private var dismissedLegacyMacNotice = false

    /// A paired Mac whose app is too old to announce its own updates: it needs one manual update.
    private var legacyMac: PairedMac? {
        dismissedLegacyMacNotice ? nil : client.pairedMacs.first { client.legacyMacIDs.contains($0.macID) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("My Macs")
                    .font(.largeTitle.bold())
                    .foregroundStyle(theme.foreground)
                Spacer()
                #if DEBUG
                Button {
                    presentPro(.debug)
                } label: {
                    Image(systemName: "ladybug")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(theme.secondary)
                        .frame(width: 40, height: 44)
                }
                .buttonStyle(IconButtonStyle())
                .accessibilityLabel("Debug")
                #endif
                Button {
                    showAbout = true
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(theme.foreground)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(IconButtonStyle())
                .accessibilityLabel("About the creator")
                Button {
                    if store.isUnlocked { night.toggle() } else { presentPro(.paywall(.locked(.nightMode))) }
                } label: {
                    Image(systemName: night ? "moon.fill" : "moon")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(theme.foreground)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(IconButtonStyle())
                .accessibilityLabel("Night mode")
            }

            HStack {
                ProStatusChip()
                Spacer(minLength: 0)
            }

            // A Mac too old to connect that also can't update itself gets one banner (below), not two.
            if let notice = client.notice, !(legacyMac != nil && client.tooOldMacID == legacyMac?.macID) {
                Banner(text: notice, symbol: "info.circle.fill") { client.notice = nil }
            }
            if let update = client.macUpdate, update.version != dismissedMacUpdate {
                Banner(
                    text: "Version \(update.version) of the Mac app is ready. On \(update.macName), click the menu-bar icon and choose “Update to \(update.version)…”.",
                    symbol: "arrow.down.circle.fill"
                ) { dismissedMacUpdate = update.version }
            }
            if let mac = legacyMac {
                Banner(
                    text: client.tooOldMacID == mac.macID
                        ? "The app on \(mac.displayName) is too old to control from this iPhone. Update it once: tap “Get the Mac app” below. After that it updates itself."
                        : "The app on \(mac.displayName) is an older version. Update it once and it will tell you about new versions from then on: tap “Get the Mac app” below.",
                    symbol: "arrow.down.circle.fill"
                ) { dismissedLegacyMacNotice = true }
            }
            if client.localNetworkDenied {
                Banner(text: "Local Network access is off. Enable it in Settings › Couch Remote to find your Macs.", symbol: "wifi.exclamationmark", action: nil)
            }

            if client.pairedMacs.isEmpty {
                // Nothing paired yet: the setup, with its own keys.
                SetupView(client: client, getMacApp: { showGetMac = true }, scan: {
                    scannerStartsWithCode = false
                    showScanner = true
                }, enterCode: {
                    scannerStartsWithCode = true
                    showScanner = true
                })
            } else {
                macList

                // The two ways to add a Mac, as keys on a tray like the remote's.
                KeyCluster {
                    HStack(spacing: KeyMetrics.gap) {
                        HomeKey(symbol: "qrcode.viewfinder", title: "Pair another Mac", pro: store.macToReplace(among: client.pairedMacs) != nil) {
                            if let old = store.macToReplace(among: client.pairedMacs) {
                                askingToReplace = old
                            } else {
                                scannerStartsWithCode = false
                                showScanner = true
                            }
                        }
                        HomeKey(symbol: "arrow.down.circle", title: "Get the Mac app") { showGetMac = true }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .readableColumn()
        .getMacAppSheet(isPresented: $showGetMac, theme: theme)
        .aboutSheet(isPresented: $showAbout, theme: theme)
        .replaceMacAlert($askingToReplace) { old in
            replacing = old.macID
            scannerStartsWithCode = false
            showScanner = true
        }
        .sheet(isPresented: $showScanner, onDismiss: { replacing = nil }) {
            PairingScannerView(client: client, startWithCode: scannerStartsWithCode, replacing: replacing) { code in
                guard let url = URL(string: code), PairingInvite(url: url) != nil else { return false }
                client.handle(url: url, method: "scanner", replacing: replacing)
                showScanner = false
                return true
            }
        }
        .alert("Rename Mac", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $renameText)
            Button("Save") {
                if let mac = renaming { client.rename(mac.macID, to: renameText) }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        } message: {
            Text("Leave empty to use the Mac's own name.")
        }
        .sheet(item: $forgetting) { mac in
            ForgetSheet(mac: mac) {
                withAnimation(Motion.standard) { client.forget(mac.macID) }
                forgetting = nil
            } cancel: {
                forgetting = nil
            }
            .environment(\.theme, theme)
        }
    }

    /// The Mac the remote is connected to (or getting back to), if any.
    private var sessionMac: PairedMac? {
        switch client.phase {
        case .connected(let id), .reconnecting(let id): client.mac(id)
        case .idle, .connecting: nil
        }
    }

    /// The Mac on the display: the live one, the one connecting, else the first that can connect.
    private var featured: PairedMac? {
        if let mac = sessionMac { return mac }
        if case .connecting(let id) = client.phase, let mac = client.mac(id) { return mac }
        let macs = client.pairedMacs
        return macs.first { client.isOnline($0.macID) && !store.isLocked($0.macID, among: macs) }
            ?? macs.first { client.isOnline($0.macID) }
            ?? macs.first
    }

    private var macList: some View {
        let featured = featured
        let others = client.pairedMacs.filter { $0.macID != featured?.macID }
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let mac = featured {
                    Shelf(title: "Your Mac", innerRadius: Radius.card) {
                        StatusTag(text: status(for: mac), color: statusColor(for: mac), blinking: isComingUp(mac))
                    } content: {
                        display(mac)
                    }
                        .contextMenu {
                            menu(for: mac)
                        } preview: {
                            MacPreviewCard(mac: mac, status: status(for: mac), online: client.isOnline(mac.macID))
                                .environment(\.theme, theme)
                        }
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { home.rowFrames[mac.macID] = $0 }
                        .id(mac.macID)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }

                if !others.isEmpty {
                    // The rest, as keys on one titled tray.
                    Shelf(title: "Other Macs", innerRadius: KeyMetrics.keyRadius, inset: KeyMetrics.gap) {
                        Text("\(others.count)")
                            .font(Faces.label(10.5))
                            .tracking(1)
                            .foregroundStyle(theme.secondary)
                    } content: {
                        VStack(spacing: KeyMetrics.gap) {
                            ForEach(others) { mac in
                                SwipeToForget(
                                    isOpen: Binding(get: { openRow == mac.macID }, set: { openRow = $0 ? mac.macID : (openRow == mac.macID ? nil : openRow) }),
                                    onSwiping: { swiping = $0 },
                                    onForget: { forgetting = mac }
                                ) {
                                    row(mac)
                                }
                                .contextMenu {
                                    menu(for: mac)
                                } preview: {
                                    MacPreviewCard(mac: mac, status: status(for: mac), online: client.isOnline(mac.macID))
                                        .environment(\.theme, theme)
                                }
                                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { home.rowFrames[mac.macID] = $0 }
                                .transition(.asymmetric(insertion: .opacity, removal: .opacity.combined(with: .scale(scale: 0.94))))
                            }
                        }
                    }
                    .padding(.top, 14)
                }
            }
            .padding(.vertical, 4)
            .animation(Motion.standard, value: featured?.macID)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDisabled(openRow != nil)
        .scrollClipDisabled()
    }

    private func display(_ mac: PairedMac) -> some View {
        let locked = store.isLocked(mac.macID, among: client.pairedMacs)
        let live = sessionMac?.macID == mac.macID
        let online = client.isOnline(mac.macID)
        let busy: Bool = { if case .connecting = client.phase { return true } else { return false } }()
        return MacDisplay(
            mac: mac,
            status: status(for: mac),
            online: online,
            live: live,
            connecting: client.phase == .connecting(mac.macID),
            locked: locked
        ) {
            tap(mac, locked: locked, live: live)
        }
        .disabled(!locked && !live && (!online || busy))
    }

    private func tap(_ mac: PairedMac, locked: Bool, live: Bool) {
        if locked {
            presentPro(.paywall(.locked(.macs)))
        } else if live {
            home.present(from: mac.macID)
        } else {
            connect(mac)
        }
    }

    @ViewBuilder
    private func menu(for mac: PairedMac) -> some View {
        let live = sessionMac?.macID == mac.macID
        let locked = store.isLocked(mac.macID, among: client.pairedMacs)
        if live {
            Button("Open the remote", systemImage: "arrow.up.left.and.arrow.down.right") { home.present(from: mac.macID) }
        } else if client.isOnline(mac.macID), !locked {
            Button("Connect", systemImage: "dot.radiowaves.left.and.right") { connect(mac) }
        }
        if locked {
            Button("Make this my free Mac", systemImage: "star") {
                store.freeMacID = mac.macID
                Analytics.capture(.freeMacChosen, ["from": "my_macs"])
            }
        }
        Button("Rename", systemImage: "pencil") {
            renameText = mac.customName ?? ""
            renaming = mac
        }
        Divider()
        Button("Forget this Mac", systemImage: "trash", role: .destructive) { forgetting = mac }
    }

    /// Connecting, or getting back after a drop.
    private func isComingUp(_ mac: PairedMac) -> Bool {
        client.phase == .connecting(mac.macID) || client.phase == .reconnecting(mac.macID)
    }

    private func statusColor(for mac: PairedMac) -> Color {
        if isComingUp(mac) { return theme.pending }
        if sessionMac?.macID == mac.macID || client.isOnline(mac.macID) { return theme.good }
        return theme.secondary.opacity(0.5)
    }

    private func status(for mac: PairedMac) -> String {
        switch client.phase {
        case .connected(mac.macID): "CONNECTED"
        case .reconnecting(mac.macID): "RECONNECTING…"
        case .connecting(mac.macID): "CONNECTING…"
        default: client.isOnline(mac.macID) ? "ONLINE" : "OFFLINE"
        }
    }

    private func connect(_ mac: PairedMac) {
        home.originID = mac.macID
        client.connect(mac.macID)
    }

    /// A Mac is one big key: press anywhere on it to connect.
    private func row(_ mac: PairedMac) -> some View {
        let online = client.isOnline(mac.macID)
        let connecting = client.phase == .connecting(mac.macID)
        let busy: Bool = { if case .connecting = client.phase { return true } else { return false } }()
        let locked = store.isLocked(mac.macID, among: client.pairedMacs)
        let live = sessionMac?.macID == mac.macID
        let status = status(for: mac)

        return Button {
            guard !swiping else { return }
            if openRow != nil { openRow = nil; return }
            tap(mac, locked: locked, live: live)
        } label: {
            HStack(spacing: 12) {
                LED(color: online ? theme.good : theme.secondary.opacity(0.5), blinking: connecting)
                    .padding(.leading, 16)
                VStack(alignment: .leading, spacing: 4) {
                    Text(mac.displayName)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(theme.foreground)
                        .lineLimit(1)
                    TextMorph(status)
                        .font(Faces.label(10))
                        .tracking(0.6)
                        .foregroundStyle(theme.secondary)
                }
                .opacity(locked ? 0.5 : 1)
                Spacer(minLength: 8)
                Group {
                    if locked {
                        HStack(spacing: 4) {
                            Image(systemName: "lock.fill").font(.system(size: 9, weight: .bold))
                            Text("PRO").font(Faces.label(10)).tracking(0.6)
                        }
                        .foregroundStyle(theme.chipText)
                        .padding(.horizontal, 9)
                        .frame(height: 24)
                        .background(theme.chip, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    } else if connecting {
                        ProgressView().tint(theme.foreground)
                    } else if live {
                        HStack(spacing: 5) {
                            Text("OPEN").font(Faces.label(10.5)).tracking(0.6)
                            Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .bold))
                        }
                        .foregroundStyle(theme.accent)
                    } else if online {
                        HStack(spacing: 5) {
                            Text("CONNECT").font(Faces.label(10.5)).tracking(0.6)
                            Image(systemName: "arrow.right").font(.system(size: 11, weight: .bold))
                        }
                        .foregroundStyle(theme.accent)
                    }
                }
                .padding(.trailing, 16)
            }
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        }
        .buttonStyle(TapStyle(radius: KeyMetrics.keyRadius, outlined: false))
        .disabled(!locked && !live && (!online || busy))
        .accessibilityLabel("\(mac.displayName), \(status.lowercased())")
    }
}

extension View {
    /// Free plan, one Mac already paired: swap it for the new one, or keep both with Pro.
    func replaceMacAlert(_ old: Binding<PairedMac?>, replace: @escaping (PairedMac) -> Void) -> some View {
        modifier(ReplaceMacAlert(old: old, replace: replace))
    }
}

private struct ReplaceMacAlert: ViewModifier {
    @Binding var old: PairedMac?
    let replace: (PairedMac) -> Void
    @Environment(\.presentPro) private var presentPro

    func body(content: Content) -> some View {
        content.alert("Got a new Mac?", isPresented: Binding(get: { old != nil }, set: { if !$0 { old = nil } }), presenting: old) { mac in
            Button("Replace \(mac.displayName)") { replace(mac) }
            Button("Keep both with Pro") { presentPro(.paywall(.locked(.macs))) }
            Button("Cancel", role: .cancel) {}
        } message: { mac in
            Text("The free version works with one Mac. \(mac.displayName) stays until the new one is paired.")
        }
    }
}

struct Banner: View {
    let text: String
    let symbol: String
    let action: (() -> Void)?

    @Environment(\.theme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(theme.night ? theme.glassText : theme.accent)
            Text(text)
                .font(.footnote)
                .foregroundStyle(theme.glassText)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let action {
                Button(action: action) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(theme.glassDim)
                }
                .accessibilityLabel("Dismiss")
            }
        }
        .padding(12)
        .background(theme.glass, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

