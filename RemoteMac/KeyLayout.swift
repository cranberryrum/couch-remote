import Carbon
import CoreGraphics

/// Which physical key types a given character on the Mac's keyboard layout.
///
/// Key codes name a key's position, not its letter: on a French AZERTY keyboard the key at US "W"
/// types "z", so posting the US code for ⌘W would send ⌘Z. Shortcuts are matched by character,
/// so the phone's letter keys have to be looked up in the layout the Mac is using.
///
/// Uses the current ASCII-capable layout: with a Russian or Greek input source selected, macOS
/// matches ⌘ shortcuts against that layout too.
@MainActor
enum KeyLayout {
    private static var cachedSourceID: String?
    private static var unshifted: [Character: CGKeyCode] = [:]
    private static var shifted: [Character: CGKeyCode] = [:]

    /// The key that types `character` without Shift, else the one that types it with Shift (the
    /// AZERTY number row), else nil.
    static func keyCode(for character: Character) -> CGKeyCode? {
        refreshIfNeeded()
        return unshifted[character] ?? shifted[character]
    }

    struct TypingKey: Equatable {
        let code: CGKeyCode
        let shift: Bool
    }

    private static var typingSourceID: String?
    private static var typing: [Character: TypingKey] = [:]

    /// The key press that types `character` on the layout in use right now, or nil when there is
    /// none: accents that take two presses, emoji, other scripts, and every character while an input
    /// method (Japanese, Pinyin…) is on, since it would turn key presses into something else.
    static func typingKey(for character: Character) -> TypingKey? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              string(source, kTISPropertyInputSourceType) == kTISTypeKeyboardLayout as String,
              let id = string(source, kTISPropertyInputSourceID) else { return nil }
        if id != typingSourceID {
            typingSourceID = id
            typing = typingTable(source)
        }
        return typing[character]
    }

    static func typingTable(_ source: TISInputSource) -> [Character: TypingKey] {
        guard let pointer = property(source, kTISPropertyUnicodeKeyLayoutData) else { return [:] }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var table: [Character: TypingKey] = [:]
        data.withUnsafeBytes { raw in
            guard let layout = raw.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return }
            // The main block only (not the keypad). Written last, the key without Shift wins.
            for shift in [true, false] {
                for code in (0...50).reversed() {
                    guard let text = translate(layout, code: UInt16(code), shift: shift, deadKeys: true),
                          text.count == 1, let c = text.first, let scalar = c.unicodeScalars.first,
                          scalar.value >= 0x20, scalar.value != 0x7F else { continue }
                    table[c] = TypingKey(code: CGKeyCode(code), shift: shift)
                }
            }
        }
        return table
    }

    private static func string(_ source: TISInputSource, _ key: CFString) -> String? {
        property(source, key).map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String }
    }

    private static func refreshIfNeeded() {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue() else { return }
        let id = string(source, kTISPropertyInputSourceID)
        guard id != cachedSourceID else { return }
        cachedSourceID = id
        unshifted = [:]
        shifted = [:]
        guard let pointer = property(source, kTISPropertyUnicodeKeyLayoutData) else { return }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        data.withUnsafeBytes { raw in
            guard let layout = raw.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return }
            // Highest code first, so where two keys type the same character the lower (main-block) one wins.
            for code in (0..<128).reversed() {
                if let c = character(layout, code: UInt16(code), shift: false) { unshifted[c] = CGKeyCode(code) }
                if let c = character(layout, code: UInt16(code), shift: true) { shifted[c] = CGKeyCode(code) }
            }
        }
    }

    private static func property(_ source: TISInputSource, _ key: CFString) -> UnsafeMutableRawPointer? {
        TISGetInputSourceProperty(source, key)
    }

    private static func character(_ layout: UnsafePointer<UCKeyboardLayout>, code: UInt16, shift: Bool) -> Character? {
        guard let text = translate(layout, code: code, shift: shift, deadKeys: false), text.utf16.count == 1 else { return nil }
        return Character(text.lowercased())
    }

    /// What a key types. With `deadKeys`, one that only starts an accent types nothing (nil).
    private static func translate(_ layout: UnsafePointer<UCKeyboardLayout>, code: UInt16, shift: Bool, deadKeys: Bool) -> String? {
        var state: UInt32 = 0
        var length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        let modifiers: UInt32 = shift ? UInt32(shiftKey >> 8) & 0xFF : 0
        let status = UCKeyTranslate(
            layout, code, UInt16(kUCKeyActionDown), modifiers, UInt32(LMGetKbdType()),
            deadKeys ? 0 : OptionBits(kUCKeyTranslateNoDeadKeysBit), &state, chars.count, &length, &chars
        )
        guard status == noErr, length > 0, !deadKeys || state == 0 else { return nil }
        return String(utf16CodeUnits: chars, count: length)
    }
}

/// One half of a typed key press: the real key, plus the text it stands for.
@MainActor
enum TypedKeyEvent {
    static func make(_ character: Character, _ key: KeyLayout.TypingKey, down: Bool, source: CGEventSource?) -> CGEvent? {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: key.code, keyDown: down) else { return nil }
        event.flags = key.shift ? .maskShift : []
        let units = Array(character.utf16)
        event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
        return event
    }
}
