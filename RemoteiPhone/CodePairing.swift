import Network
import OSLog
import RemoteKit

/// How an attempt to pair by typed code ended.
enum CodePairOutcome: Equatable {
    case paired
    /// The code didn't match. The Mac now shows a new one.
    case wrongCode
    /// The Mac isn't showing a code any more.
    case notShowing
    /// Too many wrong codes; pairing has to be started again on the Mac.
    case lockedOut
    /// Another phone is typing a code on that Mac.
    case busy
    /// Couldn't reach the Mac, or it stopped answering.
    case unreachable

    var analyticsName: String {
        switch self {
        case .paired: "ok"
        case .wrongCode: "wrong_code"
        case .notShowing: "not_showing"
        case .lockedOut: "locked_out"
        case .busy: "busy"
        case .unreachable: "unreachable"
        }
    }
}

extension RemoteClient {
    /// Runs the code exchange with a Mac that isn't paired yet. On success the Mac hands over the
    /// same invite the QR carries, and pairing carries on exactly as after a scan.
    func pairWithCode(_ code: String, macID: UUID, replacing: UUID? = nil) async -> CodePairOutcome {
        guard let endpoint = endpoint(for: macID), let initiator = CodePairingInitiator(code: code) else {
            return .unreachable
        }
        let result = await CodeExchange(endpoint: endpoint, initiator: initiator).run()
        switch result {
        case .paired(let invite):
            guard invite.macID == macID else { return .unreachable }
            pair(invite, method: "code", replacing: replacing)
            return .paired
        case .wrongCode, .failed(.wrongCode): return .wrongCode
        case .failed(.notPairing): return .notShowing
        case .failed(.lockedOut): return .lockedOut
        case .failed(.busy): return .busy
        default: return .unreachable
        }
    }
}

/// One connection that runs the phone's half of the exchange to the end.
private final class CodeExchange {
    private let connection: NWConnection
    private var initiator: CodePairingInitiator
    private var decoder = FrameDecoder()
    private var continuation: CheckedContinuation<CodePairingInitiator.Step, Never>?
    private var timeout: Task<Void, Never>?
    private let log = Logger(subsystem: "com.adityakolte.couchremote.ios", category: "code-pairing")

    init(endpoint: NWEndpoint, initiator: CodePairingInitiator) {
        connection = NWConnection(to: endpoint, using: SecureTransport.clientParameters(credential: PairingCode.credential))
        self.initiator = initiator
    }

    func run() async -> CodePairingInitiator.Step {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            connection.stateUpdateHandler = { [self] state in
                MainActor.assumeIsolated { stateChanged(state) }
            }
            connection.start(queue: .main)
            timeout = Task { [self] in
                try? await Task.sleep(for: .seconds(20))
                if !Task.isCancelled { finish(.protocolError) }
            }
        }
    }

    private func stateChanged(_ state: NWConnection.State) {
        switch state {
        case .ready:
            send(initiator.start())
            receive()
        case .waiting(let error):
            // A Mac app too old for codes doesn't know the key, so the handshake fails here.
            if case .tls = error { finish(.protocolError) }
        case .failed:
            finish(.protocolError)
        default:
            break
        }
    }

    private func send(_ message: CodePairingMessage) {
        connection.send(content: Data(Frame.encode(.codePairing(message))), completion: .contentProcessed { _ in })
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 2048) { [self] data, _, isComplete, error in
            MainActor.assumeIsolated {
                guard continuation != nil else { return }
                if let data {
                    decoder.append([UInt8](data))
                    drain()
                    guard continuation != nil else { return }
                }
                if error != nil || isComplete {
                    finish(.protocolError)
                    return
                }
                receive()
            }
        }
    }

    private func drain() {
        while continuation != nil {
            let message: Message?
            do { message = try decoder.next() } catch {
                finish(.protocolError)
                return
            }
            guard let message else { return }
            guard case .codePairing(let codeMessage) = message else { continue }
            switch initiator.receive(codeMessage) {
            case .reply(let messages): messages.forEach(send)
            case .wait: break
            case let done: finish(done)
            }
        }
    }

    private func finish(_ step: CodePairingInitiator.Step) {
        guard let continuation else { return }
        self.continuation = nil
        timeout?.cancel()
        connection.stateUpdateHandler = nil
        connection.cancel()
        if case .paired = step {} else { log.info("Code pairing ended: \(String(describing: step))") }
        continuation.resume(returning: step)
    }
}
