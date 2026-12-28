import Foundation

// Raw values of every enum below are part of the wire format: only ever append.

public enum MouseButton: UInt8, Sendable, CaseIterable {
    case left = 0
    case right = 1
}

public enum ButtonState: UInt8, Sendable {
    case up = 0
    case down = 1
}

/// Finger phases mirror a trackpad: the fingers drive `began…ended`, then the
/// phone synthesizes `momentum*` events after lift-off (browsers don't
/// generate their own momentum, they rely on the OS-supplied phases).
public enum ScrollPhase: UInt8, Sendable {
    case began = 0
    case changed = 1
    case ended = 2
    case momentumBegan = 3
    case momentumChanged = 4
    case momentumEnded = 5
}

public enum MediaKey: UInt8, Sendable, CaseIterable {
    case playPause = 0
    case next = 1
    case previous = 2
    case volumeUp = 3
    case volumeDown = 4
    case brightnessUp = 5
    case brightnessDown = 6
    /// Protocol 5. Older Macs get `m` instead (see `Message.adapted(toPeerVersion:)`).
    case mute = 7
}

public enum KeyCode: UInt8, Sendable, CaseIterable {
    case arrowLeft = 0
    case arrowRight = 1
    case space = 2
    case `return` = 3
    case backspace = 4
    case escape = 5
    case tab = 6
    case arrowUp = 7
    case arrowDown = 8
    // Letters, only the ones video-player / browser shortcuts need.
    case f = 9
    case m = 10
    case c = 11
    case k = 12
    case j = 13
    case l = 14
    case t = 15
    case w = 16
    // Browser zoom (⌘= / ⌘- / ⌘0).
    case equal = 17
    case minus = 18
    case zero = 19
    /// ⌘V after `clipboard`: "Paste on Mac" (protocol 4).
    case v = 20
    // The rest of the alphabet, for ⌘ shortcuts from the keyboard (protocol 5).
    case a = 21
    case b = 22
    case d = 23
    case e = 24
    case g = 25
    case h = 26
    case i = 27
    case n = 28
    case o = 29
    case p = 30
    case q = 31
    case r = 32
    case s = 33
    case u = 34
    case x = 35
    case y = 36
    case z = 37

    /// The first protocol version whose Mac app knows this key. An older one skips it without a word.
    public var minimumPeerVersion: UInt8 {
        if rawValue >= KeyCode.a.rawValue { return 5 }
        return self == .v ? 4 : 3
    }
}

public struct KeyModifiers: OptionSet, Sendable, Hashable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let command = KeyModifiers(rawValue: 1 << 0)
    public static let shift = KeyModifiers(rawValue: 1 << 1)
    public static let control = KeyModifiers(rawValue: 1 << 2)
    public static let option = KeyModifiers(rawValue: 1 << 3)
}

/// Things the whole Mac does (protocol 4). Restart and shut down go through macOS's own
/// confirmation, so apps can still save; nothing is forced.
public enum SystemAction: UInt8, Sendable, CaseIterable {
    case sleep = 0
    case displayOff = 1
    case lockScreen = 2
    case restart = 3
    case shutDown = 4
}

/// The Mac's pointer, made easier to see from across the room (protocol 4).
public enum PointerCommand: Sendable, Equatable {
    /// Make the pointer this many tenths of normal size while the phone is connected:
    /// `pointerSizeRange`, where the lowest means "as the Mac has it". The Mac never makes it smaller
    /// than its own Accessibility setting, and puts that back when the phone goes.
    case size(tenths: UInt8)
    /// Briefly blow the pointer up, like shaking the mouse.
    case find
}

/// One piece of text for the Mac's clipboard (protocol 4). Text too long for one frame is cut
/// into parts of raw UTF-8 (see `clipboardMessages(for:transferID:)`), sent in order, and joined
/// by `ClipboardAssembler`. A part may end inside a character; only the joined bytes are decoded.
public struct ClipboardPart: Sendable, Equatable {
    /// The same for every part of one copy, different from the copy before it.
    public var transferID: UInt32
    public var index: UInt16
    public var count: UInt16
    public var bytes: [UInt8]

    public init(transferID: UInt32, index: UInt16, count: UInt16, bytes: [UInt8]) {
        self.transferID = transferID
        self.index = index
        self.count = count
        self.bytes = bytes
    }
}

/// A place the Mac can play sound: its speakers, headphones, a display, AirPods…
public struct SoundOutput: Sendable, Equatable, Identifiable {
    public enum Kind: UInt8, Sendable {
        case builtIn = 0, headphones = 1, bluetooth = 2, display = 3, airPlay = 4, usb = 5
        /// Anything else, including kinds a newer Mac knows and this build doesn't.
        case other = 255
    }

    /// The Mac's own ID for the device. Good while the phone is connected.
    public var id: UInt32
    public var name: String
    public var kind: Kind
    /// Where the Mac plays sound now.
    public var isCurrent: Bool

    public init(id: UInt32, name: String, kind: Kind, isCurrent: Bool) {
        self.id = id
        self.name = name
        self.kind = kind
        self.isCurrent = isCurrent
    }
}

/// The phone asking about the Mac's sound outputs.
public enum SoundCommand: Sendable, Equatable {
    /// Send the list (`soundOutputs`).
    case list
    /// Play sound here from now on; the Mac answers with the new list.
    case select(id: UInt32)
}

/// Why the Mac closed the link. The phone must not auto-retry after any of these.
public enum DisconnectReason: UInt8, Sendable, CaseIterable {
    case userRequested = 0
    case replaced = 1
    case forgotten = 2
    case serverStopped = 3
    case macSleeping = 4
    case versionMismatch = 5
    case unauthorized = 6
    /// Never sent. What a reason added by a newer Mac decodes to, so the phone still learns that
    /// the Mac closed the link on purpose (and doesn't auto-retry).
    case unknown = 255
}

/// Mac → phone state. Encoded as tag/length/value entries so stage 3 can add
/// now-playing, volume and output device without breaking older readers
/// (unknown entries are skipped).
public struct MacStatus: Sendable, Equatable {
    /// Seconds until the Mac sleeps, or nil when no sleep timer is running.
    public var sleepTimerRemaining: Int?
    /// The version of a newer Mac app that is ready to download, or nil when the Mac is up to date
    /// (or hasn't checked). The phone shows it, because that's the screen people are looking at.
    public var updateAvailable: String?
    /// Whether the Mac app has the Accessibility permission. Without it the Mac ignores every click
    /// and key. Nil from Macs up to 0.4.0, which don't say.
    public var accessibility: Bool?

    public init(sleepTimerRemaining: Int? = nil, updateAvailable: String? = nil, accessibility: Bool? = nil) {
        self.sleepTimerRemaining = sleepTimerRemaining
        self.updateAvailable = updateAvailable
        self.accessibility = accessibility
    }
}

public enum Message: Sendable, Equatable {
    /// Phone → Mac, first message on every connection. `proof` binds the claimed
    /// `pairingID` to the key actually used for the TLS-PSK handshake.
    case hello(protocolVersion: UInt8, deviceID: UUID, pairingID: UUID, name: String, proof: [UInt8])
    /// Mac → phone reply to an accepted `hello`.
    case welcome(protocolVersion: UInt8, macID: UUID, name: String)
    /// Relative cursor motion in Mac points. Already acceleration-scaled by the phone.
    case move(dx: Float, dy: Float)
    /// Raw button press/release; while held, `move` becomes a drag.
    case button(MouseButton, ButtonState)
    /// One complete down/up pair. `count` is the click-state of *this* click
    /// (1 = single, 2 = the second click of a double-click, 3 = triple).
    case click(MouseButton, count: UInt8)
    /// Pixel deltas, content-follows-finger ("natural") sign convention.
    case scroll(dx: Float, dy: Float, phase: ScrollPhase)
    case media(MediaKey)
    case key(KeyCode, modifiers: KeyModifiers = [])
    /// Unicode text to type. Keep each message ≤ `maxTextBytes` (see `textMessages(for:)`).
    case text(String)
    /// Phone → Mac: start a sleep timer; `0` cancels it.
    case sleepTimer(minutes: UInt16)
    case macStatus(MacStatus)
    case disconnect(DisconnectReason)
    /// `timestamp` is opaque to the Mac; it is echoed back unchanged in `pong`.
    case ping(timestamp: UInt64)
    case pong(timestamp: UInt64)
    /// Pairing by 6-digit code (see `CodePairing.swift`). Only on a connection made with
    /// `PairingCode.credential`, never after `hello`.
    case codePairing(CodePairingMessage)
    /// Phone → Mac (protocol 4): sleep, lock, restart… the Mac.
    case system(SystemAction)
    /// Phone → Mac (protocol 4): open a web link. At most `maxURLBytes`; the Mac opens only
    /// http and https.
    case openURL(String)
    /// Phone → Mac (protocol 4): one part of text for the Mac's clipboard.
    case clipboard(ClipboardPart)
    /// Phone → Mac (protocol 4): the app launcher asks for app lists or an icon.
    case apps(AppsRequest)
    /// Mac → phone (protocol 4): one part of an app list or icon.
    case appData(AppDataPart)
    /// Phone → Mac (protocol 4): open, hide or quit an app.
    case appAction(AppAction, bundleID: String)
    /// Phone → Mac (protocol 4): pointer size, or find the pointer.
    case pointer(PointerCommand)
    /// Phone → Mac: list or switch sound outputs. Protocol 4.
    case sound(SoundCommand)
    /// Mac → phone: the sound outputs, current first: as many as fit in one frame, at most
    /// `maxSoundOutputs`. Protocol 4.
    case soundOutputs([SoundOutput])
    /// Phone → Mac, right after `hello` (protocol 5): this link is a widget, control or shortcut
    /// that sends a command or two and closes. It runs beside the phone app's own link instead of
    /// replacing it. An older Mac skips it and replaces the app's link, as before.
    case brief
}

extension Message {
    /// The version this build speaks. Bump it when you add messages, keys or fields.
    ///
    /// Additions are safe on their own: a peer skips any message it can't decode (see
    /// `FrameDecoder`), so a newer app keeps working with an older one, minus the new feature.
    /// Apps up to iPhone 0.3.1 / Mac 0.3.2 predate that and demand an exact match. The Mac copes
    /// with those iPhones by answering in the lower version (see `welcome`); those Macs still refuse
    /// a v4 iPhone, which then says "update the Mac app".
    public static let protocolVersion: UInt8 = 5

    /// The oldest peer this build can talk to. Raise it only for a change an older peer can't
    /// survive (a new handshake, a re-laid-out message); that is what "Update the other app" is for.
    /// The layout of `hello` and `welcome` is frozen for every version from here up.
    public static let minimumPeerVersion: UInt8 = 3

    public static func canTalk(toPeerVersion version: UInt8) -> Bool {
        version >= minimumPeerVersion
    }

    /// The first version with `system`, `openURL`, `clipboard`, the app launcher, `pointer` and `sound`. An older Mac skips them without
    /// a word, so the phone hides those controls until the Mac says (in `welcome`) it has them.
    public static let macActionsVersion: UInt8 = 4

    public static func peerHasMacActions(_ version: UInt8?) -> Bool {
        (version ?? 0) >= macActionsVersion
    }

    /// The first version with the system mute key (`MediaKey.mute`).
    public static let muteKeyVersion: UInt8 = 5

    /// What to send a peer of `version` in place of this message: an older Mac would skip a value
    /// it doesn't know, so it gets the closest thing it understands. `nil` means unknown (assume old).
    public func adapted(toPeerVersion version: UInt8?) -> Message {
        if case .media(.mute) = self, (version ?? 0) < Self.muteKeyVersion {
            // YouTube's and most web players' mute shortcut: the best a protocol-4 Mac can do.
            return .key(.m, modifiers: [])
        }
        return self
    }

    /// The Mac acts on this by making clicks and key presses, which needs its Accessibility permission.
    public var needsAccessibility: Bool {
        switch self {
        case .move, .button, .click, .scroll, .media, .key, .text: true
        default: false
        }
    }

    /// Pointer sizes in tenths: 1× (the Mac's own) to 4× (macOS's largest).
    public static let pointerSizeRange: ClosedRange<UInt8> = 10...40

    public static let maxNameLength = 64
    public static let maxSoundOutputs = 32
    /// A sound output's name, in UTF-8 bytes.
    public static let maxSoundOutputNameBytes = 120
    public static let maxTextBytes = 200
    /// A longer link isn't sent as a link (cutting it would open the wrong page); send it to the
    /// clipboard instead.
    public static let maxURLBytes = 1000
    public static let maxClipboardPartBytes = 1000
    public static let maxClipboardBytes = 64 * 1024
    public static let maxClipboardParts = (maxClipboardBytes + maxClipboardPartBytes - 1) / maxClipboardPartBytes

    /// The parts that put `text` on the Mac's clipboard, or nil when it's longer than
    /// `maxClipboardBytes`. Empty text is one empty part.
    public static func clipboardMessages(for text: String, transferID: UInt32) -> [Message]? {
        let bytes = Array(text.utf8)
        guard bytes.count <= maxClipboardBytes else { return nil }
        let chunks = bytes.isEmpty ? [[]] : stride(from: 0, to: bytes.count, by: maxClipboardPartBytes).map {
            Array(bytes[$0..<min($0 + maxClipboardPartBytes, bytes.count)])
        }
        let count = UInt16(chunks.count)
        return chunks.enumerated().map { index, chunk in
            .clipboard(ClipboardPart(transferID: transferID, index: UInt16(index), count: count, bytes: chunk))
        }
    }

    /// Splits `text` into messages that each fit `maxTextBytes`, never cutting through a
    /// character (so emoji and combining sequences survive intact).
    public static func textMessages(for text: String) -> [Message] {
        var messages: [Message] = []
        var chunk = ""
        var chunkBytes = 0
        for character in text {
            let bytes = character.utf8.count
            if chunkBytes + bytes > maxTextBytes, !chunk.isEmpty {
                messages.append(.text(chunk))
                chunk = ""
                chunkBytes = 0
            }
            chunk.append(character)
            chunkBytes += bytes
        }
        if !chunk.isEmpty { messages.append(.text(chunk)) }
        return messages
    }

    /// `text` cut at a character boundary to at most `maxBytes` UTF-8 bytes.
    static func truncated(_ text: String, maxBytes: Int) -> String {
        var result = ""
        var bytes = 0
        for character in text {
            bytes += character.utf8.count
            if bytes > maxBytes { break }
            result.append(character)
        }
        return result
    }
}
