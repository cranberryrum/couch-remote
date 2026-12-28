import Network
import OSLog
import RemoteKit
import UIKit

enum MacLinkError: LocalizedError {
    case noMac
    case notFound(String)
    case rejected(String)
    /// The Mac hung up, and said why (nil: it didn't).
    case ended(String, DisconnectReason?)
    /// Its Accessibility permission is off, so it ignores clicks and keys.
    case blocked(String)
    case macTooOld(String)
    case tooLong
    case needsPro

    var errorDescription: String? {
        switch self {
        case .noMac: "Pair a Mac in Couch Remote first."
        case .notFound(let name): "\(name) isn't reachable. Is Couch Remote running on it, on the same Wi-Fi?"
        case .rejected(let name): "\(name) didn't accept this iPhone. Open Couch Remote to pair again."
        case .ended(let name, let reason): Self.message(name, reason)
        case .blocked(let name): "\(name) is blocking the remote. On the Mac, open System Settings › Privacy & Security › Accessibility and turn on Couch Remote."
        case .macTooOld(let name): "Update Couch Remote on \(name), from its menu-bar icon, to do this."
        case .tooLong: "That's too long to send to the Mac."
        case .needsPro: "This is part of Couch Remote Pro. Open Couch Remote to get Pro."
        }
    }

    private static func message(_ name: String, _ reason: DisconnectReason?) -> String {
        switch reason {
        case .forgotten, .unauthorized: "\(name) doesn't know this iPhone any more. Open Couch Remote, forget the Mac and pair again."
        case .serverStopped: "\(name) isn't accepting connections. Turn that on in Couch Remote's menu on the Mac."
        case .macSleeping: "\(name) is going to sleep."
        case .replaced: "Another iPhone is using \(name)."
        case .versionMismatch: "Couch Remote on \(name) and this iPhone are different versions. Update both."
        case .userRequested, .unknown, nil: "\(name) closed the connection. Try again."
        }
    }
}

/// A short connection for one command: find the Mac on Bonjour, connect with its pairing key,
/// say hello, send, and hang up. What Control Center controls, Shortcuts and the share sheet use,
/// since none of them can keep the app's connection open.
///
/// While the app itself is connected to that Mac, `live` sends through that connection instead,
/// so the app's link isn't knocked off (the Mac keeps one phone connection at a time).
final class MacLink {
    /// Set by the app: sends `messages` through its open connection if it's connected to `macID`
    /// (and that Mac has protocol-4 actions when `needsActions`). Returns false to use a new link.
    static var live: ((_ macID: UUID, _ messages: [Message], _ needsActions: Bool) -> Bool)?

    private static let log = Logger(subsystem: "com.adityakolte.couchremote.ios", category: "link")
    private static let findTimeout: Duration = .seconds(5)
    private static let connectTimeout: Duration = .seconds(6)

    /// Sends `messages` to the Mac with `macID` (nil: the one used last). Returns that Mac.
    @discardableResult
    static func send(_ messages: [Message], to macID: UUID?, needsActions: Bool) async throws -> PairedMac {
        // Everything sent from outside the app (Shortcuts, Siri, the share sheet, widgets and
        // controls) is Pro, after the trial.
        guard SharedPairings.proUntil() > .now else { throw MacLinkError.needsPro }
        let macs = SharedPairings.pairedMacs()
        guard let mac = macID.flatMap({ id in macs.first { $0.macID == id } }) ?? SharedPairings.defaultMac() else {
            throw MacLinkError.noMac
        }
        if let live, live(mac.macID, messages, needsActions) { return mac }
        guard let deviceID = SharedPairings.deviceID() else { throw MacLinkError.noMac }

        let endpoint = try await find(mac, needsAccessibility: messages.contains(where: \.needsAccessibility))
        try await MacLink(mac: mac, deviceID: deviceID).run(endpoint, job: .send(messages), needsActions: needsActions)
        SharedPairings.setLastMac(mac.macID)
        return mac
    }

    /// The apps installed on the Mac with `macID` (nil: the one used last), for Shortcuts' app picker.
    static func installedApps(on macID: UUID?) async throws -> [MacApp] {
        let macs = SharedPairings.pairedMacs()
        guard let mac = macID.flatMap({ id in macs.first { $0.macID == id } }) ?? SharedPairings.defaultMac(),
              let deviceID = SharedPairings.deviceID() else {
            throw MacLinkError.noMac
        }
        if let apps = liveApps?(mac.macID) { return apps }
        let endpoint = try await find(mac)
        let link = MacLink(mac: mac, deviceID: deviceID)
        try await link.run(endpoint, job: .fetchApps, needsActions: true)
        return link.fetched
    }

    /// These apps' icons (PNG) from the Mac with `macID` (nil: the one used last). Whatever arrives
    /// within the time limit; an app the Mac has no icon for is left out.
    static func icons(_ bundleIDs: [String], on macID: UUID?) async throws -> [String: Data] {
        let macs = SharedPairings.pairedMacs()
        guard !bundleIDs.isEmpty,
              let mac = macID.flatMap({ id in macs.first { $0.macID == id } }) ?? SharedPairings.defaultMac(),
              let deviceID = SharedPairings.deviceID() else { return [:] }
        let endpoint = try await find(mac)
        let link = MacLink(mac: mac, deviceID: deviceID)
        // A missing icon never arrives: keep what came when the time runs out.
        try? await link.run(endpoint, job: .fetchIcons(Set(bundleIDs)), needsActions: true)
        return link.fetchedIcons
    }

    /// Set by the app: the installed apps it already has from `macID`, if connected to it.
    static var liveApps: ((_ macID: UUID) -> [MacApp]?)?

    // MARK: Finding the Mac

    /// With `needsAccessibility`, fails if the Mac announces that permission is off: it would take the
    /// command and do nothing. (Macs before 0.4.0 don't announce it.)
    private static func find(_ mac: PairedMac, needsAccessibility: Bool = false) async throws -> NWEndpoint {
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: Service.type, domain: nil), using: Service.makeBrowseParameters())
        defer { browser.cancel() }
        let once = Once<NWEndpoint>()
        return try await withCheckedThrowingContinuation { continuation in
            once.continuation = continuation
            browser.browseResultsChangedHandler = { results, _ in
                MainActor.assumeIsolated {
                    let matches = results.filter { txt($0, Service.txtMacID).flatMap(UUID.init) == mac.macID }
                    guard !matches.isEmpty else { return }
                    if let match = matches.first(where: { !needsAccessibility || txt($0, Service.txtAccessibility) != "0" }) {
                        once.resume(.success(match.endpoint))
                    } else {
                        // It may be an old answer from just before the permission was turned on: give
                        // the current one a moment to arrive.
                        Task {
                            try? await Task.sleep(for: .seconds(1))
                            once.resume(.failure(MacLinkError.blocked(mac.displayName)))
                        }
                    }
                }
            }
            browser.start(queue: .main)
            Task {
                try? await Task.sleep(for: findTimeout)
                once.resume(.failure(MacLinkError.notFound(mac.displayName)))
            }
        }
    }

    private static func txt(_ result: NWBrowser.Result, _ key: String) -> String? {
        guard case .bonjour(let record) = result.metadata else { return nil }
        return record[key]
    }

    // MARK: Connecting

    private let mac: PairedMac
    private let deviceID: UUID
    private var connection: NWConnection?
    private var decoder = FrameDecoder()
    private let done = Once<Void>()
    private enum Job {
        case send([Message])
        case fetchApps
        case fetchIcons(Set<String>)
    }

    private var job: Job = .send([])
    private var needsActions = false
    private var assembler = AppDataAssembler()
    private var fetched: [MacApp] = []
    private var fetchedIcons: [String: Data] = [:]

    private init(mac: PairedMac, deviceID: UUID) {
        self.mac = mac
        self.deviceID = deviceID
    }

    private func run(_ endpoint: NWEndpoint, job: Job, needsActions: Bool) async throws {
        self.job = job
        self.needsActions = needsActions
        let connection = NWConnection(to: endpoint, using: SecureTransport.clientParameters(credential: mac.credential))
        self.connection = connection
        defer { connection.cancel() }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            done.continuation = continuation
            connection.stateUpdateHandler = { [weak self] state in
                MainActor.assumeIsolated { self?.stateChanged(state) }
            }
            connection.start(queue: .main)
            Task { [weak self, name = mac.displayName] in
                try? await Task.sleep(for: Self.connectTimeout)
                self?.done.resume(.failure(MacLinkError.notFound(name)))
            }
        }
    }

    private func stateChanged(_ state: NWConnection.State) {
        switch state {
        case .ready:
            let proof = HelloProof.make(key: mac.key, deviceID: deviceID, pairingID: mac.pairingID)
            write(.hello(protocolVersion: Message.protocolVersion, deviceID: deviceID, pairingID: mac.pairingID, name: UIDevice.current.name, proof: proof))
            // So the Mac runs this link beside the app's own instead of taking the Mac away from it.
            write(.brief)
            receive()
        case .waiting(let error):
            if case .tls = error { done.resume(.failure(MacLinkError.rejected(mac.displayName))) }
        case .failed(let error):
            if case .tls = error {
                done.resume(.failure(MacLinkError.rejected(mac.displayName)))
            } else {
                done.resume(.failure(MacLinkError.notFound(mac.displayName)))
            }
        default:
            break
        }
    }

    private func receive() {
        connection?.receive(minimumIncompleteLength: 1, maximumLength: 2048) { [weak self] data, _, isComplete, error in
            MainActor.assumeIsolated {
                guard let self else { return }
                if let data {
                    self.decoder.append([UInt8](data))
                    while let message = try? self.decoder.next() { self.handle(message) }
                }
                if error != nil || isComplete {
                    self.done.resume(.failure(MacLinkError.ended(self.mac.displayName, nil)))
                } else {
                    self.receive()
                }
            }
        }
    }

    private func handle(_ message: Message) {
        switch message {
        case .welcome(let version, let macID, _):
            guard macID == mac.macID, Message.canTalk(toPeerVersion: version) else {
                return done.resume(.failure(MacLinkError.macTooOld(mac.displayName)))
            }
            guard !needsActions || Message.peerHasMacActions(version) else {
                return done.resume(.failure(MacLinkError.macTooOld(mac.displayName)))
            }
            switch job {
            case .send(let messages): finish(sending: messages.map { $0.adapted(toPeerVersion: version) })
            case .fetchApps: write(.apps(.watch))
            case .fetchIcons(let ids): for id in ids { write(.apps(.icon(bundleID: id))) }
            }
        case .appData(let part) where part.kind == .icon:
            guard case .fetchIcons(let ids) = job, let bytes = assembler.add(part),
                  let (bundleID, png) = AppIconData.decode(bytes) else { return }
            fetchedIcons[bundleID] = Data(png)
            if ids.isSubset(of: fetchedIcons.keys) { done.resume(.success(())) }
        case .appData(let part):
            guard case .fetchApps = job, let bytes = assembler.add(part), part.kind == .installed,
                  let apps = MacApp.decodeList(bytes) else { return }
            fetched = apps
            finish(sending: [.apps(.stopWatching)])
        case .disconnect(let reason):
            done.resume(.failure(MacLinkError.ended(mac.displayName, reason)))
        default:
            break
        }
    }

    /// Sends `messages`, then reports success once the last one has left; closing the connection
    /// afterwards still sends everything queued first.
    private func finish(sending messages: [Message]) {
        for message in messages.dropLast() { write(message) }
        connection?.send(content: Data(Frame.encode(messages.last ?? .ping(timestamp: 0))), completion: .contentProcessed { [weak self] _ in
            MainActor.assumeIsolated { self?.done.resume(.success(())) }
        })
    }

    private func write(_ message: Message) {
        connection?.send(content: Data(Frame.encode(message)), completion: .contentProcessed { _ in })
    }
}

/// A continuation resumed at most once (whichever of answer, error or timeout comes first).
final class Once<Value: Sendable> {
    var continuation: CheckedContinuation<Value, Error>?

    func resume(_ result: Result<Value, Error>) {
        continuation?.resume(with: result)
        continuation = nil
    }

    // Written out only because Swift 6.3's optimizer crashes on the generated one in Release builds.
    deinit {}
}
