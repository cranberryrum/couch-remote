import CryptoKit
import Foundation
import Security

// Pairing with a 6-digit code, for a phone that can't scan the QR code.
//
// A 6-digit code is only ~20 bits, so it is never used as a key: anyone who recorded an exchange
// that depended on it directly could try all million codes offline in under a second. Instead:
//
// 1. Phone and Mac do an ephemeral P-256 key agreement. A passive listener learns nothing.
// 2. They prove they hold the same code one bit at a time, in 20 rounds (the scheme Bluetooth
//    uses for passkey entry). In each round both sides commit to the bit before either reveals
//    anything, so a device in the middle has to guess every bit blind: a 1-in-2^20 chance.
//    Every round's commitment covers both public keys, so the rounds also prove there's no one
//    in the middle of the key agreement.
// 3. The Mac seals the ordinary QR invite (the long random pairing key) under a key derived from
//    the agreement and the whole transcript, and sends it. From then on it is a normal pairing.
//
// The scheme is only sound while a code is used for a single attempt: rounds that pass leak the
// bits they covered. So the Mac retires the code the moment an attempt starts and doesn't
// succeed (wrong code, dropped connection, timeout), and stops after a few failures in a row.
//
// The exchange runs inside TLS with a fixed, public pre-shared key (`PairingCode.credential`).
// That TLS gives framing only, no secrecy; all of the security comes from the steps above.

/// A message of the code-pairing exchange. Wire tag 0x0E.
public enum CodePairingMessage: Sendable, Equatable {
    /// Phone → Mac: opens the exchange with the phone's ephemeral public key (X9.63, 65 bytes).
    case start(publicKey: [UInt8])
    /// Mac → phone: the Mac's ephemeral public key.
    case key(publicKey: [UInt8])
    /// Either way: the commitment for `round` (32 bytes). The phone commits first.
    case commit(round: UInt8, value: [UInt8])
    /// Either way: the nonce that opens this side's commitment for `round` (16 bytes).
    case reveal(round: UInt8, nonce: [UInt8])
    /// Mac → phone after the last round: the pairing invite, sealed with AES-GCM.
    case invite(sealed: [UInt8])
    /// Mac → phone: the attempt is over.
    case failed(CodePairingFailure)
}

public enum CodePairingFailure: UInt8, Sendable, Equatable {
    /// The codes didn't match. The Mac is now showing a new one.
    case wrongCode = 0
    /// The Mac isn't showing a code (pairing closed or expired).
    case notPairing = 1
    /// Too many wrong codes; pairing has to be started again on the Mac.
    case lockedOut = 2
    /// Another phone is entering a code right now.
    case busy = 3
    case unknown = 255
}

public enum PairingCode {
    public static let digits = 6
    /// 10^6 < 2^20, so every 6-digit code fits in 20 bits, one round per bit.
    public static let rounds = 20
    public static let nonceLength = 16
    public static let commitmentLength = 32
    public static let publicKeyLength = 65
    /// Wrong codes in a row before the Mac stops accepting codes until pairing is started again.
    public static let maxFailures = 5

    /// The fixed, public TLS credential for the code exchange. It must never match a real pairing.
    public static let credential = PairingCredential(
        pairingID: UUID(uuidString: "C0DE0000-C0DE-4C0D-8C0D-C0DE00000001")!,
        key: Data(SHA256.hash(data: Data("couchremote.code-pairing.v1.transport".utf8)))
    )

    /// A uniformly random code, "000000"–"999999".
    public static func random() -> String {
        var value: UInt32
        repeat {
            value = 0
            withUnsafeMutableBytes(of: &value) { buffer in
                let status = SecRandomCopyBytes(kSecRandomDefault, buffer.count, buffer.baseAddress!)
                precondition(status == errSecSuccess, "SecRandomCopyBytes failed")
            }
        } while value >= 4_294_000_000 // largest multiple of 10^6 below 2^32: no modulo bias
        return String(format: "%06u", value % 1_000_000)
    }

    /// The number a code stands for, or nil unless it is exactly six ASCII digits.
    public static func value(of code: String) -> UInt32? {
        guard code.count == digits, code.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return UInt32(code)
    }

    static func bit(_ code: UInt32, round: Int) -> UInt8 { UInt8((code >> UInt32(round)) & 1) }

    static func randomNonce() -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: nonceLength)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        precondition(status == errSecSuccess, "SecRandomCopyBytes failed")
        return bytes
    }

    enum Role: UInt8 {
        case phone = 0x50 // "P"
        case mac = 0x4D // "M"
    }

    private static let commitLabel = Array("couchremote.code-pairing.v1.commit".utf8)
    private static let keyLabel = Data("couchremote.code-pairing.v1.invite-key".utf8)

    /// HMAC-SHA256 keyed by the nonce over (role, own key, peer key, round, bit).
    static func commitment(role: Role, own: [UInt8], peer: [UInt8], round: Int, bit: UInt8, nonce: [UInt8]) -> [UInt8] {
        Array(HMAC<SHA256>.authenticationCode(
            for: commitMessage(role: role, own: own, peer: peer, round: round, bit: bit),
            using: SymmetricKey(data: nonce)
        ))
    }

    /// Constant-time check of a commitment against a revealed nonce.
    static func opens(_ value: [UInt8], role: Role, own: [UInt8], peer: [UInt8], round: Int, bit: UInt8, nonce: [UInt8]) -> Bool {
        guard value.count == commitmentLength, nonce.count == nonceLength else { return false }
        return HMAC<SHA256>.isValidAuthenticationCode(
            value,
            authenticating: commitMessage(role: role, own: own, peer: peer, round: round, bit: bit),
            using: SymmetricKey(data: nonce)
        )
    }

    private static func commitMessage(role: Role, own: [UInt8], peer: [UInt8], round: Int, bit: UInt8) -> Data {
        Data(commitLabel + [role.rawValue] + own + peer + [UInt8(round), bit])
    }

    /// The key that seals the invite: HKDF over the shared secret, salted with the transcript.
    static func inviteKey(shared: SharedSecret, transcript: SHA256Digest) -> SymmetricKey {
        shared.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: Data(transcript),
            sharedInfo: keyLabel,
            outputByteCount: 32
        )
    }
}

/// Everything both sides feed into the transcript hash, in the same order.
private struct Transcript {
    private var hasher = SHA256()

    mutating func add(_ bytes: [UInt8]) {
        var length = UInt16(bytes.count).bigEndian
        withUnsafeBytes(of: &length) { hasher.update(bufferPointer: $0) }
        hasher.update(data: bytes)
    }

    func digest() -> SHA256Digest { hasher.finalize() }
}

// MARK: Mac side

/// The Mac's half of one attempt. Pure logic: feed it what arrives, send what it returns.
public struct CodePairingResponder {
    public enum Step: Equatable, Sendable {
        /// Send these and keep going.
        case reply([CodePairingMessage])
        /// The codes matched: send these (the last is the sealed invite). The attempt is over.
        case paired([CodePairingMessage])
        /// The phone holds a different code (or someone is in the middle). Retire the code.
        case wrongCode
        /// Out-of-order or malformed message. Treat it like a wrong code.
        case protocolError
    }

    private enum State {
        case awaitingStart
        case awaitingCommit(round: Int)
        case awaitingReveal(round: Int, phoneCommitment: [UInt8], macNonce: [UInt8])
        case finished
    }

    private let code: UInt32
    private let invite: PairingInvite
    private let privateKey: P256.KeyAgreement.PrivateKey
    private let ownKey: [UInt8]
    private var phoneKey: [UInt8] = []
    private var shared: SharedSecret?
    private var transcript = Transcript()
    private var state = State.awaitingStart

    public init(code: String, invite: PairingInvite) {
        self.init(code: code, invite: invite, privateKey: P256.KeyAgreement.PrivateKey())
    }

    init(code: String, invite: PairingInvite, privateKey: P256.KeyAgreement.PrivateKey) {
        self.code = PairingCode.value(of: code) ?? 0
        self.invite = invite
        self.privateKey = privateKey
        ownKey = Array(privateKey.publicKey.x963Representation)
    }

    public var isFinished: Bool {
        if case .finished = state { return true }
        return false
    }

    public mutating func receive(_ message: CodePairingMessage) -> Step {
        switch (state, message) {
        case (.awaitingStart, .start(let publicKey)):
            guard publicKey.count == PairingCode.publicKeyLength,
                  let phone = try? P256.KeyAgreement.PublicKey(x963Representation: publicKey),
                  let secret = try? privateKey.sharedSecretFromKeyAgreement(with: phone)
            else { return fail(.protocolError) }
            phoneKey = publicKey
            shared = secret
            transcript.add(phoneKey)
            transcript.add(ownKey)
            state = .awaitingCommit(round: 0)
            return .reply([.key(publicKey: ownKey)])

        case (.awaitingCommit(let round), .commit(let r, let value)):
            guard Int(r) == round, value.count == PairingCode.commitmentLength else { return fail(.protocolError) }
            let nonce = PairingCode.randomNonce()
            let mine = PairingCode.commitment(
                role: .mac, own: ownKey, peer: phoneKey, round: round,
                bit: PairingCode.bit(code, round: round), nonce: nonce
            )
            transcript.add(value)
            transcript.add(mine)
            state = .awaitingReveal(round: round, phoneCommitment: value, macNonce: nonce)
            return .reply([.commit(round: r, value: mine)])

        case (.awaitingReveal(let round, let phoneCommitment, let macNonce), .reveal(let r, let nonce)):
            guard Int(r) == round else { return fail(.protocolError) }
            // Open the phone's commitment with *our* bit. If it doesn't open, the phone has a
            // different code; our nonce stays secret, so the phone learns nothing about our bit.
            guard PairingCode.opens(
                phoneCommitment, role: .phone, own: phoneKey, peer: ownKey, round: round,
                bit: PairingCode.bit(code, round: round), nonce: nonce
            ) else { return fail(.wrongCode) }
            transcript.add(nonce)
            transcript.add(macNonce)
            let reveal = CodePairingMessage.reveal(round: r, nonce: macNonce)
            guard round == PairingCode.rounds - 1 else {
                state = .awaitingCommit(round: round + 1)
                return .reply([reveal])
            }
            guard let shared else { return fail(.protocolError) }
            let key = PairingCode.inviteKey(shared: shared, transcript: transcript.digest())
            guard let sealed = try? AES.GCM.seal(Data(invite.url.absoluteString.utf8), using: key).combined else {
                return fail(.protocolError)
            }
            state = .finished
            return .paired([reveal, .invite(sealed: Array(sealed))])

        default:
            return fail(.protocolError)
        }
    }

    private mutating func fail(_ step: Step) -> Step {
        state = .finished
        return step
    }
}

// MARK: Phone side

/// The phone's half of one attempt.
public struct CodePairingInitiator {
    public enum Step: Equatable, Sendable {
        case reply([CodePairingMessage])
        /// Waiting for the Mac; nothing to send.
        case wait
        case paired(PairingInvite)
        /// The Mac's code differs from the one typed (or someone is in the middle).
        case wrongCode
        /// The Mac ended the attempt.
        case failed(CodePairingFailure)
        case protocolError
    }

    private enum State {
        case idle
        case awaitingKey
        case awaitingCommit(round: Int, phoneNonce: [UInt8], phoneCommitment: [UInt8])
        case awaitingReveal(round: Int, macCommitment: [UInt8])
        case awaitingInvite
        case finished
    }

    private let code: UInt32
    private let privateKey: P256.KeyAgreement.PrivateKey
    private let ownKey: [UInt8]
    private var macKey: [UInt8] = []
    private var shared: SharedSecret?
    private var transcript = Transcript()
    private var state = State.idle

    /// Nil unless `code` is exactly six digits.
    public init?(code: String) {
        self.init(code: code, privateKey: P256.KeyAgreement.PrivateKey())
    }

    init?(code: String, privateKey: P256.KeyAgreement.PrivateKey) {
        guard let value = PairingCode.value(of: code) else { return nil }
        self.code = value
        self.privateKey = privateKey
        ownKey = Array(privateKey.publicKey.x963Representation)
    }

    /// The first message to send.
    public mutating func start() -> CodePairingMessage {
        state = .awaitingKey
        return .start(publicKey: ownKey)
    }

    public mutating func receive(_ message: CodePairingMessage) -> Step {
        if case .failed(let reason) = message {
            state = .finished
            return .failed(reason)
        }
        switch (state, message) {
        case (.awaitingKey, .key(let publicKey)):
            guard publicKey.count == PairingCode.publicKeyLength,
                  let mac = try? P256.KeyAgreement.PublicKey(x963Representation: publicKey),
                  let secret = try? privateKey.sharedSecretFromKeyAgreement(with: mac)
            else { return fail(.protocolError) }
            macKey = publicKey
            shared = secret
            transcript.add(ownKey)
            transcript.add(macKey)
            return .reply([commit(round: 0)])

        case (.awaitingCommit(let round, let phoneNonce, let phoneCommitment), .commit(let r, let value)):
            guard Int(r) == round, value.count == PairingCode.commitmentLength else { return fail(.protocolError) }
            transcript.add(phoneCommitment)
            transcript.add(value)
            // Hold on to our nonce for the transcript until the Mac's reveal arrives.
            pendingNonce = phoneNonce
            state = .awaitingReveal(round: round, macCommitment: value)
            return .reply([.reveal(round: r, nonce: phoneNonce)])

        case (.awaitingReveal(let round, let macCommitment), .reveal(let r, let nonce)):
            guard Int(r) == round else { return fail(.protocolError) }
            guard PairingCode.opens(
                macCommitment, role: .mac, own: macKey, peer: ownKey, round: round,
                bit: PairingCode.bit(code, round: round), nonce: nonce
            ) else { return fail(.wrongCode) }
            transcript.add(pendingNonce)
            transcript.add(nonce)
            if round == PairingCode.rounds - 1 {
                state = .awaitingInvite
                return .wait
            }
            return .reply([commit(round: round + 1)])

        case (.awaitingInvite, .invite(let sealed)):
            guard let shared,
                  let box = try? AES.GCM.SealedBox(combined: Data(sealed)),
                  let plain = try? AES.GCM.open(box, using: PairingCode.inviteKey(shared: shared, transcript: transcript.digest())),
                  let url = URL(string: String(decoding: plain, as: UTF8.self)),
                  let invite = PairingInvite(url: url)
            else { return fail(.protocolError) }
            state = .finished
            return .paired(invite)

        default:
            return fail(.protocolError)
        }
    }

    private var pendingNonce: [UInt8] = []

    private mutating func commit(round: Int) -> CodePairingMessage {
        let nonce = PairingCode.randomNonce()
        let value = PairingCode.commitment(
            role: .phone, own: ownKey, peer: macKey, round: round,
            bit: PairingCode.bit(code, round: round), nonce: nonce
        )
        state = .awaitingCommit(round: round, phoneNonce: nonce, phoneCommitment: value)
        return .commit(round: UInt8(round), value: value)
    }

    private mutating func fail(_ step: Step) -> Step {
        state = .finished
        return step
    }
}
