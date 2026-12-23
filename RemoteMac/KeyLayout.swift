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

    private static func refreshIfNeeded() {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue() else { return }
        let id = property(source, kTISPropertyInputSourceID).map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String }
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
        var deadKeys: UInt32 = 0
        var length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        let modifiers: UInt32 = shift ? UInt32(shiftKey >> 8) & 0xFF : 0
        let status = UCKeyTranslate(
            layout, code, UInt16(kUCKeyActionDown), modifiers, UInt32(LMGetKbdType()),
            OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, chars.count, &length, &chars
        )
        guard status == noErr, length == 1 else { return nil }
        return Character(String(utf16CodeUnits: chars, count: 1).lowercased())
    }
}
