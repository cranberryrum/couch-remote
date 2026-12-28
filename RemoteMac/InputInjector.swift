import AppKit
import CoreGraphics
import IOKit.hidsystem
import RemoteKit

/// Turns decoded wire messages into synthetic HID events.
final class InputInjector {
    /// Flip if scrolling feels backwards once tested on the Mac.
    private static let invertScroll = false
    /// UTF-16 units per synthesized keyboard event (CGEvent's practical limit).
    private static let maxUnitsPerTextEvent = 20

    private let source = CGEventSource(stateID: .hidSystemState)
    private var heldButton: MouseButton?
    /// Where we last put the cursor. Lets sub-pixel deltas accumulate even if the
    /// system rounds the reported position, and detects a physical mouse moving it.
    private var lastPostedPoint: CGPoint?
    private var scrollRemainder = CGVector.zero
    /// The scroll or glide under way, so it can be ended if the phone goes away in the middle.
    private enum Scrolling { case none, fingers, momentum }
    private var scrolling = Scrolling.none
    /// Whole mouse units owed to apps that read movement instead of position (games, 3D views).
    private var deltaX = StepAccumulator(stepSize: 1)
    private var deltaY = StepAccumulator(stepSize: 1)

    func handle(_ message: Message) {
        switch message {
        case .move(let dx, let dy):
            move(dx: CGFloat(dx), dy: CGFloat(dy))
        case .button(let button, let state):
            setButton(button, down: state == .down)
        case .click(let button, let count):
            click(button, clickState: Int64(count))
        case .scroll(let dx, let dy, let phase):
            scroll(dx: CGFloat(dx), dy: CGFloat(dy), phase: phase)
        case .media(let key):
            postMedia(key)
        case .key(let key, let modifiers):
            postKey(key, modifiers: modifiers)
        case .text(let text):
            type(text)
        case .hello, .welcome, .sleepTimer, .macStatus, .disconnect, .ping, .pong, .codePairing,
             .system, .openURL, .clipboard, .apps, .appData, .appAction, .pointer, .sound, .soundOutputs, .brief:
            break // handled by the server
        }
    }

    /// Called whenever a phone goes away (disconnect, replacement, forget, sleep) so a
    /// dropped link can never leave a button stuck down. Modifiers are never "held": they are
    /// applied as flags on each key event, so there is nothing to release for them.
    func releaseAll() {
        if let button = heldButton {
            heldButton = nil
            postMouse(button, down: false, at: currentPointer(), clickState: 1)
        }
        // An app that never hears the end of a scroll can stay stuck mid-bounce.
        switch scrolling {
        case .none: break
        case .fingers: scroll(dx: 0, dy: 0, phase: .ended)
        case .momentum: scroll(dx: 0, dy: 0, phase: .momentumEnded)
        }
        scrollRemainder = .zero
        deltaX.reset()
        deltaY.reset()
    }

    // MARK: Pointer

    private func currentPointer() -> CGPoint {
        let actual = CGEvent(source: nil)?.location ?? .zero
        if let last = lastPostedPoint, hypot(actual.x - last.x, actual.y - last.y) < 1.5 {
            return last
        }
        return actual
    }

    /// Far more than any real swipe moves in one message; anything bigger is a bug, not intent.
    private static let maxDelta: CGFloat = 10_000

    private func move(dx: CGFloat, dy: CGFloat) {
        // The decoder already drops NaN and infinity; this keeps a bad value from ever
        // reaching CGEvent (which would trap converting it to an integer).
        guard dx.isFinite, dy.isFinite else { return }
        let dx = max(-Self.maxDelta, min(Self.maxDelta, dx))
        let dy = max(-Self.maxDelta, min(Self.maxDelta, dy))
        let origin = currentPointer()
        let target = ScreenGeometry.clamp(CGPoint(x: origin.x + dx, y: origin.y + dy))
        lastPostedPoint = target

        let type: CGEventType
        let button: CGMouseButton
        switch heldButton {
        case .left: (type, button) = (.leftMouseDragged, .left)
        case .right: (type, button) = (.rightMouseDragged, .right)
        case nil: (type, button) = (.mouseMoved, .left)
        }
        guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: target, mouseButton: button) else { return }
        // Some pages read movementX/Y, which come from these delta fields.
        // Like a real mouse, they keep going at the edge of the screen, and slow moves add up.
        event.setIntegerValueField(.mouseEventDeltaX, value: Int64(deltaX.add(Double(dx))))
        event.setIntegerValueField(.mouseEventDeltaY, value: Int64(deltaY.add(Double(dy))))
        event.flags = []
        event.post(tap: .cghidEventTap)
    }

    private func setButton(_ button: MouseButton, down: Bool) {
        let point = currentPointer()
        if down {
            guard heldButton == nil else { return }
            heldButton = button
        } else {
            guard heldButton == button else { return } // never a release without its press
            heldButton = nil
        }
        postMouse(button, down: down, at: point, clickState: 1)
    }

    /// A full down/up pair. `clickState` > 1 is what makes it a double/triple click.
    private func click(_ button: MouseButton, clickState: Int64) {
        if let held = heldButton { setButton(held, down: false) } // or it would be pressed twice
        let point = currentPointer()
        postMouse(button, down: true, at: point, clickState: clickState)
        postMouse(button, down: false, at: point, clickState: clickState)
    }

    private func postMouse(_ button: MouseButton, down: Bool, at point: CGPoint, clickState: Int64) {
        let type: CGEventType
        let cgButton: CGMouseButton
        switch (button, down) {
        case (.left, true): (type, cgButton) = (.leftMouseDown, .left)
        case (.left, false): (type, cgButton) = (.leftMouseUp, .left)
        case (.right, true): (type, cgButton) = (.rightMouseDown, .right)
        case (.right, false): (type, cgButton) = (.rightMouseUp, .right)
        }
        guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: cgButton) else { return }
        event.setIntegerValueField(.mouseEventClickState, value: clickState)
        // Never inherit a modifier: ⌃-click is a right click and ⌘-click opens a new tab.
        event.flags = []
        event.post(tap: .cghidEventTap)
    }

    // MARK: Scroll

    private func scroll(dx: CGFloat, dy: CGFloat, phase: ScrollPhase) {
        guard dx.isFinite, dy.isFinite else { return }
        // Keep the phases in order for apps even if the phone's first or last message never came.
        var phase = phase
        switch phase {
        case .began:
            scrolling = .fingers
        case .changed:
            if scrolling != .fingers { phase = .began }
            scrolling = .fingers
        case .momentumBegan:
            scrolling = .momentum
        case .momentumChanged:
            if scrolling != .momentum { phase = .momentumBegan }
            scrolling = .momentum
        case .ended:
            guard scrolling == .fingers else { return }
            scrolling = .none
        case .momentumEnded:
            guard scrolling == .momentum else { return }
            scrolling = .none
        }
        let sign: CGFloat = Self.invertScroll ? -1 : 1
        if phase == .began || phase == .momentumBegan { scrollRemainder = .zero }

        // Wheel deltas are integers; carry the fraction to the next event.
        let x = dx * sign + scrollRemainder.dx
        let y = dy * sign + scrollRemainder.dy
        let wheelX = Int32(max(-4000, min(4000, x.rounded(.towardZero))))
        let wheelY = Int32(max(-4000, min(4000, y.rounded(.towardZero))))
        scrollRemainder = CGVector(dx: x - CGFloat(wheelX), dy: y - CGFloat(wheelY))

        guard let event = CGEvent(
            scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2,
            wheel1: wheelY, wheel2: wheelX, wheel3: 0
        ) else { return }
        event.location = currentPointer()
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)

        // CGScrollPhase: began 1, changed 2, ended 4. CGMomentumScrollPhase: begin 1, continue 2, end 3.
        let scrollPhase: Int64
        let momentumPhase: Int64
        switch phase {
        case .began: (scrollPhase, momentumPhase) = (1, 0)
        case .changed: (scrollPhase, momentumPhase) = (2, 0)
        case .ended: (scrollPhase, momentumPhase) = (4, 0)
        case .momentumBegan: (scrollPhase, momentumPhase) = (0, 1)
        case .momentumChanged: (scrollPhase, momentumPhase) = (0, 2)
        case .momentumEnded: (scrollPhase, momentumPhase) = (0, 3)
        }
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: scrollPhase)
        event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentumPhase)
        event.flags = [] // ⌃-scroll would zoom the screen, ⌘-scroll zooms some apps
        event.post(tap: .cghidEventTap)
    }

    // MARK: Keys

    /// The character a key stands for, for keys whose position differs between layouts.
    private static func character(for key: KeyCode) -> Character? {
        switch key {
        case .f: "f"
        case .m: "m"
        case .c: "c"
        case .k: "k"
        case .j: "j"
        case .l: "l"
        case .t: "t"
        case .w: "w"
        case .equal: "="
        case .minus: "-"
        case .zero: "0"
        case .v: "v"
        case .a: "a"
        case .b: "b"
        case .d: "d"
        case .e: "e"
        case .g: "g"
        case .h: "h"
        case .i: "i"
        case .n: "n"
        case .o: "o"
        case .p: "p"
        case .q: "q"
        case .r: "r"
        case .s: "s"
        case .u: "u"
        case .x: "x"
        case .y: "y"
        case .z: "z"
        case .arrowLeft, .arrowRight, .arrowUp, .arrowDown, .space, .return, .backspace, .escape, .tab: nil
        }
    }

    /// The key that types `key`'s character on the Mac's layout, so ⌘W is ⌘W on AZERTY too.
    /// Arrows, Return and the like sit in the same place everywhere.
    private static func layoutKey(for key: KeyCode) -> CGKeyCode {
        guard let character = character(for: key) else { return virtualKey(for: key) }
        if let code = KeyLayout.keyCode(for: character) { return code }
        // No "=" on the layout without Shift (German, Swiss): apps take ⌘+ for Zoom In there.
        if key == .equal, let code = KeyLayout.keyCode(for: "+") { return code }
        return virtualKey(for: key)
    }

    /// ANSI virtual key codes (kVK_*): the US position of each key.
    private static func virtualKey(for key: KeyCode) -> CGKeyCode {
        switch key {
        case .arrowLeft: 123
        case .arrowRight: 124
        case .arrowDown: 125
        case .arrowUp: 126
        case .space: 49
        case .return: 36
        case .tab: 48
        case .backspace: 51
        case .escape: 53
        case .f: 3
        case .m: 46
        case .c: 8
        case .k: 40
        case .j: 38
        case .l: 37
        case .t: 17
        case .w: 13
        case .equal: 24
        case .minus: 27
        case .zero: 29
        case .v: 9
        case .a: 0
        case .b: 11
        case .d: 2
        case .e: 14
        case .g: 5
        case .h: 4
        case .i: 34
        case .n: 45
        case .o: 31
        case .p: 35
        case .q: 12
        case .r: 15
        case .s: 1
        case .u: 32
        case .x: 7
        case .y: 16
        case .z: 6
        }
    }

    private static func flags(for modifiers: KeyModifiers) -> CGEventFlags {
        var flags: CGEventFlags = []
        if modifiers.contains(.command) { flags.insert(.maskCommand) }
        if modifiers.contains(.shift) { flags.insert(.maskShift) }
        if modifiers.contains(.control) { flags.insert(.maskControl) }
        if modifiers.contains(.option) { flags.insert(.maskAlternate) }
        return flags
    }

    private func postKey(_ key: KeyCode, modifiers: KeyModifiers) {
        let virtualKey = Self.layoutKey(for: key)
        // Set flags explicitly so a modifier physically held on the Mac can't leak in.
        var flags = Self.flags(for: modifiers)
        // A real keyboard's arrow keys carry these two flags, and macOS only honours ⌃← / ⌃→ /
        // ⌃↑ / ⌃↓ (switch desktop, Mission Control, App Exposé) when they're present.
        if [.arrowLeft, .arrowRight, .arrowUp, .arrowDown].contains(key) {
            flags.insert([.maskSecondaryFn, .maskNumericPad])
        }
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: down) else { continue }
            event.flags = flags
            event.post(tap: .cghidEventTap)
        }
        if !flags.isEmpty { releaseModifiers() }
    }

    /// A key event that carries ⌃/⌘/⌥/⇧ in its flags makes macOS record that modifier as held,
    /// and it stays "held" until a real key change: every later click would then arrive as
    /// ⌃-click (a right click) or ⌘-click. Posting a flags-changed event with no flags tells the
    /// system every modifier is up again.
    private func releaseModifiers() {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: 59, keyDown: false) else { return }
        event.type = .flagsChanged
        event.flags = []
        event.post(tap: .cghidEventTap)
    }

    /// ⌃⌘Q, the system's Lock Screen shortcut. Only a fallback: it does nothing if the shortcut was
    /// changed, and macOS may ignore it when it's synthesized.
    func lockScreen() {
        let q = KeyLayout.keyCode(for: "q") ?? 12
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: q, keyDown: down) else { continue }
            event.flags = [.maskControl, .maskCommand]
            event.post(tap: .cghidEventTap)
        }
        releaseModifiers()
    }

    /// Types arbitrary Unicode (emoji, any language) via `keyboardSetUnicodeString`.
    /// Newlines and tabs become real Return/Tab key presses.
    private func type(_ text: String) {
        var run = ""
        func flushRun() {
            typeRun(run)
            run = ""
        }
        for character in text {
            switch character {
            case "\n", "\r", "\r\n":
                flushRun()
                postKey(.return, modifiers: [])
            case "\t":
                flushRun()
                postKey(.tab, modifiers: [])
            default:
                run.append(character)
            }
        }
        flushRun()
    }

    /// A character the Mac's keyboard can type goes out as that key, so virtual machines and remote
    /// desktops, which read the key and not the text, get it right too. The rest goes as plain text.
    private func typeRun(_ run: String) {
        var text = ""
        for character in run {
            if let key = KeyLayout.typingKey(for: character) {
                postText(text)
                text = ""
                postTyped(character, key)
            } else {
                text.append(character)
            }
        }
        postText(text)
    }

    private func postTyped(_ character: Character, _ key: KeyLayout.TypingKey) {
        if key.shift { postShift(down: true) }
        for down in [true, false] {
            TypedKeyEvent.make(character, key, down: down, source: source)?.post(tap: .cghidEventTap)
        }
        if key.shift { postShift(down: false) }
    }

    /// Shift as its own key press: what a virtual machine goes by for capitals.
    private func postShift(down: Bool) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: 56, keyDown: down) else { return }
        event.type = .flagsChanged
        event.flags = down ? .maskShift : []
        event.post(tap: .cghidEventTap)
    }

    private func postText(_ text: String) {
        for piece in TypedText.pieces(of: text, maxUnits: Self.maxUnitsPerTextEvent) {
            for down in [true, false] {
                guard let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down) else { continue }
                event.flags = []
                event.keyboardSetUnicodeString(stringLength: piece.count, unicodeString: piece)
                event.post(tap: .cghidEventTap)
            }
        }
    }

    /// Media/function keys travel as NSEvent system-defined events (subtype 8, AUX
    /// control buttons), which is what the now-playing machinery listens for.
    private func postMedia(_ key: MediaKey) {
        let keyType: Int32
        switch key {
        case .playPause: keyType = NX_KEYTYPE_PLAY
        // A real keyboard's ⏭ and ⏮ (F9, F7) send FAST and REWIND; Spotify and the system's
        // Now Playing only skip tracks on those. NEXT and PREVIOUS are ignored by most players.
        case .next: keyType = NX_KEYTYPE_FAST
        case .previous: keyType = NX_KEYTYPE_REWIND
        case .volumeUp: keyType = NX_KEYTYPE_SOUND_UP
        case .volumeDown: keyType = NX_KEYTYPE_SOUND_DOWN
        case .mute: keyType = NX_KEYTYPE_MUTE
        // Same path as the brightness keys on the keyboard: built-in and Apple displays respond;
        // a third-party external monitor usually doesn't.
        case .brightnessUp: keyType = NX_KEYTYPE_BRIGHTNESS_UP
        case .brightnessDown: keyType = NX_KEYTYPE_BRIGHTNESS_DOWN
        }
        for down in [true, false] {
            let state = down ? 0xA : 0xB
            let data1 = (Int(keyType) << 16) | (state << 8)
            NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: Int16(NX_SUBTYPE_AUX_CONTROL_BUTTONS),
                data1: data1,
                data2: -1
            )?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
}
