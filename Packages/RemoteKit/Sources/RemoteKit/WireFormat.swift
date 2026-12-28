import Foundation

/// Payload layout: `[tag: u8][fields…]`, integers big-endian, floats as IEEE-754 bit patterns,
/// UUIDs as 16 raw bytes.
///
///     hello      0x00  u8 version, uuid deviceID, uuid pairingID, 32-byte proof, utf8 name (rest)
///     move       0x01  f32 dx, f32 dy
///     button     0x02  u8 button, u8 state
///     click      0x03  u8 button, u8 count
///     scroll     0x04  f32 dx, f32 dy, u8 phase
///     media      0x05  u8 key
///     key        0x06  u8 key, [u8 modifiers]   (modifiers optional: stage-1 payloads still decode)
///     ping       0x07  u64 timestamp
///     pong       0x08  u64 timestamp
///     welcome    0x09  u8 version, uuid macID, utf8 name (rest)
///     macStatus  0x0A  u8 count, count × (u8 key, u8 length, value)   unknown keys are skipped
///                        key 1: u32 sleep-timer seconds remaining
///                        key 2: utf8 version of an available Mac app update
///                        key 3: u8 1 when the Mac app has the Accessibility permission, 0 when not
///     text       0x0B  utf8 (rest)
///     sleepTimer 0x0C  u16 minutes (0 = cancel)
///     disconnect 0x0D  u8 reason
///     codePairing 0x0E u8 kind, then:
///                        0 start   65-byte public key
///                        1 key     65-byte public key
///                        2 commit  u8 round, 32-byte commitment
///                        3 reveal  u8 round, 16-byte nonce
///                        4 invite  sealed box (rest)
///                        5 failed  u8 reason
///     system     0x0F  u8 action                                        (protocol 4)
///     openURL    0x10  utf8 URL (rest, ≤ maxURLBytes)                   (protocol 4)
///     clipboard  0x11  u32 transfer, u16 index, u16 count, raw utf8 part (rest)   (protocol 4)
///     apps       0x12  u8 kind: 0 watch, 1 stop watching, 2 icon + utf8 bundle ID (rest)   (protocol 4)
///     appData    0x13  u8 kind, u32 transfer, u16 index, u16 count, part (rest)   (protocol 4)
///                        kind 0 running / 1 installed: `MacApp.encodeList`; 2 icon: `AppIconData`
///     appAction  0x14  u8 action, utf8 bundle ID (rest)                 (protocol 4)
///     pointer    0x15  u8 kind: 0 size + u8 tenths (10…40), 1 find      (protocol 4)
///     sound      0x16  u8 kind: 0 list, 1 select + u32 device ID         (protocol 4)
///     soundOutputs 0x17 u8 count (≤ 32), then each: u32 device ID, u8 kind, u8 flags (bit 0: current),
///                        u8 name length (≤ 120), utf8 name               (protocol 4)
///     brief      0x18  (no fields)                                      (protocol 5)
///
/// `hello` and `welcome` start with the protocol version so a mismatch can be reported
/// even when the rest of the layout has changed.
///
/// Growing the protocol: add a new tag, append enum values, or add a `macStatus` key. A peer
/// that doesn't know them skips that one message (`WireError.isSkippable`) and carries on.
public enum WireError: Error, Equatable, Sendable {
    case frameTooLarge(Int)
    case emptyFrame
    case unknownTag(UInt8)
    case truncated
    case invalidValue
    case trailingBytes

    /// The frame itself was sound, we just don't understand what's in it: a newer peer using a
    /// message, a value or a field this build doesn't have. Skip the message, keep the link.
    public var isSkippable: Bool {
        switch self {
        case .unknownTag, .invalidValue, .trailingBytes: true
        case .frameTooLarge, .emptyFrame, .truncated: false
        }
    }
}

private enum Tag: UInt8 {
    case hello = 0x00
    case move = 0x01
    case button = 0x02
    case click = 0x03
    case scroll = 0x04
    case media = 0x05
    case key = 0x06
    case ping = 0x07
    case pong = 0x08
    case welcome = 0x09
    case macStatus = 0x0A
    case text = 0x0B
    case sleepTimer = 0x0C
    case disconnect = 0x0D
    case codePairing = 0x0E
    case system = 0x0F
    case openURL = 0x10
    case clipboard = 0x11
    case apps = 0x12
    case appData = 0x13
    case appAction = 0x14
    case pointer = 0x15
    case sound = 0x16
    case soundOutputs = 0x17
    case brief = 0x18
}

private enum SoundKind: UInt8 {
    case list = 0, select = 1
}

private enum AppsRequestKind: UInt8 {
    case watch = 0, stopWatching = 1, icon = 2
}

private enum PointerKind: UInt8 {
    case size = 0, find = 1
}

private enum CodePairingKind: UInt8 {
    case start = 0, key = 1, commit = 2, reveal = 3, invite = 4, failed = 5
}

private enum StatusKey: UInt8 {
    case sleepTimerRemaining = 1
    case updateAvailable = 2
    case accessibility = 3
}

extension Message {
    public static let proofLength = 32

    /// The payload only (no length prefix). Use `Frame.encode` for the wire form.
    public func encoded() -> [UInt8] {
        var w = Writer()
        switch self {
        case .hello(let version, let deviceID, let pairingID, let name, let proof):
            w.u8(Tag.hello.rawValue)
            w.u8(version)
            w.append(deviceID.wireBytes)
            w.append(pairingID.wireBytes)
            w.append(proof.count == Message.proofLength ? proof : [UInt8](repeating: 0, count: Message.proofLength))
            w.append(Array(Message.truncated(name, maxBytes: Message.maxNameLength * 4).utf8))
        case .welcome(let version, let macID, let name):
            w.u8(Tag.welcome.rawValue)
            w.u8(version)
            w.append(macID.wireBytes)
            w.append(Array(Message.truncated(name, maxBytes: Message.maxNameLength * 4).utf8))
        case .move(let dx, let dy):
            w.u8(Tag.move.rawValue)
            w.f32(dx)
            w.f32(dy)
        case .button(let button, let state):
            w.u8(Tag.button.rawValue)
            w.u8(button.rawValue)
            w.u8(state.rawValue)
        case .click(let button, let count):
            w.u8(Tag.click.rawValue)
            w.u8(button.rawValue)
            w.u8(count)
        case .scroll(let dx, let dy, let phase):
            w.u8(Tag.scroll.rawValue)
            w.f32(dx)
            w.f32(dy)
            w.u8(phase.rawValue)
        case .media(let key):
            w.u8(Tag.media.rawValue)
            w.u8(key.rawValue)
        case .key(let key, let modifiers):
            w.u8(Tag.key.rawValue)
            w.u8(key.rawValue)
            w.u8(modifiers.rawValue)
        case .text(let text):
            w.u8(Tag.text.rawValue)
            w.append(Array(Message.truncated(text, maxBytes: Message.maxTextBytes).utf8))
        case .sleepTimer(let minutes):
            w.u8(Tag.sleepTimer.rawValue)
            w.u16(minutes)
        case .macStatus(let status):
            w.u8(Tag.macStatus.rawValue)
            var entries = Writer()
            var count: UInt8 = 0
            if let remaining = status.sleepTimerRemaining {
                entries.u8(StatusKey.sleepTimerRemaining.rawValue)
                entries.u8(4)
                entries.u32(UInt32(clamping: max(0, remaining)))
                count += 1
            }
            if let version = status.updateAvailable {
                let bytes = Array(Message.truncated(version, maxBytes: 32).utf8)
                entries.u8(StatusKey.updateAvailable.rawValue)
                entries.u8(UInt8(bytes.count))
                entries.append(bytes)
                count += 1
            }
            if let accessibility = status.accessibility {
                entries.u8(StatusKey.accessibility.rawValue)
                entries.u8(1)
                entries.u8(accessibility ? 1 : 0)
                count += 1
            }
            w.u8(count)
            w.append(entries.bytes)
        case .disconnect(let reason):
            w.u8(Tag.disconnect.rawValue)
            w.u8(reason.rawValue)
        case .ping(let timestamp):
            w.u8(Tag.ping.rawValue)
            w.u64(timestamp)
        case .pong(let timestamp):
            w.u8(Tag.pong.rawValue)
            w.u64(timestamp)
        case .codePairing(let message):
            w.u8(Tag.codePairing.rawValue)
            switch message {
            case .start(let publicKey):
                w.u8(CodePairingKind.start.rawValue)
                w.append(publicKey)
            case .key(let publicKey):
                w.u8(CodePairingKind.key.rawValue)
                w.append(publicKey)
            case .commit(let round, let value):
                w.u8(CodePairingKind.commit.rawValue)
                w.u8(round)
                w.append(value)
            case .reveal(let round, let nonce):
                w.u8(CodePairingKind.reveal.rawValue)
                w.u8(round)
                w.append(nonce)
            case .invite(let sealed):
                w.u8(CodePairingKind.invite.rawValue)
                w.append(sealed)
            case .failed(let reason):
                w.u8(CodePairingKind.failed.rawValue)
                w.u8(reason.rawValue)
            }
        case .system(let action):
            w.u8(Tag.system.rawValue)
            w.u8(action.rawValue)
        case .openURL(let url):
            w.u8(Tag.openURL.rawValue)
            w.append(Array(Message.truncated(url, maxBytes: Message.maxURLBytes).utf8))
        case .clipboard(let part):
            w.u8(Tag.clipboard.rawValue)
            w.u32(part.transferID)
            w.u16(part.index)
            w.u16(part.count)
            w.append(Array(part.bytes.prefix(Message.maxClipboardPartBytes)))
        case .apps(let request):
            w.u8(Tag.apps.rawValue)
            switch request {
            case .watch: w.u8(AppsRequestKind.watch.rawValue)
            case .stopWatching: w.u8(AppsRequestKind.stopWatching.rawValue)
            case .icon(let bundleID):
                w.u8(AppsRequestKind.icon.rawValue)
                w.append(Array(Message.truncated(bundleID, maxBytes: Message.maxBundleIDBytes).utf8))
            }
        case .appData(let part):
            w.u8(Tag.appData.rawValue)
            w.u8(part.kind.rawValue)
            w.u32(part.transferID)
            w.u16(part.index)
            w.u16(part.count)
            w.append(Array(part.bytes.prefix(Message.maxAppDataPartBytes)))
        case .appAction(let action, let bundleID):
            w.u8(Tag.appAction.rawValue)
            w.u8(action.rawValue)
            w.append(Array(Message.truncated(bundleID, maxBytes: Message.maxBundleIDBytes).utf8))
        case .pointer(let command):
            w.u8(Tag.pointer.rawValue)
            switch command {
            case .size(let tenths):
                w.u8(PointerKind.size.rawValue)
                w.u8(min(max(tenths, Message.pointerSizeRange.lowerBound), Message.pointerSizeRange.upperBound))
            case .find:
                w.u8(PointerKind.find.rawValue)
            }
        case .sound(let command):
            w.u8(Tag.sound.rawValue)
            switch command {
            case .list:
                w.u8(SoundKind.list.rawValue)
            case .select(let id):
                w.u8(SoundKind.select.rawValue)
                w.u32(id)
            }
        case .soundOutputs(let outputs):
            w.u8(Tag.soundOutputs.rawValue)
            var entries = Writer()
            var count: UInt8 = 0
            for output in outputs.prefix(Message.maxSoundOutputs) {
                let name = Array(Message.truncated(output.name, maxBytes: Message.maxSoundOutputNameBytes).utf8)
                // Tag and count, what's in so far, then this one: 7 bytes and its name.
                guard 2 + entries.bytes.count + 7 + name.count <= Frame.maxPayloadLength else { break }
                entries.u32(output.id)
                entries.u8(output.kind.rawValue)
                entries.u8(output.isCurrent ? 1 : 0)
                entries.u8(UInt8(name.count))
                entries.append(name)
                count += 1
            }
            w.u8(count)
            w.append(entries.bytes)
        case .brief:
            w.u8(Tag.brief.rawValue)
        }
        return w.bytes
    }

    public init(payload: [UInt8]) throws(WireError) {
        var r = Reader(payload)
        let rawTag = try r.u8()
        guard let tag = Tag(rawValue: rawTag) else { throw .unknownTag(rawTag) }
        switch tag {
        case .hello:
            let version = try r.u8()
            if !Message.canTalk(toPeerVersion: version) {
                // Too old for us; its layout may differ. Report the version and ignore the rest.
                _ = r.rest()
                self = .hello(protocolVersion: version, deviceID: .zero, pairingID: .zero, name: "", proof: [])
            } else {
                let deviceID = try r.uuid()
                let pairingID = try r.uuid()
                let proof = try r.bytes(Message.proofLength)
                let name = String(decoding: r.rest(), as: UTF8.self)
                self = .hello(protocolVersion: version, deviceID: deviceID, pairingID: pairingID, name: name, proof: proof)
            }
        case .welcome:
            let version = try r.u8()
            if !Message.canTalk(toPeerVersion: version) {
                _ = r.rest()
                self = .welcome(protocolVersion: version, macID: .zero, name: "")
            } else {
                let macID = try r.uuid()
                self = .welcome(protocolVersion: version, macID: macID, name: String(decoding: r.rest(), as: UTF8.self))
            }
        case .move:
            self = try .move(dx: r.f32(), dy: r.f32())
        case .button:
            self = try .button(r.value(MouseButton.self), r.value(ButtonState.self))
        case .click:
            self = try .click(r.value(MouseButton.self), count: r.u8())
        case .scroll:
            self = try .scroll(dx: r.f32(), dy: r.f32(), phase: r.value(ScrollPhase.self))
        case .media:
            self = try .media(r.value(MediaKey.self))
        case .key:
            let key = try r.value(KeyCode.self)
            var modifiers: KeyModifiers = []
            if !r.isAtEnd { modifiers = KeyModifiers(rawValue: try r.u8()) }
            self = .key(key, modifiers: modifiers)
        case .text:
            self = .text(String(decoding: r.rest(), as: UTF8.self))
        case .sleepTimer:
            self = try .sleepTimer(minutes: r.u16())
        case .macStatus:
            var status = MacStatus()
            let count = try r.u8()
            for _ in 0..<count {
                let key = try r.u8()
                let length = Int(try r.u8())
                let value = try r.bytes(length)
                switch StatusKey(rawValue: key) {
                case .sleepTimerRemaining:
                    guard length == 4 else { throw .invalidValue }
                    status.sleepTimerRemaining = Int(value.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) })
                case .updateAvailable:
                    let version = String(decoding: value, as: UTF8.self)
                    status.updateAvailable = version.isEmpty ? nil : version
                case .accessibility:
                    guard length == 1 else { throw .invalidValue }
                    status.accessibility = value[0] != 0
                case nil:
                    break // a newer Mac may send fields we don't know yet
                }
            }
            self = .macStatus(status)
        case .disconnect:
            // A reason we don't know still means "the Mac hung up on purpose".
            self = .disconnect(DisconnectReason(rawValue: try r.u8()) ?? .unknown)
        case .ping:
            self = try .ping(timestamp: r.u64())
        case .pong:
            self = try .pong(timestamp: r.u64())
        case .codePairing:
            switch try r.value(CodePairingKind.self) {
            case .start: self = try .codePairing(.start(publicKey: r.bytes(PairingCode.publicKeyLength)))
            case .key: self = try .codePairing(.key(publicKey: r.bytes(PairingCode.publicKeyLength)))
            case .commit: self = try .codePairing(.commit(round: r.u8(), value: r.bytes(PairingCode.commitmentLength)))
            case .reveal: self = try .codePairing(.reveal(round: r.u8(), nonce: r.bytes(PairingCode.nonceLength)))
            case .invite: self = .codePairing(.invite(sealed: r.rest()))
            case .failed: self = .codePairing(.failed(CodePairingFailure(rawValue: try r.u8()) ?? .unknown))
            }
        case .system:
            self = try .system(r.value(SystemAction.self))
        case .openURL:
            let bytes = r.rest()
            guard !bytes.isEmpty, bytes.count <= Message.maxURLBytes else { throw .invalidValue }
            self = .openURL(String(decoding: bytes, as: UTF8.self))
        case .clipboard:
            let transferID = try r.u32()
            let index = try r.u16()
            let count = try r.u16()
            let bytes = r.rest()
            guard count >= 1, count <= Message.maxClipboardParts, index < count,
                  bytes.count <= Message.maxClipboardPartBytes else { throw .invalidValue }
            self = .clipboard(ClipboardPart(transferID: transferID, index: index, count: count, bytes: bytes))
        case .apps:
            switch try r.value(AppsRequestKind.self) {
            case .watch: self = .apps(.watch)
            case .stopWatching: self = .apps(.stopWatching)
            case .icon: self = try .apps(.icon(bundleID: Self.bundleID(r.rest())))
            }
        case .appData:
            let kind = try r.value(AppDataKind.self)
            let transferID = try r.u32()
            let index = try r.u16()
            let count = try r.u16()
            let bytes = r.rest()
            guard count >= 1, count <= Message.maxAppDataParts, index < count,
                  bytes.count <= Message.maxAppDataPartBytes else { throw .invalidValue }
            self = .appData(AppDataPart(kind: kind, transferID: transferID, index: index, count: count, bytes: bytes))
        case .appAction:
            let action = try r.value(AppAction.self)
            self = try .appAction(action, bundleID: Self.bundleID(r.rest()))
        case .pointer:
            switch try r.value(PointerKind.self) {
            case .size:
                let tenths = try r.u8()
                guard Message.pointerSizeRange.contains(tenths) else { throw .invalidValue }
                self = .pointer(.size(tenths: tenths))
            case .find:
                self = .pointer(.find)
            }
        case .sound:
            switch try r.value(SoundKind.self) {
            case .list: self = .sound(.list)
            case .select: self = .sound(.select(id: try r.u32()))
            }
        case .soundOutputs:
            let count = Int(try r.u8())
            guard count <= Message.maxSoundOutputs else { throw .invalidValue }
            var outputs: [SoundOutput] = []
            for _ in 0..<count {
                let id = try r.u32()
                let kind = SoundOutput.Kind(rawValue: try r.u8()) ?? .other
                let flags = try r.u8()
                let length = Int(try r.u8())
                guard length <= Message.maxSoundOutputNameBytes else { throw .invalidValue }
                let name = String(decoding: try r.bytes(length), as: UTF8.self)
                outputs.append(SoundOutput(id: id, name: name, kind: kind, isCurrent: flags & 1 != 0))
            }
            self = .soundOutputs(outputs)
        case .brief:
            self = .brief
        }
        guard r.isAtEnd else { throw .trailingBytes }
    }
}

extension Message {
    fileprivate static func bundleID(_ bytes: [UInt8]) throws(WireError) -> String {
        guard !bytes.isEmpty, bytes.count <= maxBundleIDBytes else { throw .invalidValue }
        return String(decoding: bytes, as: UTF8.self)
    }
}

extension UUID {
    static let zero = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))

    var wireBytes: [UInt8] { withUnsafeBytes(of: uuid) { Array($0) } }

    init(wireBytes bytes: [UInt8]) {
        var raw: uuid_t = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
        withUnsafeMutableBytes(of: &raw) { $0.copyBytes(from: bytes.prefix(16)) }
        self.init(uuid: raw)
    }
}

private struct Writer {
    var bytes: [UInt8] = []

    mutating func u8(_ v: UInt8) { bytes.append(v) }

    mutating func append(_ v: [UInt8]) { bytes.append(contentsOf: v) }

    mutating func u16(_ v: UInt16) {
        bytes.append(UInt8(truncatingIfNeeded: v >> 8))
        bytes.append(UInt8(truncatingIfNeeded: v))
    }

    mutating func u32(_ v: UInt32) {
        for shift in stride(from: 24, through: 0, by: -8) {
            bytes.append(UInt8(truncatingIfNeeded: v >> UInt32(shift)))
        }
    }

    mutating func u64(_ v: UInt64) {
        for shift in stride(from: 56, through: 0, by: -8) {
            bytes.append(UInt8(truncatingIfNeeded: v >> UInt64(shift)))
        }
    }

    mutating func f32(_ v: Float) { u32(v.bitPattern) }
}

private struct Reader {
    private let bytes: [UInt8]
    private var index = 0

    init(_ bytes: [UInt8]) { self.bytes = bytes }

    var isAtEnd: Bool { index == bytes.count }

    mutating func u8() throws(WireError) -> UInt8 {
        guard index < bytes.count else { throw .truncated }
        defer { index += 1 }
        return bytes[index]
    }

    mutating func u16() throws(WireError) -> UInt16 {
        let high = UInt16(try u8())
        let low = UInt16(try u8())
        return (high << 8) | low
    }

    mutating func u32() throws(WireError) -> UInt32 {
        var v: UInt32 = 0
        for _ in 0..<4 { v = (v << 8) | UInt32(try u8()) }
        return v
    }

    mutating func u64() throws(WireError) -> UInt64 {
        var v: UInt64 = 0
        for _ in 0..<8 { v = (v << 8) | UInt64(try u8()) }
        return v
    }

    /// NaN and infinity are never valid motion; the message is skipped, the link kept.
    mutating func f32() throws(WireError) -> Float {
        let value = Float(bitPattern: try u32())
        guard value.isFinite else { throw .invalidValue }
        return value
    }

    mutating func bytes(_ count: Int) throws(WireError) -> [UInt8] {
        guard bytes.count - index >= count else { throw .truncated }
        defer { index += count }
        return Array(bytes[index..<(index + count)])
    }

    mutating func uuid() throws(WireError) -> UUID {
        UUID(wireBytes: try bytes(16))
    }

    mutating func value<E: RawRepresentable>(_: E.Type) throws(WireError) -> E where E.RawValue == UInt8 {
        guard let v = E(rawValue: try u8()) else { throw .invalidValue }
        return v
    }

    mutating func rest() -> [UInt8] {
        defer { index = bytes.count }
        return Array(bytes[index...])
    }
}
