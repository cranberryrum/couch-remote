# Bug ledger

What is known to be wrong, worst first. Each entry says what the user sees, where the cause is, the fix, and which app has to ship it. Tick an entry when its fix is committed, and note the commit.

Audit of 22 Dec 2026 covered the Mac input code, the iPhone controls and gestures, and connection, pairing and Pro. Entries marked **verified** were checked against the code; the rest are likely but not yet traced end to end.

Ships with: **Mac** (next Mac release), **iPhone** (next App Store update), **Both** (needs a protocol change, gate it on the peer's version).

## Fixed

- [x] **Taps became right clicks** after Previous/Next Tab, three-finger swipes, zoom or paste left Control or Command held on the Mac. Mac. `bf60e8d`
- [x] **Next/Previous didn't skip tracks in Spotify.** The Mac sent NEXT/PREVIOUS media keys; real keyboards send FAST/REWIND. The deck's ⏪⏩ sent arrow keys. Both. `bf60e8d`

## P1: users hit these

All five fixed on 22 Dec 2026. The protocol is now version 5: it adds `MediaKey.mute` and a `brief` message that widget, control and shortcut links send after `hello`. Older Macs skip both: they get `m` for mute (the old behaviour), and a widget's link still replaces the app's, as before. #28 was fixed along with #5.

- [x] **1. Paying users lose Night mode on every launch, and can get a "trial ended" paywall.** Verified.
  - Who: someone who started the trial, then bought Pro, opening the app after the 7 days are up.
  - Cause: `purchased` is empty until StoreKit answers, so the first render sees `.free`. `RootView.swift:384` turns Night off (it's stored) and queues the paywall. `presentAfterSettling` never checks again. Widgets get `proUntil = distantPast`.
  - Fix: add an `entitlementsLoaded` flag in `ProStore` and hold every `.free` reaction until it's set. Cache the last known purchase and use it at startup. Recheck `moment` before presenting. Run `refreshEntitlements()` before `checkOriginalPurchase()`.
  - Ships: iPhone.

- [x] **2. Mute types the letter "m".** Verified.
  - What happens: the MUTE key, Siri "Mute my Mac", the widgets and the Control Center control all send a plain `m` (`RemoteDeck.swift:289`, `MacIntents.swift:62`). Only YouTube-style players mute; anywhere else an "m" is typed and Siri still says it worked.
  - Fix: add `MediaKey.mute = 7`, map it to `NX_KEYTYPE_MUTE` in `InputInjector.postMedia`, and keep `.key(.m)` for older Macs.
  - Ships: Both.

- [x] **3. Typing after an arrow key or a click garbles text.** Verified.
  - Repro: type "teh", tap ←, type a space. Autocorrect makes "the ". The phone sends 2 backspaces and "he " at a caret that has moved, so the Mac shows "he h".
  - Cause: `KeyboardInput.emit()` and trackpad clicks never reset the `previous` buffer (`KeyboardInput.swift:76`).
  - Fix: clear the field and `previous` on any accessory key, and on any trackpad click or scroll while the keyboard is up.
  - Ships: iPhone.

- [x] **4. Widgets and Control Center can kick the app off its own Mac.** Likely.
  - What happens: "Another iPhone took over this Mac" while using the app. This happens when a widget fetches missing app icons or a control fires while the app is connecting or inactive.
  - Cause: the widget extension opens its own connection, and the Mac's `activate` (`RemoteServer.swift:547`) replaces any session, even one from the same phone. `macsSignature` includes `activeMac`, so connecting reloads the widgets.
  - Fix: on the Mac, don't replace a session with a short-lived one from the same `deviceID`. Leave `activeMac` out of the reload signature. Don't refetch missing icons on every reload.
  - Ships: Mac (the main fix) and iPhone.

- [x] **5. Shortcuts do the wrong thing on non-US keyboard layouts.** Verified (fixed US key positions).
  - On AZERTY: ⌘W becomes ⌘Z (undo), the `m` types ",", Zoom In zooms out, and the lock fallback becomes ⌃⌘A.
  - On QWERTZ: zoom does nothing.
  - On Dvorak: ⌘V becomes ⌘.
  - Cause: `InputInjector.virtualKey(for:)` (`InputInjector.swift:166`).
  - Fix: find the key code for the wanted character in the current layout (`TISCopyCurrentKeyboardLayoutInputSource` plus `UCKeyTranslate`), cached per layout. Arrows, Return, Tab, Esc and Space stay as they are.
  - Ships: Mac.

## P2: real, but narrower

Everything below was fixed on 28 Dec 2026. Release the Mac app first, then the iPhone app.

- [x] **6. The air mouse can keep pointing after you let go.** Verified.
  - What happens: `AirMouse.swift:82,103` count `event.allTouches`, which includes fingers on other keys. Lift the glass finger while holding a key and pointing never stops. Holding VOL+ and tapping the glass gives a right click.
  - Fix: use `event?.touches(for: self)`.
  - Ships: iPhone.
  - Fixed 28 Dec 2026. Counts only touches on the glass. Not tried on a real iPhone yet (the simulator has no motion sensor).

- [x] **7. Accessibility turned off on the Mac goes unnoticed on the phone.** The phone shows Connected while every input silently fails (`RemoteServer.swift:106`).
  - Fix: push the permission state in `MacStatus`, or disconnect with a reason the phone explains.
  - Ships: Both.
  - Fixed 28 Dec 2026. `MacStatus.accessibility` (key 3); the glass says how to turn it back on. Phones on 5.1 skip the key. Widgets and shortcuts say so too (see #16).

- [x] **8. A long sound-output list causes an endless reconnect loop.**
  - What happens: the `soundOutputs` message can exceed the 1024-byte frame limit. The phone rejects it, treats that as a drop, and reconnects, and the loop never ends. Audio-production Macs and long device names are most at risk.
  - Fix: on the Mac, cap the list by bytes. Assert in `Frame.encode`. On the phone, don't auto-reconnect after a protocol error.
  - Ships: Mac (the main fix) and iPhone.
  - Fixed 28 Dec 2026. The Mac sends as many outputs as fit in a frame, current first. The phone also accepts the longer lists Mac 0.4.0 sends, and stops with a message after a protocol error instead of reconnecting.

- [x] **9. Macs stay OFFLINE after the phone's Bonjour browser fails.** Verified.
  - Cause: `.failed` is only logged, and the `browser == nil` guard blocks a restart (`RemoteClient.swift:369`).
  - Fix: on `.failed`, call `stopBrowsing()` and schedule `startBrowsing()`.
  - Ships: iPhone.
  - Fixed 28 Dec 2026. Restarts 2 s after a failure. Not reproduced: a browser failure can't be forced in the simulator.

- [x] **10. The Mac going to sleep looks like a lost connection.** Verified.
  - What happens: 15 s of RECONNECTING, then "Is it still running?". Only `didWakeNotification` is observed.
  - Fix: on `willSleepNotification`, call `disconnectActive(reason: .macSleeping)`.
  - Ships: Mac.
  - Fixed 28 Dec 2026. Same message as the sleep timer. The phone's side is tested; a real Mac going to sleep isn't yet.

- [x] **11. The ⌘ latch swallows most letters and stays lit.** ⌘A, ⌘Z, ⌘S and ⌘V do nothing; the next "c" then fires ⌘C (`KeyboardInput.swift:58`).
  - Fix: map v, =, - and 0, and clear the latch with an echo on unsupported letters. Longer term, add a–z to `KeyCode`.
  - Ships: iPhone now, Both for a–z.
  - Fixed 28 Dec 2026. All letters, `=`, `-`, `0` and Space work with ⌘ (a–z need the next Mac release; an older Mac gets “UPDATE THE MAC APP FOR ⌘Z”). Anything else says it doesn't work and lets go of ⌘.

- [x] **12. Trackpad momentum isn't stopped when the trackpad leaves the screen.** Flick-scroll, then tap AIR or go home, and the scroll resumes on return. No `momentumEnded` is sent.
  - Fix: on `window == nil`, call `stopMomentum()` and `endDragIfNeeded()`.
  - Ships: iPhone.
  - Fixed 28 Dec 2026. Momentum, scroll and drag end when the trackpad goes away or the app is left. Tested by going home; AIR takes the same path.

- [x] **13. Momentum starts when a scroll becomes a 3- or 4-finger gesture.** The page keeps scrolling while Mission Control opens (`TrackpadView.swift:293,304`).
  - Fix: stop momentum after `endScroll` on those paths.
  - Ships: iPhone.
  - Fixed 28 Dec 2026. Only a plain two-finger scroll glides. Checked by reading the code; the simulator can't do three fingers.

- [x] **14. Press-to-fire keys are dead for Voice Control, Switch Control and Full Keyboard Access.** The Button action only fires when VoiceOver is running (`RemoteDeck.swift:556`, `ControlBar.swift:178`).
  - Fix: fire from the action whenever the press path didn't.
  - Ships: iPhone.
  - Fixed 28 Dec 2026. The Button action fires whenever no press did. Tested with the accessibility action itself, and that a normal tap still sends once. Not tried with Voice Control on a real iPhone.

- [x] **15. A free user can't replace a dead Mac.** A new Mac, or a wiped Keychain, gets a new ID, and pairing it shows the "second Mac is Pro" paywall.
  - Fix: offer "Replace <old Mac>" there, or at least mention Forget.
  - Ships: iPhone.
  - Fixed 28 Dec 2026. "Pair another Mac" and a scanned link offer "Replace <old Mac>" next to Pro. The old Mac is forgotten only once the new one works.

- [x] **16. Shortcut, Control Center and share-sheet errors tell people to re-pair** for any disconnect (`MacLink.swift:186,219`).
  - Fix: give each `DisconnectReason` its own message.
  - Ships: iPhone.
  - Fixed 28 Dec 2026. Each reason has its own message. They also say when Accessibility is off on the Mac (0.4.0 and later).

- [x] **17. App launcher "Open" may leave the app behind others** on macOS 14+ (cooperative activation, `AppLauncher.swift:41`).
  - Fix: call `NSApp.yieldActivation(toApplicationWithBundleIdentifier:)` first, and `activate()` running apps.
  - Ships: Mac.
  - Fixed 28 Dec 2026. The Mac app hands over activation, then activates the app itself. **Not tested**: if a third app is in front, macOS may still refuse. Try it before release.

## P3: low or polish

- [x] 18. Keys click and echo while reconnecting even though `send` drops the message (`RemoteClient.swift:327`). Echo "NOT CONNECTED", or dim the deck.
  - Fixed 28 Dec 2026. Keys, menus, the typing strip and the Apps list say NOT CONNECTED and send nothing. Tested, except the Apps list.
- [x] 19. MyMacs shows a green CONNECTED while reconnecting (`MyMacsView.swift:173`).
  - Fixed 28 Dec 2026. Shows RECONNECTING… in amber. Tested.
- [x] 20. Closing the pairing window with its close button leaves the code valid for 5 minutes (`PairingWindow.swift:28`).
  - Fixed 28 Dec 2026. Closing the window cancels the code, unless an iPhone just typed it and is connecting. Not tested by hand.
- [x] 21. No ended scroll phase is posted when the phone disconnects mid-scroll, so Safari can be left mid-bounce (`InputInjector.releaseAll`).
  - Fixed 28 Dec 2026. The Mac ends an open scroll or glide on disconnect. Not tested with a real bounce.
- [x] 22. Mismatched button up/down: a click arriving while a button is held posts a second down (`InputInjector.swift:91`).
  - Fixed 28 Dec 2026. A stray release is ignored, and a click lets go of a held button first. Checked by reading the code.
- [x] 23. Pointer-lock apps get deltas that drop to 0 at screen edges, and slow moves round to 0 (`InputInjector.swift:73,85`).
  - Fixed 28 Dec 2026. Movement comes from what was asked for, with fractions carried over. Not tried in a game.
- [x] 24. The pointer hops at the start of slow moves because the slop is accelerated with one frame's dt (`TrackpadView.swift:345`).
  - Fixed 28 Dec 2026. Timed from the start of the touch. Checked by reading the code.
- [x] 25. The air mouse's vertical axis is wrong in iPad landscape and in upside-down portrait (`AirMouse.swift:168`).
  - Fixed 28 Dec 2026. Follows the screen's orientation. Not tried on a real iPad.
- [x] 26. Text is typed as key code 0 plus a unicode string, so VMs and remote-desktop apps get "aaaa" (`InputInjector.swift:269`).
  - Fixed 28 Dec 2026. Real key codes, with the text method for what the layout can't type. Tested on 7 layouts, not in a VM.
- [x] 27. One grapheme over 20 UTF-16 units is cut short (`InputInjector.swift:279`).
  - Fixed 28 Dec 2026. Long characters are kept whole. Covered by tests.
- [x] 28. Arrow keys carry Fn and keypad flags but skip `releaseModifiers()`. Call it whenever flags are non-empty.
- [x] 29. Siri and widget Next/Previous icons are `forward.fill`/`backward.fill`; use `forward.end.fill`/`backward.end.fill` to match the deck.
  - Fixed 28 Dec 2026. Same icons as the deck everywhere. Tested.
- [x] 30. Input sent during a Wi-Fi blip under 4 s can land seconds late. Consider holding input when no pong has arrived for 1.5 s.
  - Fixed 28 Dec 2026. After 1.5 s without an answer, new input is refused instead of queued. Letting go of a button and ending a scroll still go through, and so do moves during a drag (that part not tested).

## Try on real devices before release

- Mac: App launcher "Open" with another app in front (#17), typing into a VM (#26), closing the pairing window (#20), putting the Mac to sleep (#10).
- iPhone and iPad: the air mouse (#6, #25), Voice Control (#14), a three-finger swipe mid-scroll (#13), a drag during a Wi-Fi blip (#30).
- Shortcuts: save a "Control Mac" shortcut and run it twice. In the iOS 26.4 simulator it asks "Which one?" every time. A minimal test app does the same, so it looks like Apple's bug, but check a real iPhone.

## Product decisions, not bugs

- Pinch on the free trackpad sends ⌘=/⌘−, the same as the Pro Zoom keys.
- "Paste on Mac" opens a copied link instead of pasting it.
- Video page Play/Pause goes to whichever app last played, not necessarily the tab the seek keys reach.
- The trial uses the device clock and resets on a new device (it survives reinstalling).
