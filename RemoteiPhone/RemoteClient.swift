import Network
import Observation
import OSLog
import RemoteKit
import UIKit

/// Keeps the list of paired Macs, watches Bonjour to see which are online, and runs at most one
/// connection at a time. **Connecting is always manual**: nothing connects on launch or on
/// discovery. The only automatic connects are *resuming* the Mac you were already using
/// (after a Wi-Fi blip, or returning from the background) and connecting right after you pair.
@Observable
final class RemoteClient {
    enum Phase: Equatable {
        case idle                // showing "My Macs"
        case connecting(UUID)    // you asked to connect; waiting for TLS + welcome
        case connected(UUID)
        case reconnecting(UUID)  // the link dropped; retrying the same Mac for a short window
    }

    private(set) var phase: Phase = .idle
    private(set) var pairedMacs: [PairedMac]
    private(set) var onlineMacIDs: Set<UUID> = []
    /// Online Macs running an app from before it could announce its own updates (0.3.2 or older).
    private(set) var legacyMacIDs: Set<UUID> = []
    /// The Mac whose app was too old to connect to, while `notice` says so.
    private(set) var tooOldMacID: UUID?
    private(set) var rttMs: Double?
    private(set) var macStatus: MacStatus?
    private(set) var localNetworkDenied = false
    /// Macs running Couch Remote on this network that this iPhone isn't paired with yet, so the
    /// setup screen can show how far along each one is.
    var nearbyMacs: [NearbyMac] {
        #if DEBUG
        if let debugNearby { return debugNearby }
        #endif
        return discoveredMacs
    }
    private var discoveredMacs: [NearbyMac] = []
    #if DEBUG
    /// Debug panel / COUCHREMOTE_DEBUG_NEARBY (none, found, ready, code): stands in for what's on the
    /// Wi-Fi, to review the setup screen. nil = what's really there.
    var debugNearby: [NearbyMac]? = {
        let mac = { (access: Bool, code: Bool) in [NearbyMac(id: UUID(), name: "Aditya’s MacBook Air", accessibility: access, showingCode: code)] }
        switch ProcessInfo.processInfo.environment["COUCHREMOTE_DEBUG_NEARBY"] {
        case "none": return []
        case "found": return mac(false, false)
        case "ready": return mac(true, false)
        case "code": return mac(true, true)
        default: return nil
        }
    }()
    #endif
    /// A newer Mac app the Mac told us about (it checks; the phone never does). Kept after the
    /// link ends so My Macs can mention it.
    private(set) var macUpdate: (macName: String, version: String)?
    /// How big the Mac's pointer is while connected, in tenths (`Message.pointerSizeRange`).
    /// Kept on the phone and sent to each Mac as it connects.
    private(set) var pointerSize: UInt8 = RemoteClient.savedPointerSize
    /// The Mac's sound outputs, current first. Empty until the Mac sends them, and on Macs too old
    /// to (see `macHasActions`).
    private(set) var soundOutputs: [SoundOutput] = []
    /// One-line message for the My Macs screen (why we ended up there, what to do).
    var notice: String? {
        didSet { if notice == nil { tooOldMacID = nil } }
    }

    /// The connected Mac says its Accessibility permission is off: it ignores every click and key.
    var macIgnoresInput: Bool { isConnected && macStatus?.accessibility == false }

    var isReconnecting: Bool {
        if case .reconnecting = phase { return true }
        return false
    }

    /// Not when the link has dropped, or has gone quiet and may be about to: then keys say so.
    var isAnswering: Bool { !isReconnecting && !isStalled }

    var isConnected: Bool {
        if case .connected = phase { return true }
        return false
    }

    /// The Mac this phase is about, if any.
    var activeMac: PairedMac? {
        switch phase {
        case .idle: nil
        case .connecting(let id), .connected(let id), .reconnecting(let id): mac(id)
        }
    }

    func mac(_ id: UUID) -> PairedMac? { pairedMacs.first { $0.macID == id } }

    /// The connected Mac understands `system`, `openURL` and `clipboard` (Mac 0.4.0 and later).
    /// Hide those controls otherwise: an older Mac would ignore them without a word.
    var macHasActions: Bool {
        #if DEBUG
        if let debugMacActions { return debugMacActions }
        #endif
        return isConnected && Message.peerHasMacActions(macProtocolVersion)
    }

    #if DEBUG
    /// COUCHREMOTE_DEBUG_POWER (new, old): the Power page as with a new or an older Mac (e.g. in the
    /// debug panel's remote preview).
    @ObservationIgnored private let debugMacActions: Bool? = switch ProcessInfo.processInfo.environment["COUCHREMOTE_DEBUG_POWER"] {
    case "new": true
    case "old": false
    default: nil
    }
    #endif
    /// Where a Mac (paired or not) was last seen on Bonjour.
    func endpoint(for id: UUID) -> NWEndpoint? { endpoints[id] }
    func isOnline(_ id: UUID) -> Bool { onlineMacIDs.contains(id) }

    /// Seconds left on the Mac's sleep timer, counting down locally between the Mac's updates.
    func sleepTimerRemaining(at date: Date) -> Int? {
        guard let base = macStatus?.sleepTimerRemaining, let received = macStatusReceivedAt else { return nil }
        return max(0, base - Int(date.timeIntervalSince(received)))
    }

    let deviceID: UUID
    /// The connected Mac's apps, for the app launcher.
    let apps = MacAppsModel()

    @ObservationIgnored private let secrets: SecretStore
    @ObservationIgnored private var macStatusReceivedAt: Date?
    @ObservationIgnored private var endpoints: [UUID: NWEndpoint] = [:]
    @ObservationIgnored private var browser: NWBrowser?
    @ObservationIgnored private var browseRetry: Task<Void, Never>?
    @ObservationIgnored private var connection: NWConnection?
    @ObservationIgnored private var decoder = FrameDecoder(maxPayloadLength: Frame.maxPayloadLengthFromMac)
    @ObservationIgnored private var attemptTask: Task<Void, Never>?
    @ObservationIgnored private var attemptTimeout: Task<Void, Never>?
    @ObservationIgnored private var pingTask: Task<Void, Never>?
    @ObservationIgnored private var retryDeadline: Date?
    @ObservationIgnored private var resumeTarget: UUID?
    /// A pairing being tried out: listed in memory so connecting works, but saved only once the
    /// Mac welcomes this phone. `previous` is what it replaced (re-pairing a Mac already listed),
    /// put back if the attempt fails, so an old or expired QR code can't break a working pairing.
    /// `replacing` is the Mac to forget once this one works (the free plan's one Mac, swapped).
    @ObservationIgnored private var pendingPairing: (macID: UUID, previous: PairedMac?, replacing: UUID?)?
    /// A pairing that replaced another Mac worked: this is the new one.
    @ObservationIgnored var onMacReplaced: (UUID) -> Void = { _ in }
    @ObservationIgnored private var lastPong: UInt64 = 0
    /// When the oldest ping the Mac hasn't answered went out, and the newest one.
    @ObservationIgnored private var unansweredPing: UInt64?
    @ObservationIgnored private var lastPing: UInt64 = 0
    /// A drag is under way.
    @ObservationIgnored private var isHoldingButton = false
    /// What's used while connected, for the usage events. Lives through short drops.
    @ObservationIgnored private(set) var usage: UsageSession?
    /// How this connection was asked for (tap, link, pair, resume), how the pairing came in, and when.
    @ObservationIgnored private var connectingFrom = "tap"
    @ObservationIgnored private var pairingMethod: String?
    @ObservationIgnored private var connectingSince = ContinuousClock.now
    /// The protocol version in the Mac's last `welcome`: which side needs updating, and which
    /// features the connected Mac has.
    private var macProtocolVersion: UInt8?
    @ObservationIgnored private let log = Logger(subsystem: "com.adityakolte.couchremote.ios", category: "client")

    private static let deviceIDAccount = SharedPairings.deviceIDAccount
    private static let macsAccount = SharedPairings.macsAccount
    private static let pongTimeout: UInt64 = 4_000_000_000
    /// A ping unanswered for this long: the Wi-Fi is stuck, and what's sent now would land late.
    private static let stallTimeout: UInt64 = 1_500_000_000

    private static func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }

    init(secrets: SecretStore = SharedPairings.store) {
        // Builds before the extensions kept these in the app's own Keychain group; move them to
        // the group the extensions can read.
        if let shared = secrets as? KeychainSecretStore {
            shared.adoptFromOtherGroups(Self.deviceIDAccount)
            shared.adoptFromOtherGroups(Self.macsAccount)
        }
        self.secrets = secrets
        if let data = secrets.read(Self.deviceIDAccount),
           let string = String(data: data, encoding: .utf8),
           let id = UUID(uuidString: string) {
            deviceID = id
        } else {
            let id = UUID()
            try? secrets.write(Data(id.uuidString.utf8), account: Self.deviceIDAccount)
            deviceID = id
        }
        pairedMacs = secrets.read(Self.macsAccount)
            .flatMap { try? JSONDecoder().decode([PairedMac].self, from: $0) } ?? []
        apps.send = { [weak self] message in self?.send(message) }
    }

    // MARK: App lifecycle

    /// Foreground: watch Bonjour, and resume the Mac we were using when we left (if any).
    func start() {
        startBrowsing()
        if let id = resumeTarget {
            resumeTarget = nil
            begin(id, window: Tuning.reconnectWindow, resuming: true, from: "resume")
        }
    }

    /// Background: drop the link (so the Mac releases its keep-awake hold) but remember the Mac.
    func stop() {
        endUsage("background")
        switch phase {
        case .idle:
            resumeTarget = nil
        case .connecting(let id), .connected(let id), .reconnecting(let id):
            resumeTarget = id
        }
        dropConnection()
        retryDeadline = nil
        phase = resumeTarget.map { .reconnecting($0) } ?? .idle
        stopBrowsing()
    }

    // MARK: Actions

    /// Manual connect: one attempt, no retries. Failure returns to My Macs with a notice.
    func connect(_ id: UUID) {
        begin(id, window: 0, resuming: false, from: "tap")
    }

    /// From a widget or link, likely right after launch: the Mac may not be on Bonjour yet, so
    /// keep looking for a few seconds before giving up.
    func connectFromLink(_ id: UUID) {
        begin(id, window: Tuning.linkConnectWindow, resuming: false, from: "link")
    }

    /// Manual disconnect: back to My Macs, and stay there.
    func disconnect() {
        endUsage("disconnected")
        abandonPendingPairing()
        dropConnection()
        retryDeadline = nil
        resumeTarget = nil
        phase = .idle
    }

    /// `method`: how the pairing link got here (scanner, camera_app), for the usage events.
    func handle(url: URL, method: String, replacing: UUID? = nil) {
        guard let invite = PairingInvite(url: url) else {
            notice = "That link isn't a Couch Remote pairing code."
            return
        }
        pair(invite, method: method, replacing: replacing)
    }

    /// Connects with the new pairing; it is saved only once the Mac has verified this phone's
    /// first `hello` (see `pendingPairing`). The invite expires after 5 minutes.
    /// The Mac in `replacing` is forgotten then too; if pairing fails, it stays.
    func pair(_ invite: PairingInvite, method: String, replacing: UUID? = nil) {
        abandonPendingPairing()
        pairingMethod = method
        Analytics.capture(.pairingStarted, ["method": method])
        var mac = PairedMac(invite: invite)
        let previous = self.mac(invite.macID)
        if let previous {
            mac.customName = previous.customName
            pairedMacs.removeAll { $0.macID == invite.macID }
        }
        pairedMacs.append(mac)
        pendingPairing = (invite.macID, previous, replacing == invite.macID ? nil : replacing)
        begin(invite.macID, window: Tuning.pairConnectWindow, resuming: false, from: "pair")
    }

    func forget(_ id: UUID) {
        if activeMac?.macID == id { disconnect() }
        if pendingPairing?.macID == id { pendingPairing = nil }
        pairedMacs.removeAll { $0.macID == id }
        persist()
        Analytics.capture(.macForgotten, ["paired_macs": pairedMacs.count])
    }

    /// The list as it should be saved: a pairing still being tried stands in for what it replaced.
    private var confirmedMacs: [PairedMac] {
        guard let pending = pendingPairing else { return pairedMacs }
        return pairedMacs.compactMap { $0.macID == pending.macID ? pending.previous : $0 }
    }

    /// The new pairing never got a welcome: drop it and put back what it replaced.
    private func abandonPendingPairing() {
        guard pendingPairing != nil else { return }
        pairedMacs = confirmedMacs
        pendingPairing = nil
    }

    #if DEBUG
    /// Debug panel: made-up paired Macs, to review the My Macs list and the free plan's locks
    /// without real Macs. They show as offline; forget them like any other Mac.
    func debugAddSampleMacs() {
        for name in ["Living room Mac mini", "MacBook Pro", "Studio iMac"] {
            pairedMacs.append(PairedMac(macID: UUID(), macName: name, pairingID: UUID(), key: Data(count: 32)))
        }
        persist()
    }
    #endif

    func rename(_ id: UUID, to name: String) {
        guard let index = pairedMacs.firstIndex(where: { $0.macID == id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        pairedMacs[index].customName = trimmed.isEmpty ? nil : trimmed
        persist()
        Analytics.capture(.macRenamed)
    }

    func setSleepTimer(minutes: Int) {
        send(.sleepTimer(minutes: UInt16(clamping: minutes)))
        Analytics.capture(.sleepTimerSet, ["minutes": minutes])
    }

    func cancelSleepTimer() {
        send(.sleepTimer(minutes: 0))
        Analytics.capture(.sleepTimerCancelled)
    }

    /// Puts `text` on the Mac's clipboard (in parts if long). False when it's over
    /// `Message.maxClipboardBytes`; nothing is sent then.
    func setPointerSize(_ tenths: UInt8) {
        let range = Message.pointerSizeRange
        pointerSize = min(max(tenths, range.lowerBound), range.upperBound)
        UserDefaults.standard.set(Int(pointerSize), forKey: Self.pointerSizeKey)
        if macHasActions { send(.pointer(.size(tenths: pointerSize))) }
    }

    /// Asks the Mac for its sound outputs; it keeps the list up to date while connected.
    func refreshSoundOutputs() {
        if macHasActions { send(.sound(.list)) }
    }

    /// Plays the Mac's sound through `output`. Shown as chosen at once; the Mac's answer confirms it.
    func selectSoundOutput(_ output: SoundOutput) {
        guard macHasActions else { return }
        soundOutputs = soundOutputs.map { SoundOutput(id: $0.id, name: $0.name, kind: $0.kind, isCurrent: $0.id == output.id) }
        send(.sound(.select(id: output.id)))
        // The kind only: names often carry the owner's ("…'s AirPods").
        Analytics.capture(.soundOutputSelected, ["kind": String(describing: output.kind)])
    }

    /// Blows the Mac's pointer up for a moment, so you can spot it.
    func findPointer() {
        guard macHasActions else { return }
        send(.pointer(.find))
        usage?.used("find_pointer", .menu)
    }

    private static let pointerSizeKey = "macPointerSizeTenths"
    private static var savedPointerSize: UInt8 {
        let saved = UserDefaults.standard.integer(forKey: pointerSizeKey)
        let range = Message.pointerSizeRange
        return Message.pointerSizeRange.contains(UInt8(clamping: saved)) ? UInt8(clamping: saved) : range.lowerBound
    }

    @discardableResult
    func sendToMacClipboard(_ text: String) -> Bool {
        guard let messages = Message.clipboardMessages(for: text, transferID: .random(in: .min ... .max)) else { return false }
        for message in messages { send(message) }
        return true
    }

    /// For `MacLink`: sends through this connection when it's to `macID`, so a control or shortcut
    /// used while the app is connected doesn't take the Mac's one connection away from it.
    func sendIfConnected(to macID: UUID, _ messages: [Message], needsActions: Bool) -> Bool {
        guard phase == .connected(macID), !isStalled, !needsActions || Message.peerHasMacActions(macProtocolVersion) else { return false }
        // A link of its own finds out the same and says so.
        guard !macIgnoresInput || !messages.contains(where: \.needsAccessibility) else { return false }
        for message in messages { send(message) }
        return true
    }

    /// The Mac's app knows this key. An older one would ignore it without a word.
    func macKnows(_ key: KeyCode) -> Bool { (macProtocolVersion ?? 0) >= key.minimumPeerVersion }

    /// The Mac has gone quiet, though the link is still up.
    private var isStalled: Bool {
        guard isConnected, let unansweredPing else { return false }
        return Self.now() - unansweredPing > Self.stallTimeout
    }

    /// Worse late than never: a click or a key seconds after it was meant hits whatever is there by then.
    /// Moves during a drag do go: without them, letting go would drop the thing where the stall began.
    private func isDroppedInStall(_ message: Message) -> Bool {
        switch message {
        case .move: !isHoldingButton
        case .click, .button(_, .down), .media, .key, .system, .appAction: true
        case .scroll(_, _, let phase): phase != .ended && phase != .momentumEnded
        default: false
        }
    }

    /// `evenIfLate`: for typing, which checks `isAnswering` itself, once for each whole edit.
    func send(_ message: Message, evenIfLate: Bool = false) {
        guard isConnected, let connection else { return }
        if !evenIfLate, isStalled, isDroppedInStall(message) { return }
        usage?.sent(message)
        if case .button(_, let state) = message { isHoldingButton = state == .down }
        let message = message.adapted(toPeerVersion: macProtocolVersion)
        switch message {
        case .click, .button(_, .down):
            // A click can move the Mac's caret, so the typing strip's copy of the text is stale.
            NotificationCenter.default.post(name: .remoteClickSent, object: self)
        default:
            break
        }
        connection.send(content: Data(Frame.encode(message)), completion: .contentProcessed { _ in })
    }

    private func persist() {
        do {
            try secrets.write(try JSONEncoder().encode(confirmedMacs), account: Self.macsAccount)
        } catch {
            log.error("Could not store paired Macs: \(String(describing: error))")
            notice = "Couldn't save to the Keychain."
        }
    }

    // MARK: Discovery

    private func startBrowsing() {
        guard browser == nil else { return }
        let browser = NWBrowser(
            for: .bonjourWithTXTRecord(type: Service.type, domain: nil),
            using: Service.makeBrowseParameters()
        )
        // All Network callbacks are delivered on the main queue (`start(queue: .main)`).
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            MainActor.assumeIsolated { self?.browseResultsChanged(results) }
        }
        browser.stateUpdateHandler = { [weak self, weak browser] state in
            MainActor.assumeIsolated {
                guard let self, let browser, browser === self.browser else { return }
                self.browserStateChanged(state)
            }
        }
        self.browser = browser
        browser.start(queue: .main)
    }

    private func stopBrowsing() {
        browseRetry?.cancel()
        browseRetry = nil
        browser?.cancel()
        browser = nil
        endpoints = [:]
        onlineMacIDs = []
        legacyMacIDs = []
        discoveredMacs = []
    }

    private func restartBrowsing() {
        stopBrowsing()
        browseRetry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.startBrowsing()
        }
    }

    private func browserStateChanged(_ state: NWBrowser.State) {
        switch state {
        case .ready:
            localNetworkDenied = false
        case .waiting(let error), .failed(let error):
            // kDNSServiceErr_PolicyDenied: what Network reports when Local Network access is refused.
            if case .dns(let code) = error, code == -65570 {
                localNetworkDenied = true
                Analytics.captureOncePerLaunch(.localNetworkDenied, ["has_paired_mac": !pairedMacs.isEmpty])
            } else {
                log.error("Browser: \(error.localizedDescription)")
            }
            // A failed browser never recovers by itself; a waiting one does.
            if case .failed = state { restartBrowsing() }
        default:
            break
        }
    }

    private func browseResultsChanged(_ results: Set<NWBrowser.Result>) {
        // A Mac is identified by the macID in its TXT record, never by name. The same Mac can
        // appear once per interface (Wi-Fi, peer-to-peer); keep one, preferring Wi-Fi/Ethernet.
        var best: [UUID: (endpoint: NWEndpoint, rank: Int)] = [:]
        var legacy: Set<UUID> = []
        var nearby: [UUID: NearbyMac] = [:]
        let paired = Set(pairedMacs.map(\.macID))
        for result in results {
            guard case .bonjour(let record) = result.metadata,
                  let idString = record[Service.txtMacID],
                  let id = UUID(uuidString: idString)
            else { continue }
            if record[Service.txtAppVersion] == nil { legacy.insert(id) }
            if !paired.contains(id), case .service(let name, _, _, _) = result.endpoint {
                nearby[id] = NearbyMac(
                    id: id,
                    name: name,
                    accessibility: record[Service.txtAccessibility].map { $0 == "1" },
                    showingCode: record[Service.txtPairing] == "1",
                    supportsCode: record[Service.txtCodePairing] == "1"
                )
            }
            let rank = result.interfaces.contains { $0.type == .wifi || $0.type == .wiredEthernet } ? 0 : 1
            if let existing = best[id], existing.rank <= rank { continue }
            best[id] = (result.endpoint, rank)
        }
        endpoints = best.mapValues(\.endpoint)
        onlineMacIDs = Set(best.keys)
        legacyMacIDs = legacy
        discoveredMacs = nearby.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    // MARK: Connecting

    private func targetIsActive(_ id: UUID) -> Bool {
        switch phase {
        case .connecting(let active), .reconnecting(let active): active == id
        case .idle, .connected: false
        }
    }

    /// `window` > 0 keeps retrying until the deadline (resume, or just-paired); 0 = one try.
    private func begin(_ id: UUID, window: TimeInterval, resuming: Bool, from source: String) {
        // Switching to another Mac gives up on a pairing still being tried.
        if let pending = pendingPairing, pending.macID != id { abandonPendingPairing() }
        guard mac(id) != nil else { return }
        endUsage("switched_mac")
        connectingFrom = source
        connectingSince = .now
        dropConnection()
        notice = nil
        resumeTarget = nil
        macProtocolVersion = nil
        retryDeadline = window > 0 ? Date().addingTimeInterval(window) : nil
        phase = resuming ? .reconnecting(id) : .connecting(id)
        attempt(id)
    }

    private func scheduleAttempt(_ id: UUID, after delay: Duration) {
        attemptTask?.cancel()
        attemptTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.attempt(id)
        }
    }

    private func attempt(_ id: UUID) {
        guard targetIsActive(id), connection == nil, let mac = mac(id) else { return }

        guard let endpoint = endpoints[id] else {
            // Not seen on Bonjour (yet). Keep waiting if we're inside a retry window.
            if let deadline = retryDeadline, Date() < deadline {
                scheduleAttempt(id, after: .milliseconds(500))
            } else if case .reconnecting = phase {
                fail("Lost connection to \(mac.displayName). Is it still running, on the same Wi-Fi?", reason: "lost_not_found")
            } else {
                fail("\(mac.displayName) isn't reachable. Is Couch Remote running on it, on the same Wi-Fi?", reason: "not_found")
            }
            return
        }

        let connection = NWConnection(to: endpoint, using: SecureTransport.clientParameters(credential: mac.credential))
        self.connection = connection
        decoder = FrameDecoder(maxPayloadLength: Frame.maxPayloadLengthFromMac)
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            MainActor.assumeIsolated {
                guard let self, let connection, connection === self.connection else { return }
                self.connectionStateChanged(state, macID: id)
            }
        }
        connection.start(queue: .main)

        attemptTimeout = Task { [weak self, weak connection] in
            try? await Task.sleep(for: .seconds(Tuning.connectAttemptTimeout))
            guard !Task.isCancelled, let self, let connection, connection === self.connection else { return }
            self.connectionEnded(id, tlsRejected: false)
        }
    }

    private func connectionStateChanged(_ state: NWConnection.State, macID: UUID) {
        switch state {
        case .ready:
            // TLS-PSK handshake succeeded. Prove which pairing we are, then wait for `welcome`.
            guard let mac = mac(macID) else { return }
            let proof = HelloProof.make(key: mac.key, deviceID: deviceID, pairingID: mac.pairingID)
            send(helloMessage: .hello(
                protocolVersion: Message.protocolVersion,
                deviceID: deviceID,
                pairingID: mac.pairingID,
                name: UIDevice.current.name,
                proof: proof
            ))
            receive(macID: macID)
        case .waiting(let error):
            // A failed PSK handshake (wrong key / unknown identity) shows up here, not as .failed.
            if case .tls = error { connectionEnded(macID, tlsRejected: true) }
        case .failed(let error):
            if case .tls = error {
                connectionEnded(macID, tlsRejected: true)
            } else {
                connectionEnded(macID, tlsRejected: false)
            }
        default:
            break
        }
    }

    /// `hello` goes out before `isConnected` is true, so it bypasses `send`.
    private func send(helloMessage: Message) {
        connection?.send(content: Data(Frame.encode(helloMessage)), completion: .contentProcessed { _ in })
    }

    private func receive(macID: UUID) {
        guard let connection else { return }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 2048) { [weak self, weak connection] data, _, isComplete, error in
            MainActor.assumeIsolated {
                guard let self, let connection, connection === self.connection else { return }
                if let data {
                    self.decoder.append([UInt8](data))
                    self.drain(macID: macID)
                    guard connection === self.connection else { return }
                }
                if error != nil || isComplete {
                    self.connectionEnded(macID, tlsRejected: false)
                    return
                }
                self.receive(macID: macID)
            }
        }
    }

    private func drain(macID: UUID) {
        while connection != nil {
            do {
                guard let message = try decoder.next() else { return }
                handle(message, macID: macID)
            } catch {
                // The link is encrypted, so this isn't noise: the Mac would send the same thing again.
                log.error("Protocol error: \(String(describing: error))")
                fail("\(mac(macID)?.displayName ?? "The Mac") sent something this app can't read. Update Couch Remote on both.", reason: "protocol_error")
                return
            }
        }
    }

    private func handle(_ message: Message, macID: UUID) {
        switch message {
        case .welcome(let version, let welcomedID, let name):
            macProtocolVersion = version
            guard Message.canTalk(toPeerVersion: version) else {
                failMacTooOld(macID)
                return
            }
            guard welcomedID == macID else {
                fail("That isn't the Mac you paired with.", reason: "wrong_mac")
                return
            }
            attemptTimeout?.cancel()
            var changed = false
            if let index = pairedMacs.firstIndex(where: { $0.macID == macID }), pairedMacs[index].macName != name, !name.isEmpty {
                pairedMacs[index].macName = name
                changed = true
            }
            // The Mac accepted this phone: a pairing being tried is now real.
            if let pending = pendingPairing, pending.macID == macID {
                pendingPairing = nil
                changed = true
                if let old = pending.replacing {
                    pairedMacs.removeAll { $0.macID == old }
                    onMacReplaced(macID)
                }
                Analytics.capture(.macPaired, [
                    "method": pairingMethod ?? "unknown",
                    "is_first_mac": pairedMacs.count == 1 && pending.previous == nil && pending.replacing == nil,
                    "is_re_pair": pending.previous != nil,
                    "is_replacement": pending.replacing != nil,
                    "paired_macs": pairedMacs.count,
                ])
            }
            // Back after a short drop, the session carries on.
            if usage == nil {
                usage = UsageSession()
                Analytics.capture(.macConnected, connectionProperties)
            }
            if changed { persist() }
            retryDeadline = nil
            notice = nil
            phase = .connected(macID)
            SharedPairings.setLastMac(macID)
            apps.connected()
            if macHasActions, pointerSize != Message.pointerSizeRange.lowerBound {
                send(.pointer(.size(tenths: pointerSize)))
            }
            refreshSoundOutputs()
            startPinging(macID)
        case .pong(let timestamp):
            let now = Self.now()
            lastPong = now
            unansweredPing = lastPing > timestamp ? lastPing : nil
            rttMs = Double(now &- timestamp) / 1_000_000
        case .appData(let part):
            apps.receive(part)
        case .soundOutputs(let outputs):
            soundOutputs = outputs
        case .macStatus(let status):
            macStatus = status
            macStatusReceivedAt = Date()
            macUpdate = status.updateAvailable.map { (mac(macID)?.displayName ?? "your Mac", $0) }
        case .disconnect(let reason):
            if reason == .versionMismatch {
                // Whoever speaks the older version is the one to update.
                let macIsOlder = (macProtocolVersion ?? Message.protocolVersion) < Message.protocolVersion
                if macIsOlder {
                    failMacTooOld(macID)
                } else {
                    fail("This iPhone app is too old for the app on your Mac. Update it in the App Store.", reason: "iphone_app_too_old")
                }
            } else {
                fail(Self.notice(for: reason), reason: "mac_\(reason)")
            }
        default:
            break
        }
    }

    private static func notice(for reason: DisconnectReason) -> String {
        switch reason {
        case .userRequested: "The Mac disconnected this iPhone."
        case .replaced: "Another iPhone took over this Mac."
        case .forgotten: "This Mac forgot this iPhone. Forget it here and pair again."
        case .serverStopped: "The Mac stopped accepting connections."
        case .macSleeping: "The Mac went to sleep."
        case .versionMismatch: "The Mac app and this iPhone app are different versions. Update both."
        case .unauthorized: "The Mac didn't accept this iPhone. Forget it here and pair again."
        case .unknown: "The Mac ended the connection."
        }
    }

    private func startPinging(_ id: UUID) {
        pingTask?.cancel()
        lastPong = Self.now()
        unansweredPing = nil
        isHoldingButton = false
        pingTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                if Self.now() - self.lastPong > Self.pongTimeout {
                    self.connectionEnded(id, tlsRejected: false)
                    return
                }
                self.lastPing = Self.now()
                if self.unansweredPing == nil { self.unansweredPing = self.lastPing }
                self.send(.ping(timestamp: self.lastPing))
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    // MARK: Ending

    /// The link ended without the Mac telling us why (network drop, timeout, handshake failure).
    private func connectionEnded(_ id: UUID, tlsRejected: Bool) {
        guard targetIsActive(id) || phase == .connected(id) else { return }
        let wasConnected = phase == .connected(id)
        let name = mac(id)?.displayName ?? "the Mac"
        dropConnection()

        if tlsRejected {
            fail("\(name) didn't accept this iPhone. If you forgot it on the Mac, forget it here and pair again.", reason: "rejected")
        } else if wasConnected {
            // Unexpected drop: retry the same Mac for a short window, then give up.
            usage?.dropped()
            Analytics.capture(.connectionDropped)
            retryDeadline = Date().addingTimeInterval(Tuning.reconnectWindow)
            phase = .reconnecting(id)
            scheduleAttempt(id, after: .milliseconds(300))
        } else if let deadline = retryDeadline, Date() < deadline {
            scheduleAttempt(id, after: .seconds(1))
        } else if case .reconnecting = phase {
            fail("Lost connection to \(name).", reason: "lost")
        } else {
            // An unknown PSK identity (the Mac forgot this iPhone) can look like a plain timeout.
            fail("Couldn't connect to \(name). If you removed this iPhone on the Mac, forget the Mac here and pair again.", reason: "no_answer")
        }
    }

    /// Ends everything and returns to My Macs with `message`.
    /// The Mac's app can't talk to this one. My Macs shows one banner for it: the update banner
    /// when that Mac's app is too old to update itself, otherwise this notice.
    private func failMacTooOld(_ macID: UUID) {
        fail("The app on \(mac(macID)?.displayName ?? "your Mac") is too old for this iPhone app. Update it from its menu-bar icon.", reason: "mac_app_too_old")
        tooOldMacID = macID
    }

    /// `reason` names the failure for the usage events; the message carries the Mac's name.
    private func fail(_ message: String, reason: String) {
        if usage != nil {
            endUsage(reason)
        } else {
            var properties = connectionProperties
            properties["reason"] = reason
            Analytics.capture(.connectionFailed, properties)
        }
        abandonPendingPairing()
        dropConnection()
        retryDeadline = nil
        resumeTarget = nil
        phase = .idle
        notice = message
        tooOldMacID = nil
    }

    /// How the current connection attempt was asked for, and how long it has taken.
    private var connectionProperties: [String: Any] {
        var properties: [String: Any] = ["from": connectingFrom, "seconds": Analytics.seconds(since: connectingSince)]
        if connectingFrom == "pair", let pairingMethod { properties["pairing_method"] = pairingMethod }
        if let macProtocolVersion { properties["mac_protocol"] = Int(macProtocolVersion) }
        return properties
    }

    /// The remote's session is over (not for a short drop). Before `dropConnection`, which clears the latency.
    private func endUsage(_ reason: String) {
        usage?.end(reason, latencyMs: rttMs)
        usage = nil
    }

    private func dropConnection() {
        attemptTask?.cancel()
        attemptTask = nil
        attemptTimeout?.cancel()
        attemptTimeout = nil
        pingTask?.cancel()
        pingTask = nil
        let old = connection
        connection = nil // detach first so the cancel callback is ignored
        old?.cancel()
        decoder = FrameDecoder(maxPayloadLength: Frame.maxPayloadLengthFromMac)
        apps.reset()
        soundOutputs = []
        rttMs = nil
        macStatus = nil
        macStatusReceivedAt = nil
    }
}

/// A Mac with Couch Remote running on this network that this iPhone isn't paired with.
struct NearbyMac: Identifiable, Equatable {
    let id: UUID
    let name: String
    /// Whether the Mac app has the Accessibility permission; nil when its app is too old to say.
    let accessibility: Bool?
    /// The Mac is showing a pairing code right now.
    let showingCode: Bool
    /// The Mac app can pair by typed 6-digit code (Mac apps up to 0.3.3 can't).
    var supportsCode = true

    /// Setup on the Mac is done as far as the phone can tell.
    var isReady: Bool { accessibility != false }
}

extension Notification.Name {
    /// Posted when a click goes to the Mac (its caret may have moved).
    static let remoteClickSent = Notification.Name("RemoteClient.clickSent")
}
