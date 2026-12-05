import Foundation
import Testing
@testable import RemoteKit

/// Throws hostile and corrupted bytes at the decoders: a device on the same Wi-Fi can send
/// anything. Nothing here may crash; anything that decodes must survive a re-encode.
@Suite struct FuzzTests {
    private struct SplitMix: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    private static let seeds: [Message] = [
        .hello(protocolVersion: 3, deviceID: UUID(), pairingID: UUID(), name: "Phone", proof: Array(repeating: 7, count: 32)),
        .welcome(protocolVersion: 3, macID: UUID(), name: "Mac 💻"),
        .move(dx: 1.5, dy: -2), .button(.left, .down), .click(.right, count: 2),
        .scroll(dx: 0, dy: 4, phase: .changed), .media(.volumeUp),
        .key(.w, modifiers: [.command, .shift]), .text("héllo 👋"), .sleepTimer(minutes: 30),
        .macStatus(MacStatus(sleepTimerRemaining: 90)), .disconnect(.forgotten),
        .ping(timestamp: 42), .pong(timestamp: 42),
        .codePairing(.start(publicKey: Array(repeating: 4, count: PairingCode.publicKeyLength))),
        .codePairing(.commit(round: 3, value: Array(repeating: 1, count: 32))),
        .codePairing(.failed(.wrongCode)),
        .system(.lockScreen), .openURL("https://example.com/path?q=1"),
        .clipboard(ClipboardPart(transferID: 9, index: 1, count: 3, bytes: Array("part ✂️".utf8))),
        .apps(.icon(bundleID: "com.apple.TV")), .appAction(.quit, bundleID: "com.apple.Music"),
        .pointer(.size(tenths: 20)), .pointer(.find),
        .sound(.list), .sound(.select(id: 7)),
        .soundOutputs([SoundOutput(id: 1, name: "Speakers", kind: .builtIn, isCurrent: true)]),
        .appData(AppDataPart(kind: .installed, transferID: 5, index: 0, count: 2, bytes: Array(repeating: 7, count: 40))),
    ]

    private func bytes(_ count: Int, _ rng: inout SplitMix) -> [UInt8] {
        (0..<count).map { _ in UInt8.random(in: .min ... .max, using: &rng) }
    }

    /// NaN never equals itself, so compare re-encoded bytes instead of values.
    private func assertStable(_ message: Message) throws {
        let again = try Message(payload: message.encoded())
        #expect(again.encoded() == message.encoded())
    }

    @Test func randomPayloadsNeverCrash() throws {
        var rng = SplitMix(state: 1)
        var decoded = 0
        for _ in 0..<200_000 {
            let payload = bytes(Int.random(in: 0...80, using: &rng), &rng)
            if let message = try? Message(payload: payload) {
                decoded += 1
                try assertStable(message)
            }
        }
        #expect(decoded > 0)
    }

    @Test func mutatedMessagesNeverCrash() throws {
        var rng = SplitMix(state: 2)
        for seed in Self.seeds {
            let original = seed.encoded()
            for _ in 0..<20_000 {
                var payload = original
                switch Int.random(in: 0..<4, using: &rng) {
                case 0 where !payload.isEmpty:
                    payload[Int.random(in: 0..<payload.count, using: &rng)] = UInt8.random(in: .min ... .max, using: &rng)
                case 1 where !payload.isEmpty:
                    payload.removeLast(Int.random(in: 1...payload.count, using: &rng))
                case 2:
                    payload += bytes(Int.random(in: 1...40, using: &rng), &rng)
                default:
                    for _ in 0..<3 where !payload.isEmpty {
                        payload[Int.random(in: 0..<payload.count, using: &rng)] ^= 0xFF
                    }
                }
                if let message = try? Message(payload: payload) { try assertStable(message) }
            }
        }
    }

    /// A stream of valid frames, garbage and odd chunk sizes: the decoder either yields
    /// messages or throws (and the caller drops the connection). It never crashes or grows
    /// without bound.
    @Test func streamsInRandomChunksNeverCrash() {
        var rng = SplitMix(state: 3)
        for _ in 0..<2_000 {
            var stream: [UInt8] = []
            for _ in 0..<Int.random(in: 1...30, using: &rng) {
                if Bool.random(using: &rng) {
                    stream += Frame.encode(Self.seeds.randomElement(using: &rng)!)
                } else {
                    stream += bytes(Int.random(in: 1...50, using: &rng), &rng)
                }
            }
            var decoder = FrameDecoder()
            var index = 0
            streaming: while index < stream.count {
                let size = min(Int.random(in: 1...64, using: &rng), stream.count - index)
                decoder.append(Array(stream[index..<(index + size)]))
                index += size
                while true {
                    do {
                        guard try decoder.next() != nil else { break }
                    } catch {
                        break streaming
                    }
                }
            }
        }
    }

    @Test func validStreamDecodesInAnyChunking() throws {
        var rng = SplitMix(state: 4)
        let messages = (0..<500).map { _ in Self.seeds.randomElement(using: &rng)! }
        let stream = messages.flatMap(Frame.encode)
        var decoder = FrameDecoder()
        var out: [Message] = []
        var index = 0
        while index < stream.count {
            let size = min(Int.random(in: 1...7, using: &rng), stream.count - index)
            decoder.append(Array(stream[index..<(index + size)]))
            index += size
            while let message = try decoder.next() { out.append(message) }
        }
        #expect(out.count == messages.count)
        #expect(zip(out, messages).allSatisfy { $0.encoded() == $1.encoded() })
    }

    @Test(arguments: [Float.nan, .infinity, -.infinity, .signalingNaN])
    func nonFiniteMotionIsSkipped(_ bad: Float) throws {
        for message in [Message.move(dx: bad, dy: 1), .move(dx: 1, dy: bad),
                        .scroll(dx: bad, dy: 0, phase: .changed), .scroll(dx: 0, dy: bad, phase: .began)] {
            #expect(throws: WireError.invalidValue) { try Message(payload: message.encoded()) }
            // In a stream it is skipped and the next message still arrives.
            var decoder = FrameDecoder()
            decoder.append(Frame.encode(message) + Frame.encode(.ping(timestamp: 7)))
            #expect(try decoder.next() == .ping(timestamp: 7))
        }
    }

    /// The Mac's side of code pairing fed random protocol messages in random order.
    @Test func codePairingResponderSurvivesGarbage() throws {
        var rng = SplitMix(state: 5)
        for _ in 0..<3_000 {
            var responder = CodePairingResponder(code: "123456", invite: PairingInvite(macID: UUID(), macName: "Mac", pairingID: UUID(), key: Data(repeating: 9, count: 32)))
            for _ in 0..<Int.random(in: 1...30, using: &rng) {
                let message: CodePairingMessage
                switch Int.random(in: 0..<5, using: &rng) {
                case 0: message = .start(publicKey: bytes(PairingCode.publicKeyLength, &rng))
                case 1: message = .key(publicKey: bytes(PairingCode.publicKeyLength, &rng))
                case 2: message = .commit(round: UInt8.random(in: 0...25, using: &rng), value: bytes(32, &rng))
                case 3: message = .reveal(round: UInt8.random(in: 0...25, using: &rng), nonce: bytes(16, &rng))
                default: message = .failed(.wrongCode)
                }
                let step = responder.receive(message)
                if case .paired = step { Issue.record("random messages paired"); return }
                if case .protocolError = step { break }
                if case .wrongCode = step { break }
            }
        }
    }
}
