# Bug ledger

What is known to be wrong, worst first. Each entry says what the user sees, where the cause is, the fix, and which app has to ship it. Tick an entry when its fix is committed, and note the commit.

Audit of 22 Dec 2026 covered the Mac input code, the iPhone controls and gestures, and connection, pairing and Pro. Entries marked **verified** were checked against the code; the rest are likely but not yet traced end to end.

Ships with: **Mac** (next Mac release), **iPhone** (next App Store update), **Both** (needs a protocol change, gate it on the peer's version).

## Fixed

- [x] **Taps became right clicks** after Previous/Next Tab, three-finger swipes, zoom or paste left Control or Command held on the Mac. Mac. `bf60e8d`
- [x] **Next/Previous didn't skip tracks in Spotify.** The Mac sent NEXT/PREVIOUS media keys; real keyboards send FAST/REWIND. The deck's ⏪⏩ sent arrow keys. Both. `bf60e8d`

## P1: users hit these

All five fixed on 22 Dec 2026 (not yet committed). The protocol is now version 5: it adds `MediaKey.mute` and a `brief` message that widget, control and shortcut links send after `hello`. Older Macs skip both: they get `m` for mute (the old behaviour), and a widget's link still replaces the app's, as before. #28 was fixed along with #5.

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

- [ ] **6. The air mouse can keep pointing after you let go.** Verified.
  - What happens: `AirMouse.swift:82,103` count `event.allTouches`, which includes fingers on other keys. Lift the glass finger while holding a key and pointing never stops. Holding VOL+ and tapping the glass gives a right click.
  - Fix: use `event?.touches(for: self)`.
  - Ships: iPhone.

- [ ] **7. Accessibility turned off on the Mac goes unnoticed on the phone.** The phone shows Connected while every input silently fails (`RemoteServer.swift:106`).
  - Fix: push the permission state in `MacStatus`, or disconnect with a reason the phone explains.
  - Ships: Both.

- [ ] **8. A long sound-output list causes an endless reconnect loop.**
  - What happens: the `soundOutputs` message can exceed the 1024-byte frame limit. The phone rejects it, treats that as a drop, and reconnects, and the loop never ends. Audio-production Macs and long device names are most at risk.
  - Fix: on the Mac, cap the list by bytes. Assert in `Frame.encode`. On the phone, don't auto-reconnect after a protocol error.
  - Ships: Mac (the main fix) and iPhone.

- [ ] **9. Macs stay OFFLINE after the phone's Bonjour browser fails.** Verified.
  - Cause: `.failed` is only logged, and the `browser == nil` guard blocks a restart (`RemoteClient.swift:369`).
  - Fix: on `.failed`, call `stopBrowsing()` and schedule `startBrowsing()`.
  - Ships: iPhone.

- [ ] **10. The Mac going to sleep looks like a lost connection.** Verified.
  - What happens: 15 s of RECONNECTING, then "Is it still running?". Only `didWakeNotification` is observed.
  - Fix: on `willSleepNotification`, call `disconnectActive(reason: .macSleeping)`.
  - Ships: Mac.

- [ ] **11. The ⌘ latch swallows most letters and stays lit.** ⌘A, ⌘Z, ⌘S and ⌘V do nothing; the next "c" then fires ⌘C (`KeyboardInput.swift:58`).
  - Fix: map v, =, - and 0, and clear the latch with an echo on unsupported letters. Longer term, add a–z to `KeyCode`.
  - Ships: iPhone now, Both for a–z.

- [ ] **12. Trackpad momentum isn't stopped when the trackpad leaves the screen.** Flick-scroll, then tap AIR or go home, and the scroll resumes on return. No `momentumEnded` is sent.
  - Fix: on `window == nil`, call `stopMomentum()` and `endDragIfNeeded()`.
  - Ships: iPhone.

- [ ] **13. Momentum starts when a scroll becomes a 3- or 4-finger gesture.** The page keeps scrolling while Mission Control opens (`TrackpadView.swift:293,304`).
  - Fix: stop momentum after `endScroll` on those paths.
  - Ships: iPhone.

- [ ] **14. Press-to-fire keys are dead for Voice Control, Switch Control and Full Keyboard Access.** The Button action only fires when VoiceOver is running (`RemoteDeck.swift:556`, `ControlBar.swift:178`).
  - Fix: fire from the action whenever the press path didn't.
  - Ships: iPhone.

- [ ] **15. A free user can't replace a dead Mac.** A new Mac, or a wiped Keychain, gets a new ID, and pairing it shows the "second Mac is Pro" paywall.
  - Fix: offer "Replace <old Mac>" there, or at least mention Forget.
  - Ships: iPhone.

- [ ] **16. Shortcut, Control Center and share-sheet errors tell people to re-pair** for any disconnect (`MacLink.swift:186,219`).
  - Fix: give each `DisconnectReason` its own message.
  - Ships: iPhone.

- [ ] **17. App launcher "Open" may leave the app behind others** on macOS 14+ (cooperative activation, `AppLauncher.swift:41`).
  - Fix: call `NSApp.yieldActivation(toApplicationWithBundleIdentifier:)` first, and `activate()` running apps.
  - Ships: Mac.

## P3: low or polish

- [ ] 18. Keys click and echo while reconnecting even though `send` drops the message (`RemoteClient.swift:327`). Echo "NOT CONNECTED", or dim the deck.
- [ ] 19. MyMacs shows a green CONNECTED while reconnecting (`MyMacsView.swift:173`).
- [ ] 20. Closing the pairing window with its close button leaves the code valid for 5 minutes (`PairingWindow.swift:28`).
- [ ] 21. No ended scroll phase is posted when the phone disconnects mid-scroll, so Safari can be left mid-bounce (`InputInjector.releaseAll`).
- [ ] 22. Mismatched button up/down: a click arriving while a button is held posts a second down (`InputInjector.swift:91`).
- [ ] 23. Pointer-lock apps get deltas that drop to 0 at screen edges, and slow moves round to 0 (`InputInjector.swift:73,85`).
- [ ] 24. The pointer hops at the start of slow moves because the slop is accelerated with one frame's dt (`TrackpadView.swift:345`).
- [ ] 25. The air mouse's vertical axis is wrong in iPad landscape and in upside-down portrait (`AirMouse.swift:168`).
- [ ] 26. Text is typed as key code 0 plus a unicode string, so VMs and remote-desktop apps get "aaaa" (`InputInjector.swift:269`).
- [ ] 27. One grapheme over 20 UTF-16 units is cut short (`InputInjector.swift:279`).
- [x] 28. Arrow keys carry Fn and keypad flags but skip `releaseModifiers()`. Call it whenever flags are non-empty.
- [ ] 29. Siri and widget Next/Previous icons are `forward.fill`/`backward.fill`; use `forward.end.fill`/`backward.end.fill` to match the deck.
- [ ] 30. Input sent during a Wi-Fi blip under 4 s can land seconds late. Consider holding input when no pong has arrived for 1.5 s.

## Product decisions, not bugs

- Pinch on the free trackpad sends ⌘=/⌘−, the same as the Pro Zoom keys.
- "Paste on Mac" opens a copied link instead of pasting it.
- Video page Play/Pause goes to whichever app last played, not necessarily the tab the seek keys reach.
- The trial uses the device clock and resets on a new device (it survives reinstalling).
