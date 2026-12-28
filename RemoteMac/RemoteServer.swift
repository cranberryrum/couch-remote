import AppKit
import Network
import Observation
import OSLog
import RemoteKit

/// Listens for paired phones over TLS-PSK, advertises over Bonjour, and feeds messages to the injector.
///
/// A connection is trusted in two steps: the TLS-PSK handshake (the peer holds *some* paired key),
/// then a `hello` whose proof ties it to one specific pairing. Only then does it become the active
/// session and replace any previous one, so a failed or merely half-open connection can never
/// kick out the phone you're using. One phone at a time.
@Observable
final class RemoteServer {
    private(set) var isListening = false
    private(set) var isAccepting: Bool
    private(set) var connectedPhone: PairedPhone?
    /// A short-lived message for the menu, e.g. a version mismatch.
    private(set) var notice: String?
    /// The 6-digit code shown under the QR for a phone that can't scan it. A fresh one after every
    /// attempt that doesn't succeed; nil when no code is on offer.
    private(set) var pairingCode: String?
    /// Too many wrong codes in a row: codes are off until pairing is started again.
    private(set) var pairingCodeLocked = false
    /// An iPhone typed the code and is about to connect with the invite it got for it.
    var isPairingCodeUsed: Bool { pairing.pending != nil && pairingCode == nil && !pairingCodeLocked }

    var isClientConnected: Bool { connectedPhone != nil }

    @ObservationIgnored let pairing: PairingStore
    @ObservationIgnored let sleepTimer: SleepTimer
    /// The version of a newer Mac app, if the update check found one (passed on to the phone).
    @ObservationIgnored var updateAvailable: () -> String? = { nil }
    @ObservationIgnored private var listener: NWListener?
    @ObservationIgnored private var active: Session?
    @ObservationIgnored private var unauthenticated: [ObjectIdentifier: Session] = [:]
    /// Short-lived links (widgets, controls, shortcuts) from the phone that's connected, running
    /// beside its app's link instead of replacing it.
    @ObservationIgnored private var sides: [ObjectIdentifier: Session] = [:]
    /// A second link from the connected phone, until its first message says whether it's `brief`.
    @ObservationIgnored private var undecided: [ObjectIdentifier: Session] = [:]
    /// The one connection currently entering a code, if any.
    @ObservationIgnored private weak var codeSession: Session?
    @ObservationIgnored private var codeFailures = 0
    @ObservationIgnored private var wakeObserver: NSObjectProtocol?
    @ObservationIgnored private var sleepObserver: NSObjectProtocol?
    @ObservationIgnored private var ticks = 0
    @ObservationIgnored private let injector = InputInjector()
    /// Joins clipboard text sent in parts; dropped with the phone's link.
    @ObservationIgnored private var clipboard = ClipboardAssembler()
    /// The app launcher's Mac half.
    @ObservationIgnored private let launcher = AppLauncher()
    @ObservationIgnored private let pointerSize = PointerSize()
    @ObservationIgnored private let soundOutputs = SoundOutputs()
    @ObservationIgnored private let keepAwake = KeepAwake()
    @ObservationIgnored private let log = Logger(subsystem: "com.adityakolte.couchremote.mac", category: "server")

    private static let acceptingKey = "acceptConnections"
    private static let maxUnauthenticated = 4
    private static let helloTimeout: Duration = .seconds(5)
    /// How long a second link from the connected phone has to say it's `brief`. A widget sends it
    /// together with `hello`; anything else replaces the app's link after this.
    private static let briefTimeout: Duration = .milliseconds(500)
    /// A whole code exchange is 22 short round trips; this is generous even on slow Wi-Fi.
    private static let codeTimeout: Duration = .seconds(20)

    private final class Session {
        let connection: NWConnection
        var decoder = FrameDecoder()
        var phone: PairedPhone?
        var helloTimeout: Task<Void, Never>?
        var codePairing: CodePairingResponder?
        var codePaired = false
        /// Said `brief`: a widget, control or shortcut that sends a command and closes.
        var isBrief = false
        var briefTimeout: Task<Void, Never>?
        /// The welcome's version (the lower of the two apps').
        var version: UInt8 = 0
        /// Clipboard parts from a side link, kept apart from the app's.
        var clipboard = ClipboardAssembler()

        init(_ connection: NWConnection) { self.connection = connection }

        func send(_ message: Message) {
            connection.send(content: Data(Frame.encode(message)), completion: .contentProcessed { _ in })
        }

        /// Sends `message`, then closes gracefully (FIN after the data) so the peer reliably
        /// receives it; a hard cancel after a send can drop the bytes.
        func sendAndClose(_ message: Message) {
            connection.send(
                content: Data(Frame.encode(message)),
                contentContext: .finalMessage,
                isComplete: true,
                completion: .contentProcessed { _ in }
            )
            let connection = connection
            Task {
                try? await Task.sleep(for: .seconds(1))
                connection.cancel()
            }
        }
    }

    init(pairing: PairingStore, sleepTimer: SleepTimer) {
        self.pairing = pairing
        self.sleepTimer = sleepTimer
        isAccepting = UserDefaults.standard.object(forKey: Self.acceptingKey) as? Bool ?? true
        launcher.send = { [weak self] messages in
            guard let session = self?.active else { return }
            for message in messages { session.send(message) }
        }
        soundOutputs.onChange = { [weak self] outputs in
            self?.active?.send(.soundOutputs(outputs))
        }
    }

    private var macName: String { Host.current().localizedName ?? "Mac" }

    /// Advertised so a phone that isn't paired yet can tell whether setup on this Mac is done.
    private var accessibilityGranted = AccessibilityPermission.isTrusted

    /// Called by the app when the Accessibility permission is granted or taken away.
    func setAccessibilityGranted(_ granted: Bool) {
        guard granted != accessibilityGranted else { return }
        accessibilityGranted = granted
        pushStatus() // the connected phone says why nothing works, or that it works again
        refreshListener() // re-advertise with the new TXT record; connections are unaffected
    }

    // MARK: Control (menu / app)

    func start() {
        startListener()
        if wakeObserver == nil {
            // The listener can silently die across sleep; rebuild it on wake.
            wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshListener() }
            }
        }
        if sleepObserver == nil {
            // Lid closed or Sleep chosen: say so, or the phone takes it for a lost connection.
            sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.disconnectActive(reason: .macSleeping) }
            }
        }
    }

    func setAccepting(_ on: Bool) {
        guard on != isAccepting else { return }
        isAccepting = on
        UserDefaults.standard.set(on, forKey: Self.acceptingKey)
        if on {
            startListener()
        } else {
            // Off means off: stop advertising, stop listening, and drop the current phone.
            stopListener()
            disconnectActive(reason: .serverStopped)
            for session in unauthenticated.values { session.connection.cancel() }
            unauthenticated.removeAll()
            for session in Array(sides.values) + Array(undecided.values) { end(session) }
        }
    }

    /// Opens a 5-minute pairing invite (turning "Accept connections" on if needed).
    @discardableResult
    func beginPairing() -> PairingInvite {
        if !isAccepting { setAccepting(true) }
        let invite = pairing.beginPairing(macName: macName)
        pairingCode = PairingCode.random()
        pairingCodeLocked = false
        codeFailures = 0
        refreshListener() // the new key must be in the listener's PSK list
        return invite
    }

    func cancelPairing() {
        pairing.cancelPending()
        pairingCode = nil
        refreshListener()
    }

    func forgetPhone(_ pairingID: UUID) {
        guard pairing.forget(pairingID: pairingID) else { return }
        if active?.phone?.pairingID == pairingID { disconnectActive(reason: .forgotten) }
        for session in Array(sides.values) + Array(undecided.values) where session.phone?.pairingID == pairingID {
            end(session)
        }
        refreshListener()
    }

    func disconnectActive(reason: DisconnectReason) {
        guard let session = active else { return }
        clearActive()
        session.sendAndClose(.disconnect(reason))
    }

    /// The sleep timer ran out: tell the phone, drop the keep-awake hold, then sleep the Mac.
    func sleepSystemNow() {
        disconnectActive(reason: .macSleeping)
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            SystemSleep.now()
        }
    }

    /// The phone's Power page. Sleep drops the link first (like the sleep timer); the others
    /// keep it, so the phone can wake the screen or see the Mac go down on its own.
    private func perform(_ action: SystemAction) {
        log.info("Power action: \(String(describing: action))")
        switch action {
        case .sleep:
            sleepSystemNow()
        case .displayOff:
            SystemPower.displayOff()
        case .lockScreen:
            if !SystemPower.lockScreen() { injector.lockScreen() }
        case .restart, .shutDown:
            Task {
                // Off the main thread: the first time, macOS may hold this while it asks for permission.
                let sent = await Task.detached { action == .restart ? SystemPower.restart() : SystemPower.shutDown() }.value
                if !sent {
                    showNotice("To restart or shut down from your iPhone, allow Couch Remote under System Settings ▸ Privacy & Security ▸ Automation.")
                }
            }
        }
    }

    /// "Open copied link on Mac". Only web links: a paired phone must not be able to open files,
    /// apps or custom URL schemes on this Mac.
    private func open(_ link: String) {
        guard let url = URL(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host?.isEmpty == false else {
            log.error("Refused to open a link that isn't http or https")
            return
        }
        NSWorkspace.shared.open(url)
    }

    /// Called once a second by the app.
    func tick() {
        if pairing.expirePending() {
            pairingCode = nil
            refreshListener()
        }
        ticks += 1
        if sleepTimer.endDate != nil, ticks % 5 == 0 { pushStatus() }
    }

    func pushStatus() {
        active?.send(.macStatus(MacStatus(
            sleepTimerRemaining: sleepTimer.remainingSeconds(),
            updateAvailable: updateAvailable(),
            accessibility: accessibilityGranted
        )))
    }

    // MARK: Listener

    private func startListener() {
        guard isAccepting, listener == nil else { return }
        let parameters = SecureTransport.serverParameters(credentials: listenerCredentials())
        do {
            let listener = try NWListener(using: parameters)
            listener.service = NWListener.Service(
                name: macName,
                type: Service.type,
                domain: nil,
                txtRecord: Self.txtRecord([
                    (Service.txtMacID, pairing.macID.uuidString),
                    (Service.txtVersion, String(Message.protocolVersion)),
                    (Service.txtAppVersion, UpdateChecker.current?.description ?? "0"),
                    (Service.txtAccessibility, accessibilityGranted ? "1" : "0"),
                    (Service.txtPairing, pairing.pending != nil ? "1" : "0"),
                    (Service.txtCodePairing, "1"),
                ])
            )
            // All Network callbacks are delivered on the main queue (`start(queue: .main)`).
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                MainActor.assumeIsolated {
                    guard let self, let listener, listener === self.listener else { return }
                    self.listenerStateChanged(state)
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                MainActor.assumeIsolated { self?.accept(connection) }
            }
            self.listener = listener
            listener.start(queue: .main)
        } catch {
            log.error("Could not create listener: \(error.localizedDescription)")
            scheduleRestart()
        }
    }

    /// Every paired phone, the open invite, and the public code-exchange key while a code is on offer.
    private func listenerCredentials() -> [PairingCredential] {
        var credentials = pairing.credentials()
        if pairing.pending != nil, pairingCode != nil { credentials.append(PairingCode.credential) }
        return credentials
    }

    private func stopListener() {
        listener?.cancel()
        listener = nil
        isListening = false
    }

    /// Rebuilds the listener so its PSK list matches the current pairings. Established
    /// connections are unaffected.
    private func refreshListener() {
        guard isAccepting else { return }
        stopListener()
        startListener()
    }

    private func scheduleRestart() {
        Task {
            try? await Task.sleep(for: .seconds(2))
            refreshListener()
        }
    }

    private func listenerStateChanged(_ state: NWListener.State) {
        switch state {
        case .ready:
            isListening = true
            log.info("Listening")
        case .failed(let error):
            log.error("Listener failed: \(error.localizedDescription)")
            stopListener()
            scheduleRestart()
        default:
            isListening = false
        }
    }

    /// DNS-SD TXT data: a sequence of `[length][key=value]` entries.
    private static func txtRecord(_ entries: [(String, String)]) -> Data {
        var data = Data()
        for (key, value) in entries {
            let bytes = Array("\(key)=\(value)".utf8)
            data.append(UInt8(bytes.count))
            data.append(contentsOf: bytes)
        }
        return data
    }

    // MARK: Connections

    private func accept(_ connection: NWConnection) {
        guard unauthenticated.count < Self.maxUnauthenticated else {
            connection.cancel()
            return
        }
        let session = Session(connection)
        unauthenticated[ObjectIdentifier(session)] = session

        connection.stateUpdateHandler = { [weak self, weak session] state in
            MainActor.assumeIsolated {
                guard let self, let session else { return }
                switch state {
                case .failed, .cancelled: self.end(session)
                default: break
                }
            }
        }
        connection.start(queue: .main)
        receive(on: session)

        session.helloTimeout = Task { [weak self, weak session] in
            try? await Task.sleep(for: Self.helloTimeout)
            guard !Task.isCancelled, let self, let session, session.phone == nil else { return }
            self.end(session)
        }
    }

    private func isLive(_ session: Session) -> Bool {
        let id = ObjectIdentifier(session)
        return session === active || unauthenticated[id] != nil || sides[id] != nil || undecided[id] != nil
    }

    private func end(_ session: Session) {
        // A code attempt that started and didn't succeed has used up its code.
        if session.codePairing != nil, !session.codePaired {
            session.codePairing = nil
            codeAttemptFailed()
        }
        if session === codeSession { codeSession = nil }
        session.helloTimeout?.cancel()
        session.briefTimeout?.cancel()
        unauthenticated[ObjectIdentifier(session)] = nil
        sides[ObjectIdentifier(session)] = nil
        undecided[ObjectIdentifier(session)] = nil
        session.connection.cancel()
        if session === active { clearActive() }
    }

    private func clearActive() {
        active = nil
        connectedPhone = nil
        keepAwake.release()
        injector.releaseAll()
        clipboard.reset()
        launcher.stop()
        pointerSize.reset()
        soundOutputs.stop()
    }

    private func receive(on session: Session) {
        session.connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self, weak session] data, _, isComplete, error in
            MainActor.assumeIsolated {
                guard let self, let session, self.isLive(session) else { return }
                if let data {
                    session.decoder.append([UInt8](data))
                    self.drain(session)
                    guard self.isLive(session) else { return }
                }
                if error != nil || isComplete {
                    self.end(session)
                    return
                }
                self.receive(on: session)
            }
        }
    }

    private func drain(_ session: Session) {
        while isLive(session) {
            do {
                guard let message = try session.decoder.next() else { return }
                handle(message, from: session)
            } catch {
                log.error("Protocol error, dropping client: \(String(describing: error))")
                end(session)
                return
            }
        }
    }

    private func handle(_ message: Message, from session: Session) {
        // Until `hello` is verified, nothing else is accepted.
        guard session.phone != nil else {
            if case .codePairing(let codeMessage) = message {
                handleCode(codeMessage, from: session)
                return
            }
            guard session.codePairing == nil, case .hello(let version, let deviceID, let pairingID, let name, let proof) = message else {
                end(session)
                return
            }
            authenticate(session, version: version, deviceID: deviceID, pairingID: pairingID, name: name, proof: proof)
            return
        }
        let id = ObjectIdentifier(session)
        if undecided[id] != nil {
            undecided[id] = nil
            session.briefTimeout?.cancel()
            if case .brief = message {
                session.isBrief = true
                sides[id] = session
                return
            }
            takeOver(session) // an app's link after all: carry on and handle this message
        }
        if case .brief = message {
            // A widget's link while no app is connected: it's the active one, but the app may join it.
            session.isBrief = true
            return
        }
        if sides[id] != nil { return handleSide(message, from: session) }
        guard session === active else { return }

        switch message {
        case .ping(let timestamp):
            session.send(.pong(timestamp: timestamp))
        case .sleepTimer(let minutes):
            if minutes == 0 { sleepTimer.cancel() } else { sleepTimer.start(minutes: Int(minutes)) }
            pushStatus()
        case .system(let action):
            perform(action)
        case .openURL(let link):
            open(link)
        case .clipboard(let part):
            if let text = clipboard.add(part) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }
        case .apps(let request):
            launcher.handle(request)
        case .appAction(let action, let bundleID):
            launcher.perform(action, bundleID: bundleID)
        case .pointer(let command):
            pointerSize.handle(command)
        case .sound(let command):
            soundOutputs.handle(command)
        case .hello, .welcome, .macStatus, .disconnect, .pong, .codePairing, .appData, .soundOutputs, .brief:
            break
        default:
            injector.handle(message)
        }
    }

    private func authenticate(_ session: Session, version: UInt8, deviceID: UUID, pairingID: UUID, name: String, proof: [UInt8]) {
        guard Message.canTalk(toPeerVersion: version) else {
            log.error("Phone speaks protocol v\(version), we need at least v\(Message.minimumPeerVersion)")
            showNotice("An iPhone with an older app tried to connect. Update the iPhone app in the App Store.")
            unauthenticated[ObjectIdentifier(session)] = nil
            session.send(.welcome(protocolVersion: Message.protocolVersion, macID: pairing.macID, name: macName))
            session.sendAndClose(.disconnect(.versionMismatch))
            return
        }

        let idsBefore = Set(listenerCredentials().map(\.pairingID))
        switch pairing.authenticate(pairingID: pairingID, deviceID: deviceID, name: name, proof: proof) {
        case .rejected:
            log.error("Rejected hello: proof did not verify")
            unauthenticated[ObjectIdentifier(session)] = nil
            session.sendAndClose(.disconnect(.unauthorized))
        case .accepted(let phone, _):
            if pairing.pending == nil { pairingCode = nil } // the invite was used: the code goes with it
            activate(session, as: phone, version: version)
            // A re-pair from the same phone can retire its older key.
            if Set(listenerCredentials().map(\.pairingID)) != idsBefore { refreshListener() }
        }
    }

    // MARK: Pairing by code

    private func handleCode(_ message: CodePairingMessage, from session: Session) {
        if session.codePairing == nil {
            guard case .start = message else { return end(session) }
            if pairingCodeLocked { return refuseCode(session, .lockedOut) }
            guard let code = pairingCode, let pending = pairing.pending else { return refuseCode(session, .notPairing) }
            if let other = codeSession, other !== session, isLive(other) { return refuseCode(session, .busy) }
            session.codePairing = CodePairingResponder(code: code, invite: pending.invite)
            codeSession = session
            session.helloTimeout?.cancel()
            session.helloTimeout = Task { [weak self, weak session] in
                try? await Task.sleep(for: Self.codeTimeout)
                guard !Task.isCancelled, let self, let session, !session.codePaired else { return }
                self.end(session)
            }
        }
        guard var responder = session.codePairing else { return end(session) }
        let step = responder.receive(message)
        session.codePairing = responder
        switch step {
        case .reply(let messages):
            for m in messages { session.send(.codePairing(m)) }
        case .paired(let messages):
            // The phone now has the invite and connects again with it, like after scanning.
            session.codePaired = true
            for m in messages.dropLast() { session.send(.codePairing(m)) }
            if let last = messages.last { session.sendAndClose(.codePairing(last)) }
            unauthenticated[ObjectIdentifier(session)] = nil
            codeSession = nil
            pairingCode = nil
            refreshListener() // no more code attempts; the QR invite stays open until it's used
        case .wrongCode, .protocolError:
            log.info("Pairing code attempt failed")
            session.codePairing = nil
            codeSession = nil
            unauthenticated[ObjectIdentifier(session)] = nil
            session.sendAndClose(.codePairing(.failed(.wrongCode)))
            codeAttemptFailed()
        }
    }

    private func refuseCode(_ session: Session, _ reason: CodePairingFailure) {
        unauthenticated[ObjectIdentifier(session)] = nil
        session.helloTimeout?.cancel()
        session.sendAndClose(.codePairing(.failed(reason)))
    }

    /// Retires the code: a fresh one, or none after too many failures in a row.
    private func codeAttemptFailed() {
        guard pairing.pending != nil, pairingCode != nil else { return }
        codeFailures += 1
        if codeFailures >= PairingCode.maxFailures {
            pairingCode = nil
            pairingCodeLocked = true
            refreshListener()
        } else {
            pairingCode = PairingCode.random()
        }
    }

    /// What a side link may do: the one-shot commands widgets, controls and shortcuts send.
    /// Replies go to the side link itself, and nothing the app's link set up is touched.
    private func handleSide(_ message: Message, from session: Session) {
        switch message {
        case .ping(let timestamp):
            session.send(.pong(timestamp: timestamp))
        case .system(let action):
            perform(action)
        case .openURL(let link):
            open(link)
        case .clipboard(let part):
            if let text = session.clipboard.add(part) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }
        case .apps(let request):
            launcher.answer(request) { [weak session] messages in
                for message in messages { session?.send(message) }
            }
        case .appAction(let action, let bundleID):
            launcher.perform(action, bundleID: bundleID)
        case .media, .key, .text:
            injector.handle(message)
        default:
            break
        }
    }

    /// `version` is the phone's. The `welcome` carries the lower of the two: iPhone apps up to 0.3.1
    /// refuse any version but their own, and a newer phone learns from it which features this Mac has.
    private func activate(_ session: Session, as phone: PairedPhone, version: UInt8) {
        session.helloTimeout?.cancel()
        unauthenticated[ObjectIdentifier(session)] = nil
        session.phone = phone
        session.version = min(Message.protocolVersion, version)
        session.send(.welcome(protocolVersion: session.version, macID: pairing.macID, name: macName))

        if let current = active, !current.isBrief, current.phone?.pairingID == phone.pairingID {
            // The connected phone again: most likely a widget or shortcut, which says `brief` next.
            // Until its first message, it doesn't take the Mac from the app.
            undecided[ObjectIdentifier(session)] = session
            session.briefTimeout = Task { [weak self, weak session] in
                try? await Task.sleep(for: Self.briefTimeout)
                guard !Task.isCancelled, let self, let session, self.undecided[ObjectIdentifier(session)] != nil else { return }
                self.undecided[ObjectIdentifier(session)] = nil
                self.takeOver(session)
            }
            return
        }
        takeOver(session)
    }

    /// Makes `session` the phone the Mac follows. A widget's link from the same phone carries on
    /// beside it; any other link is told it was replaced.
    private func takeOver(_ session: Session) {
        if let previous = active, previous !== session {
            clearActive()
            if previous.isBrief, previous.phone?.pairingID == session.phone?.pairingID {
                sides[ObjectIdentifier(previous)] = previous
            } else {
                previous.sendAndClose(.disconnect(.replaced))
            }
        }
        active = session
        connectedPhone = session.phone
        notice = nil
        keepAwake.acquire(reason: "Couch Remote phone connected")
        pushStatus()
        log.info("Phone connected")
    }

    private func showNotice(_ text: String) {
        notice = text
        Task {
            try? await Task.sleep(for: .seconds(60))
            if notice == text { notice = nil }
        }
    }
}
