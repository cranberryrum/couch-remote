import Foundation
import Testing
@testable import RemoteKit

private let deviceID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
private let pairingID = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
private let macID = UUID(uuidString: "01234567-89AB-CDEF-0123-456789ABCDEF")!
private let proof = (0..<32).map { UInt8($0) }

private let samples: [Message] = [
    .hello(protocolVersion: Message.protocolVersion, deviceID: deviceID, pairingID: pairingID, name: "Aditya's iPhone", proof: proof),
    .hello(protocolVersion: Message.protocolVersion, deviceID: deviceID, pairingID: pairingID, name: "", proof: proof),
    .welcome(protocolVersion: Message.protocolVersion, macID: macID, name: "Work MacBook 💼"),
    .move(dx: 3.5, dy: -12.25),
    .move(dx: 0, dy: 0),
    .button(.left, .down),
    .button(.right, .up),
    .click(.left, count: 1),
    .click(.left, count: 2),
    .click(.right, count: 1),
    .scroll(dx: 0, dy: -40.5, phase: .began),
    .scroll(dx: 1, dy: 2, phase: .changed),
    .scroll(dx: 0, dy: 0, phase: .ended),
    .scroll(dx: 0, dy: 9, phase: .momentumBegan),
    .scroll(dx: 0, dy: 3, phase: .momentumChanged),
    .scroll(dx: 0, dy: 0, phase: .momentumEnded),
    .media(.playPause), .media(.next), .media(.previous), .media(.volumeUp), .media(.volumeDown),
    .media(.brightnessUp), .media(.brightnessDown),
    .key(.arrowLeft), .key(.arrowRight), .key(.space),
    .key(.return), .key(.backspace), .key(.escape), .key(.tab, modifiers: [.control, .shift]),
    .key(.arrowUp), .key(.arrowDown), .key(.f), .key(.t, modifiers: .command),
    .key(.w, modifiers: [.command, .shift, .control, .option]),
    .key(.equal, modifiers: .command), .key(.minus, modifiers: .command), .key(.zero, modifiers: .command),
    .key(.v, modifiers: .command),
    .text("hello"), .text("émoji 👨‍👩‍👧‍👦 日本語"), .text(""),
    .sleepTimer(minutes: 0), .sleepTimer(minutes: 45), .sleepTimer(minutes: .max),
    .macStatus(MacStatus()), .macStatus(MacStatus(sleepTimerRemaining: 0)),
    .macStatus(MacStatus(sleepTimerRemaining: 5400)),
    .disconnect(.userRequested), .disconnect(.replaced), .disconnect(.forgotten),
    .disconnect(.serverStopped), .disconnect(.macSleeping), .disconnect(.versionMismatch),
    .disconnect(.unauthorized),
    .ping(timestamp: 0),
    .ping(timestamp: UInt64.max),
    .pong(timestamp: 0x0102_0304_0506_0708),
    .system(.sleep), .system(.displayOff), .system(.lockScreen), .system(.restart), .system(.shutDown),
    .openURL("https://example.com/a?b=c#d"), .openURL("https://例え.jp/パス"),
    .clipboard(ClipboardPart(transferID: 7, index: 0, count: 1, bytes: [])),
    .clipboard(ClipboardPart(transferID: .max, index: 2, count: 3, bytes: Array("héllo".utf8))),
    .apps(.watch), .apps(.stopWatching), .apps(.icon(bundleID: "com.apple.Safari")),
    .appData(AppDataPart(kind: .icon, transferID: 3, index: 0, count: 1, bytes: [])),
    .appData(AppDataPart(kind: .running, transferID: .max, index: 4, count: 5, bytes: [1, 2, 3])),
    .appAction(.open, bundleID: "com.apple.Music"), .appAction(.quit, bundleID: "org.mozilla.firefox"),
    .pointer(.size(tenths: 10)), .pointer(.size(tenths: 40)), .pointer(.find),
    .sound(.list), .sound(.select(id: 0)), .sound(.select(id: .max)),
    .soundOutputs([]),
    .soundOutputs([SoundOutput(id: 73, name: "MacBook Pro Speakers", kind: .builtIn, isCurrent: true),
                   SoundOutput(id: 91, name: "Aditya's AirPods Pro", kind: .bluetooth, isCurrent: false),
                   SoundOutput(id: 4, name: "LG UltraFine 🎵", kind: .display, isCurrent: false)]),
    .brief,
]

@Suite struct WireFormatTests {
    @Test(arguments: samples)
    func payloadRoundTrips(message: Message) throws {
        #expect(try Message(payload: message.encoded()) == message)
    }

    @Test(arguments: samples)
    func frameRoundTrips(message: Message) throws {
        var decoder = FrameDecoder()
        decoder.append(Frame.encode(message))
        #expect(try decoder.next() == message)
        #expect(try decoder.next() == nil)
    }

    @Test func moveFrameIsCompact() {
        // 4-byte length + tag + 2 × f32
        #expect(Frame.encode(.move(dx: 1, dy: 2)).count == 13)
    }

    @Test func framesAreBigEndianLengthPrefixed() {
        #expect(Frame.encode(.media(.next)) == [0, 0, 0, 2, 0x05, 0x01])
    }

    // MARK: Stability of the stage-1 wire format

    @Test func stage1RawValuesAreUnchanged() {
        #expect(KeyCode.arrowLeft.rawValue == 0 && KeyCode.arrowRight.rawValue == 1 && KeyCode.space.rawValue == 2)
        #expect(MediaKey.playPause.rawValue == 0 && MediaKey.volumeDown.rawValue == 4)
        #expect(ScrollPhase.began.rawValue == 0 && ScrollPhase.momentumEnded.rawValue == 5)
        #expect(MouseButton.left.rawValue == 0 && MouseButton.right.rawValue == 1)
        #expect(ButtonState.up.rawValue == 0 && ButtonState.down.rawValue == 1)
    }

    @Test func valuesAddedLaterAreAppendedNotRenumbered() {
        #expect(MediaKey.brightnessUp.rawValue == 5 && MediaKey.brightnessDown.rawValue == 6)
        #expect(KeyCode.equal.rawValue == 17 && KeyCode.minus.rawValue == 18 && KeyCode.zero.rawValue == 19)
        #expect(KeyCode.w.rawValue == 16) // last value from before zoom was added
        #expect(KeyCode.v.rawValue == 20)
        #expect(KeyCode.a.rawValue == 21 && KeyCode.z.rawValue == 37)
    }

    @Test func protocolVersionIsBumpedForAppendedValues() {
        #expect(Message.protocolVersion == 5)
        #expect(Message.minimumPeerVersion == 3) // v3 and v4 apps keep working with v5 ones
    }

    @Test func briefIsOneByte() throws {
        #expect(Message.brief.encoded() == [0x18])
        #expect(try Message(payload: [0x18]) == .brief)
    }

    @Test func muteFallsBackToMForOlderMacs() {
        #expect(MediaKey.mute.rawValue == 7)
        #expect(Message.media(.mute).encoded() == [0x05, 7])
        #expect(Message.media(.mute).adapted(toPeerVersion: 4) == .key(.m, modifiers: []))
        #expect(Message.media(.mute).adapted(toPeerVersion: nil) == .key(.m, modifiers: []))
        #expect(Message.media(.mute).adapted(toPeerVersion: 5) == .media(.mute))
        #expect(Message.media(.playPause).adapted(toPeerVersion: 4) == .media(.playPause))
    }

    @Test func protocol4RawValuesAreFixed() {
        #expect(SystemAction.sleep.rawValue == 0 && SystemAction.displayOff.rawValue == 1)
        #expect(SystemAction.lockScreen.rawValue == 2 && SystemAction.restart.rawValue == 3)
        #expect(SystemAction.shutDown.rawValue == 4)
        #expect(Message.system(.sleep).encoded() == [0x0F, 0])
        #expect(Message.openURL("a").encoded() == [0x10, 0x61])
        #expect(Message.clipboard(ClipboardPart(transferID: 1, index: 0, count: 1, bytes: [0x61])).encoded()
                == [0x11, 0, 0, 0, 1, 0, 0, 0, 1, 0x61])
    }

    @Test func macActionsNeedAProtocol4Mac() {
        #expect(!Message.peerHasMacActions(nil))
        #expect(!Message.peerHasMacActions(3))
        #expect(Message.peerHasMacActions(4))
        #expect(Message.peerHasMacActions(9))
    }

    @Test func aV3MacSkipsV4MessagesAndKeepsTheLink() throws {
        // What a v3 build sees: an unknown tag it can skip, then the next message as usual.
        #expect(WireError.unknownTag(0x0F).isSkippable)
    }

    @Test func stage1KeyPayloadWithoutModifiersStillDecodes() throws {
        #expect(try Message(payload: [0x06, 0x01]) == .key(.arrowRight, modifiers: []))
    }

    // MARK: Version handshake

    @Test func helloFromTooOldAPeerDecodesToJustItsVersion() throws {
        // An old layout we no longer read: version byte followed by something else.
        let decoded = try Message(payload: [0x00, 1, 1, 2, 3, 4, 5])
        #expect(decoded == .hello(protocolVersion: 1, deviceID: .zero, pairingID: .zero, name: "", proof: []))
    }

    @Test func helloAndWelcomeFromANewerPeerDecodeInFull() throws {
        // The layout of hello/welcome is frozen from v3 up, so a v9 peer is read normally.
        let hello = Message.hello(protocolVersion: 9, deviceID: deviceID, pairingID: pairingID, name: "New iPhone", proof: proof)
        #expect(try Message(payload: hello.encoded()) == hello)
        let welcome = Message.welcome(protocolVersion: 9, macID: macID, name: "New Mac")
        #expect(try Message(payload: welcome.encoded()) == welcome)
    }

    @Test func newerPeersAreAcceptedAndOlderOnesAreNot() {
        #expect(Message.canTalk(toPeerVersion: Message.protocolVersion))
        #expect(Message.canTalk(toPeerVersion: 200))
        #expect(!Message.canTalk(toPeerVersion: Message.minimumPeerVersion - 1))
        #expect(Message.minimumPeerVersion <= Message.protocolVersion)
    }

    @Test func welcomeFromTooOldAPeerDecodesToJustItsVersion() throws {
        let decoded = try Message(payload: [0x09, 1])
        #expect(decoded == .welcome(protocolVersion: 1, macID: .zero, name: ""))
    }

    // MARK: macStatus is extensible

    @Test func macStatusSkipsUnknownEntries() throws {
        // count 2: unknown key 9 (2 bytes), then key 1 = 600 s
        let payload: [UInt8] = [0x0A, 2, 9, 2, 0xAA, 0xBB, 1, 4, 0, 0, 0x02, 0x58]
        #expect(try Message(payload: payload) == .macStatus(MacStatus(sleepTimerRemaining: 600)))
    }

    @Test func macStatusWithBadKnownLengthThrows() {
        #expect(throws: WireError.invalidValue) { try Message(payload: [0x0A, 1, 1, 2, 0, 0]) }
    }

    @Test func macStatusCarriesAnAvailableUpdate() throws {
        let status = MacStatus(sleepTimerRemaining: 90, updateAvailable: "0.4.0")
        #expect(try Message(payload: Message.macStatus(status).encoded()) == .macStatus(status))
        let none = MacStatus()
        #expect(try Message(payload: Message.macStatus(none).encoded()) == .macStatus(none))
    }

    @Test func macStatusSaysWhetherInputWorks() throws {
        #expect(Message.macStatus(MacStatus(accessibility: false)).encoded() == [0x0A, 1, 3, 1, 0])
        for status in [MacStatus(accessibility: true), MacStatus(sleepTimerRemaining: 5, updateAvailable: "0.5.0", accessibility: false)] {
            #expect(try Message(payload: Message.macStatus(status).encoded()) == .macStatus(status))
        }
        // Macs up to 0.4.0 don't say: that must not read as "off".
        guard case .macStatus(let old) = try Message(payload: [0x0A, 0]) else {
            Issue.record("not a status")
            return
        }
        #expect(old.accessibility == nil)
        #expect(throws: WireError.invalidValue) { try Message(payload: [0x0A, 1, 3, 2, 0, 0]) }
    }

    // MARK: Messages from a newer peer

    @Test func decoderSkipsMessagesItCannotDecodeAndKeepsGoing() throws {
        func frame(_ payload: [UInt8]) -> [UInt8] { [0, 0, 0, UInt8(payload.count)] + payload }
        var decoder = FrameDecoder()
        decoder.append(Frame.encode(.ping(timestamp: 1)))
        decoder.append(frame([0x7F, 1, 2, 3]))       // a message type that doesn't exist yet
        decoder.append(frame([0x06, 0xEE, 0x01]))    // a key that doesn't exist yet
        decoder.append(frame([0x05, 0x00, 0x09]))    // a known message with an extra field
        decoder.append(Frame.encode(.media(.playPause)))
        #expect(try decoder.next() == .ping(timestamp: 1))
        #expect(try decoder.next() == .media(.playPause))
        #expect(try decoder.next() == nil)
    }

    @Test func decoderStillRejectsACorruptStream() {
        var decoder = FrameDecoder()
        decoder.append([0, 0, 0, 3, 0x01, 0, 0]) // a move that is cut short
        #expect(throws: WireError.truncated) { try decoder.next() }
    }

    @Test func unknownDisconnectReasonStillMeansTheMacHungUp() throws {
        #expect(try Message(payload: [0x0D, 0xEE]) == .disconnect(.unknown))
    }

    // MARK: Mac actions (protocol 4)

    @Test func unknownSystemActionIsSkippable() {
        #expect(throws: WireError.invalidValue) { try Message(payload: [0x0F, 0xEE]) }
    }

    @Test func openURLMustBeNonEmptyAndShort() {
        #expect(throws: WireError.invalidValue) { try Message(payload: [0x10]) }
        let long = [UInt8(0x10)] + Array(repeating: UInt8(ascii: "a"), count: Message.maxURLBytes + 1)
        #expect(throws: WireError.invalidValue) { try Message(payload: long) }
    }

    @Test func clipboardPartsWithImpossibleNumbersAreRejected() {
        func part(index: UInt16, count: UInt16, size: Int = 1) -> [UInt8] {
            [0x11, 0, 0, 0, 1, UInt8(index >> 8), UInt8(index & 0xFF), UInt8(count >> 8), UInt8(count & 0xFF)]
                + Array(repeating: 0x61, count: size)
        }
        #expect(throws: WireError.invalidValue) { try Message(payload: part(index: 0, count: 0)) }
        #expect(throws: WireError.invalidValue) { try Message(payload: part(index: 3, count: 3)) }
        #expect(throws: WireError.invalidValue) { try Message(payload: part(index: 0, count: UInt16(Message.maxClipboardParts + 1))) }
        #expect(throws: WireError.invalidValue) { try Message(payload: part(index: 0, count: 1, size: Message.maxClipboardPartBytes + 1)) }
        #expect(throws: WireError.truncated) { try Message(payload: [0x11, 0, 0, 0, 1, 0]) }
    }

    @Test func clipboardRoundTripsThroughFramesAndTheAssembler() throws {
        // Multi-byte characters land on part boundaries; only the joined bytes are decoded.
        let text = String(repeating: "héllo 👨‍👩‍👧‍👦 日本語 ", count: 300)
        let messages = try #require(Message.clipboardMessages(for: text, transferID: 42))
        #expect(messages.count > 1)
        var decoder = FrameDecoder()
        var assembler = ClipboardAssembler()
        var result: String?
        for message in messages {
            let frame = Frame.encode(message)
            #expect(frame.count <= 4 + Frame.maxPayloadLength)
            decoder.append(frame)
            guard case .clipboard(let part) = try decoder.next() else { Issue.record("expected clipboard"); return }
            #expect(result == nil)
            result = assembler.add(part)
        }
        #expect(result == text)
    }

    @Test func clipboardLimits() throws {
        #expect(Message.clipboardMessages(for: String(repeating: "a", count: Message.maxClipboardBytes + 1), transferID: 1) == nil)
        let full = try #require(Message.clipboardMessages(for: String(repeating: "a", count: Message.maxClipboardBytes), transferID: 1))
        #expect(full.count == Message.maxClipboardParts)
        #expect(Message.clipboardMessages(for: "", transferID: 1)?.count == 1)
    }

    @Test func assemblerDropsAnIncompleteOrMixedCopy() throws {
        let a = try #require(Message.clipboardMessages(for: String(repeating: "a", count: 2500), transferID: 1))
        let b = try #require(Message.clipboardMessages(for: "b", transferID: 2))
        func part(_ m: Message) -> ClipboardPart { if case .clipboard(let p) = m { p } else { fatalError() } }
        var assembler = ClipboardAssembler()

        // A gap (part 1 lost) drops the copy, and the rest of it is ignored.
        #expect(assembler.add(part(a[0])) == nil)
        #expect(assembler.add(part(a[2])) == nil)
        // A new copy starts cleanly afterwards.
        #expect(assembler.add(part(b[0])) == "b")

        // A part from another copy in the middle drops the first one.
        #expect(assembler.add(part(a[0])) == nil)
        var stray = part(b[0]); stray.index = 1; stray.count = 3
        #expect(assembler.add(stray) == nil)
        #expect(assembler.add(part(a[1])) == nil)
        #expect(assembler.add(part(a[2])) == nil)

        // reset() drops a copy in progress.
        #expect(assembler.add(part(a[0])) == nil)
        assembler.reset()
        #expect(assembler.add(part(a[1])) == nil)
        #expect(assembler.add(part(a[2])) == nil)
    }

    // MARK: App launcher

    @Test func appMessagesEncodeAsDocumented() {
        #expect(Message.apps(.watch).encoded() == [0x12, 0])
        #expect(Message.apps(.icon(bundleID: "a.b")).encoded() == [0x12, 2, 0x61, 0x2E, 0x62])
        #expect(Message.appAction(.hide, bundleID: "a").encoded() == [0x14, 1, 0x61])
        #expect(Message.appData(AppDataPart(kind: .installed, transferID: 1, index: 0, count: 1, bytes: [9])).encoded()
                == [0x13, 1, 0, 0, 0, 1, 0, 0, 0, 1, 9])
        #expect(AppAction.allCases.map(\.rawValue) == [0, 1, 2])
        #expect(AppDataKind.allCases.map(\.rawValue) == [0, 1, 2])
    }

    @Test func appMessagesRejectImpossibleValues() {
        #expect(throws: WireError.invalidValue) { try Message(payload: [0x12, 2]) }       // icon without a bundle ID
        #expect(throws: WireError.invalidValue) { try Message(payload: [0x12, 9]) }       // unknown request
        #expect(throws: WireError.invalidValue) { try Message(payload: [0x14, 0]) }       // action without a bundle ID
        #expect(throws: WireError.invalidValue) { try Message(payload: [0x14, 7, 0x61]) } // unknown action
        #expect(throws: WireError.invalidValue) {
            try Message(payload: [0x12, 2] + Array(repeating: 0x61, count: Message.maxBundleIDBytes + 1))
        }
        #expect(throws: WireError.invalidValue) { try Message(payload: [0x13, 0, 0, 0, 0, 1, 0, 1, 0, 1]) } // index ≥ count
        #expect(throws: WireError.invalidValue) { try Message(payload: [0x13, 5, 0, 0, 0, 1, 0, 0, 0, 1]) } // unknown kind
    }

    @Test func soundMessagesEncodeAsDocumented() {
        #expect(Message.sound(.list).encoded() == [0x16, 0])
        #expect(Message.sound(.select(id: 0x0102_0304)).encoded() == [0x16, 1, 1, 2, 3, 4])
        #expect(Message.soundOutputs([SoundOutput(id: 5, name: "TV", kind: .display, isCurrent: true)]).encoded()
                == [0x17, 1, 0, 0, 0, 5, 3, 1, 2, 0x54, 0x56])
    }

    @Test func soundOutputsKeepUnknownKindsAndCapTheList() throws {
        // A kind a newer Mac knows reads as "other" instead of dropping the list.
        #expect(try Message(payload: [0x17, 1, 0, 0, 0, 9, 200, 0, 1, 0x41])
                == .soundOutputs([SoundOutput(id: 9, name: "A", kind: .other, isCurrent: false)]))
        let many = (0..<40).map { SoundOutput(id: UInt32($0), name: "Out \($0)", kind: .usb, isCurrent: false) }
        guard case .soundOutputs(let decoded) = try Message(payload: Message.soundOutputs(many).encoded()) else {
            Issue.record("not a sound list")
            return
        }
        #expect(decoded.count == Message.maxSoundOutputs)
        #expect(throws: WireError.self) { try Message(payload: [0x17, 33]) }
    }

    @Test func longSoundListFitsInOneFrame() throws {
        let long = (0..<32).map {
            SoundOutput(id: UInt32($0), name: String(repeating: "é", count: 80), kind: .usb, isCurrent: $0 == 0)
        }
        var decoder = FrameDecoder()
        decoder.append(Frame.encode(.soundOutputs(long)))
        guard case .soundOutputs(let kept) = try decoder.next() else {
            Issue.record("not a sound list")
            return
        }
        #expect(kept.count == 8) // (1024 - 2) / (7 + 120)
        #expect(kept.first?.isCurrent == true)
    }

    /// Macs up to 0.4.0 don't cut the list: the iPhone app has to take the longest they can send.
    @Test func phoneAcceptsTheLongSoundListOfAnOlderMac() throws {
        let name = [UInt8](repeating: 0x41, count: 120)
        var payload: [UInt8] = [0x17, 32]
        for id in 0..<32 { payload += [0, 0, 0, UInt8(id), 0, 0, 120] + name }
        let frame = [0, 0, UInt8(payload.count >> 8), UInt8(payload.count & 0xFF)] + payload

        var phone = FrameDecoder(maxPayloadLength: Frame.maxPayloadLengthFromMac)
        phone.append(frame)
        guard case .soundOutputs(let outputs) = try phone.next() else {
            Issue.record("not a sound list")
            return
        }
        #expect(outputs.count == 32)

        var other = FrameDecoder()
        other.append(frame)
        #expect(throws: WireError.frameTooLarge(payload.count)) { try other.next() }
    }

    @Test func pointerMessagesEncodeAsDocumented() {
        #expect(Message.pointer(.size(tenths: 25)).encoded() == [0x15, 0, 25])
        #expect(Message.pointer(.find).encoded() == [0x15, 1])
        // Out-of-range sizes are clamped when sent and refused when received.
        #expect(Message.pointer(.size(tenths: 99)).encoded() == [0x15, 0, 40])
        #expect(throws: WireError.invalidValue) { try Message(payload: [0x15, 0, 9]) }
        #expect(throws: WireError.invalidValue) { try Message(payload: [0x15, 0, 41]) }
        #expect(throws: WireError.invalidValue) { try Message(payload: [0x15, 2]) }
    }

    @Test func appListRoundTrips() throws {
        let apps = [
            MacApp(bundleID: "com.apple.Safari", name: "Safari", isActive: true),
            MacApp(bundleID: "com.spotify.client", name: "Spotify", isHidden: true),
            MacApp(bundleID: "jp.example.アプリ", name: "アプリ 🎬"),
        ]
        #expect(MacApp.decodeList(MacApp.encodeList(apps)) == apps)
        #expect(MacApp.decodeList(MacApp.encodeList([])) == [])
        var bytes = MacApp.encodeList(apps)
        bytes.removeLast()
        #expect(MacApp.decodeList(bytes) == nil)
        #expect(MacApp.decodeList(MacApp.encodeList(apps) + [0]) == nil)
        #expect(MacApp.decodeList([0, 1, 0, 0, 0]) == nil) // empty bundle ID
    }

    @Test func appDataRoundTripsThroughFramesAndTheAssembler() throws {
        let png = (0..<4321).map { UInt8(truncatingIfNeeded: $0) }
        let icon = AppIconData.encode(bundleID: "com.apple.Safari", png: png)
        let list = MacApp.encodeList([MacApp(bundleID: "a.b", name: "A")])
        var stream: [UInt8] = []
        for message in try #require(Message.appDataMessages(.icon, bytes: icon, transferID: 1)) { stream += Frame.encode(message) }
        for message in try #require(Message.appDataMessages(.running, bytes: list, transferID: 2)) { stream += Frame.encode(message) }
        var decoder = FrameDecoder()
        decoder.append(stream)
        var assembler = AppDataAssembler()
        var results: [AppDataKind: [UInt8]] = [:]
        while let message = try decoder.next() {
            guard case .appData(let part) = message else { Issue.record("expected appData"); return }
            if let bytes = assembler.add(part) { results[part.kind] = bytes }
        }
        let decoded = try #require(results[.icon].flatMap(AppIconData.decode))
        #expect(decoded.bundleID == "com.apple.Safari")
        #expect(decoded.png == png)
        #expect(results[.running].flatMap(MacApp.decodeList) == [MacApp(bundleID: "a.b", name: "A")])
        #expect(Message.appDataMessages(.icon, bytes: Array(repeating: 0, count: Message.maxAppDataBytes + 1), transferID: 1) == nil)
        #expect(AppIconData.decode([3, 0x61]) == nil)
    }

    // MARK: Text chunking

    @Test func textChunksRejoinExactlyAndFitTheLimit() {
        let text = String(repeating: "héllo 👨‍👩‍👧‍👦 日本語 ", count: 60)
        let chunks = Message.textMessages(for: text)
        #expect(chunks.count > 1)
        var joined = ""
        for case .text(let part) in chunks {
            #expect(part.utf8.count <= Message.maxTextBytes)
            joined += part
        }
        #expect(joined == text)
    }

    @Test func textChunksNeverFrameOverflow() {
        let text = String(repeating: "👨‍👩‍👧‍👦", count: 100)
        for message in Message.textMessages(for: text) {
            #expect(Frame.encode(message).count <= 4 + Frame.maxPayloadLength)
        }
    }

    @Test func emptyTextProducesNoMessages() {
        #expect(Message.textMessages(for: "").isEmpty)
    }

    // MARK: Streaming

    @Test func decoderHandlesByteAtATimeDelivery() throws {
        let stream = samples.flatMap { Frame.encode($0) }
        var decoder = FrameDecoder()
        var decoded: [Message] = []
        for byte in stream {
            decoder.append([byte])
            while let message = try decoder.next() { decoded.append(message) }
        }
        #expect(decoded == samples)
    }

    @Test func decoderHandlesManyFramesInOneChunk() throws {
        var decoder = FrameDecoder()
        decoder.append(samples.flatMap { Frame.encode($0) })
        var decoded: [Message] = []
        while let message = try decoder.next() { decoded.append(message) }
        #expect(decoded == samples)
    }

    @Test func decoderKeepsPartialFrameUntilCompleted() throws {
        let frame = Frame.encode(.ping(timestamp: 42))
        var decoder = FrameDecoder()
        decoder.append(Array(frame.prefix(6)))
        #expect(try decoder.next() == nil)
        decoder.append(Array(frame.dropFirst(6)))
        #expect(try decoder.next() == .ping(timestamp: 42))
    }

    // MARK: Malformed input

    @Test func unknownTagThrows() {
        #expect(throws: WireError.unknownTag(0x7F)) { try Message(payload: [0x7F]) }
    }

    @Test func invalidEnumValueThrows() {
        #expect(throws: WireError.invalidValue) { try Message(payload: [0x05, 0xEE]) }
        #expect(throws: WireError.invalidValue) { try Message(payload: [0x06, 0xEE]) }
    }

    @Test func truncatedPayloadThrows() {
        #expect(throws: WireError.truncated) { try Message(payload: [0x01, 0, 0]) }
        #expect(throws: WireError.truncated) { try Message(payload: []) }
        #expect(throws: WireError.truncated) { try Message(payload: [0x00, Message.protocolVersion, 1, 2, 3]) }
    }

    @Test func trailingBytesThrow() {
        #expect(throws: WireError.trailingBytes) { try Message(payload: [0x05, 0x00, 0x00]) }
    }

    @Test func oversizedFrameThrows() {
        var decoder = FrameDecoder()
        decoder.append([0x00, 0x00, 0xFF, 0xFF])
        #expect(throws: WireError.frameTooLarge(0xFFFF)) { try decoder.next() }
    }

    @Test func zeroLengthFrameThrows() {
        var decoder = FrameDecoder()
        decoder.append([0, 0, 0, 0])
        #expect(throws: WireError.emptyFrame) { try decoder.next() }
    }

    @Test func longNamesAreTruncated() throws {
        let long = String(repeating: "x", count: 500)
        let decoded = try Message(payload: Message.welcome(protocolVersion: Message.protocolVersion, macID: macID, name: long).encoded())
        guard case .welcome(_, _, let name) = decoded else {
            Issue.record("expected welcome")
            return
        }
        #expect(name.utf8.count <= Message.maxNameLength * 4)
        #expect(!name.isEmpty)
    }
}
