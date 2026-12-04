import CryptoKit
import Foundation
import Testing
@testable import RemoteKit

@Suite struct CodePairingTests {
    private let invite = PairingInvite(
        macID: UUID(), macName: "Studio", pairingID: UUID(), key: PairingInvite.randomKey()
    )

    /// Runs a whole exchange, delivering messages between the two halves.
    private func run(phoneCode: String, macCode: String) -> (phone: CodePairingInitiator.Step, mac: CodePairingResponder.Step) {
        var phone = CodePairingInitiator(code: phoneCode)!
        var mac = CodePairingResponder(code: macCode, invite: invite)
        var toMac = [phone.start()]
        while true {
            var toPhone: [CodePairingMessage] = []
            for message in toMac {
                let step = mac.receive(message)
                switch step {
                case .reply(let out): toPhone += out
                case .paired(let out): toPhone += out
                case .wrongCode, .protocolError:
                    // The real Mac tells the phone, then hangs up.
                    let phoneStep = phone.receive(.failed(.wrongCode))
                    return (phoneStep, step)
                }
                if case .paired = step {
                    var last = CodePairingInitiator.Step.wait
                    for m in toPhone { last = phone.receive(m) }
                    return (last, step)
                }
            }
            toMac = []
            for message in toPhone {
                switch phone.receive(message) {
                case .reply(let out): toMac += out
                case .wait: break
                case let other: return (other, .reply([]))
                }
            }
            if toMac.isEmpty { return (.wait, .reply([])) }
        }
    }

    @Test func matchingCodesDeliverTheInvite() {
        let result = run(phoneCode: "042917", macCode: "042917")
        #expect(result.phone == .paired(invite))
        if case .paired = result.mac {} else { Issue.record("Mac did not finish: \(result.mac)") }
    }

    @Test func aDifferentCodeFails() {
        for wrong in ["042916", "142917", "999999", "000000"] {
            let result = run(phoneCode: wrong, macCode: "042917")
            #expect(result.mac == .wrongCode, "\(wrong)")
            #expect(result.phone == .failed(.wrongCode), "\(wrong)")
        }
    }

    @Test func codesOutsideSixDigitsAreRefused() {
        #expect(CodePairingInitiator(code: "12345") == nil)
        #expect(CodePairingInitiator(code: "1234567") == nil)
        #expect(CodePairingInitiator(code: "12a456") == nil)
        #expect(CodePairingInitiator(code: "١٢٣٤٥٦") == nil) // non-ASCII digits
    }

    @Test func randomCodesAreSixDigits() {
        for _ in 0..<500 {
            let code = PairingCode.random()
            #expect(PairingCode.value(of: code) != nil)
        }
    }

    @Test func everyCodeFitsInTheRounds() {
        #expect(999_999 < 1 << PairingCode.rounds)
    }

    @Test func outOfOrderMessagesAreAProtocolError() {
        var mac = CodePairingResponder(code: "123456", invite: invite)
        #expect(mac.receive(.commit(round: 0, value: [UInt8](repeating: 0, count: 32))) == .protocolError)

        var mac2 = CodePairingResponder(code: "123456", invite: invite)
        var phone = CodePairingInitiator(code: "123456")!
        guard case .reply(let keyMsg) = mac2.receive(phone.start()) else { Issue.record("no key"); return }
        guard case .reply(let commit) = phone.receive(keyMsg[0]) else { Issue.record("no commit"); return }
        guard case .commit(_, let value) = commit[0] else { Issue.record("not a commit"); return }
        // Skipping ahead a round is refused.
        #expect(mac2.receive(.commit(round: 1, value: value)) == .protocolError)
    }

    @Test func aBadPublicKeyIsRefused() {
        var mac = CodePairingResponder(code: "123456", invite: invite)
        #expect(mac.receive(.start(publicKey: [UInt8](repeating: 4, count: 65))) == .protocolError)
    }

    /// A device in the middle runs its own exchange with each side. Without the code it has to
    /// guess every bit; here it learns each of the phone's bits and still can't pass the Mac,
    /// because it must commit to the Mac before learning the Mac's bit, and the codes differ
    /// as soon as it guesses wrong. With the real code it would get through; we check it fails
    /// with a single blind guess, and that what the phone sees never opens the Mac's commitment.
    @Test func someoneInTheMiddleWithoutTheCodeIsCaught() {
        // The attacker talks to the Mac pretending to be a phone, guessing the code.
        let result = run(phoneCode: "555555", macCode: "042917")
        #expect(result.mac == .wrongCode)

        // And a sealed invite meant for one key agreement can't be opened by another.
        var mac = CodePairingResponder(code: "042917", invite: invite)
        var realPhone = CodePairingInitiator(code: "042917")!
        var otherPhone = CodePairingInitiator(code: "042917")!
        _ = otherPhone.start()
        var toMac = [realPhone.start()]
        var sealed: CodePairingMessage?
        loop: while true {
            var toPhone: [CodePairingMessage] = []
            for m in toMac {
                switch mac.receive(m) {
                case .reply(let out): toPhone += out
                case .paired(let out): sealed = out.last; break loop
                default: Issue.record("unexpected"); return
                }
            }
            toMac = []
            for m in toPhone {
                if case .reply(let out) = realPhone.receive(m) { toMac += out }
            }
        }
        guard let sealed else { Issue.record("no invite"); return }
        #expect(otherPhone.receive(sealed) == .protocolError)
    }

    @Test func messagesSurviveTheWire() throws {
        let messages: [CodePairingMessage] = [
            .start(publicKey: [UInt8](repeating: 4, count: 65)),
            .key(publicKey: [UInt8](repeating: 7, count: 65)),
            .commit(round: 19, value: [UInt8](repeating: 1, count: 32)),
            .reveal(round: 3, nonce: [UInt8](repeating: 9, count: 16)),
            .invite(sealed: [1, 2, 3, 4, 5]),
            .failed(.lockedOut),
        ]
        for message in messages {
            #expect(try Message(payload: Message.codePairing(message).encoded()) == .codePairing(message))
        }
        // A reason this build doesn't know still reads as a failure.
        #expect(try Message(payload: [0x0E, 5, 200]) == .codePairing(.failed(.unknown)))
    }

    @Test func thePublicCredentialNeverMatchesARealPairing() {
        var ledger = PairingLedger()
        let invite = ledger.beginPairing(macID: UUID(), macName: "Mac")
        #expect(invite.pairingID != PairingCode.credential.pairingID)
        let proof = HelloProof.make(key: PairingCode.credential.key, deviceID: UUID(), pairingID: PairingCode.credential.pairingID)
        #expect(ledger.authenticate(pairingID: PairingCode.credential.pairingID, deviceID: UUID(), name: "x", proof: proof) == .rejected)
    }
}
