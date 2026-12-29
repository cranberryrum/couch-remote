# App Store listing: Couch Remote (iPhone)

Copy for App Store Connect. Character counts were checked against Apple's limits.
Name, subtitle and keywords only change when you submit a new version. Promotional text
can be changed any time without review.

The app is called **Couch Remote** everywhere: App Store, iPhone home screen, Mac menu bar, README.
It replaces "Couch Cursor", which clashed on the web with the Cursor code editor and didn't match the
Mac app. The App Store ID (6828748924) and bundle IDs don't change, so links and installs keep working.

## Name (30 max): 30

```
Couch Remote: Keyboard for Mac
```

The name is the strongest search signal. "Couch Remote" is the brand people can remember and google;
"Remote", "Keyboard" and "Mac" are words people search for. "Mac" only appears after "for", the form
Apple's trademark guidelines allow. Avoid "Remote Mouse" as a phrase: it's a competitor's brand.

## Subtitle (30 max): 28

```
Trackpad, mouse & media keys
```

Apple indexes the name, subtitle and keywords together, so a search for "mac remote keyboard" or
"trackpad for mac" matches across the two. No word here repeats the name.

## Keywords (100 max): 94

```
touchpad,control,wireless,wifi,laptop,macbook,pointer,volume,typing,bed,sofa,tv,video,computer
```

No spaces after commas. No words already in the name or subtitle (remote, keyboard, mac, trackpad,
mouse, media, keys, couch). No other companies' brands: Netflix and YouTube are trademarks, and
Guideline 2.3.7 can get a build rejected for them.

## Promotional text (170 max): 139

```
Pause, skip and turn it up without leaving the couch. Your iPhone becomes a remote, keyboard and trackpad for your Mac. No account, no ads.
```

## Description

```
Turn your iPhone or iPad into a remote, keyboard and trackpad for your Mac. Watch from bed or the couch without getting up to reach your laptop.

FREE, ON ONE MAC
• Move the pointer, tap to click, double-tap, right-click and drag
• Scroll with two fingers, with natural momentum
• Pinch to zoom the page
• Swipe with three fingers for Mission Control, App Exposé and switching desktops
• Play, pause, skip and change the volume
• Type on your Mac with your iPhone's keyboard, including dictation, Esc, Tab, arrows and ⌘
• Paste what you copied on your iPhone straight onto the Mac

COUCH REMOTE PRO
Everything is free for 7 days from your first connection. After that, Pro is a one-time purchase. No subscription.
• All your Macs: pair as many as you like and switch in a tap
• App switcher: open, switch to and quit your Mac's apps
• Sleep, lock, restart or shut down the Mac, or turn its screen off
• Sleep timer: your Mac sleeps on time, even after your phone locks
• Widgets and Control Center controls
• Shortcuts and Siri
• Send links and text to the Mac from any app's share sheet
• Air Mouse: point your phone to move the pointer, like a TV remote
• Sound output: switch between speakers, headphones and the TV
• A bigger pointer you can see from across the room
• Night mode: a dim, warm remote that won't light up the room
• Brightness, zoom, captions and browser tabs
Control Center controls need iOS 18 or later.

PRIVATE BY DESIGN
Pair once by scanning a QR code on your Mac, or by typing a 6-digit code. After that your iPhone and Mac talk directly over your own Wi-Fi, encrypted with a key only the two of them share. No account, no ads.

SET UP IN A MINUTE
Couch Remote needs its small free companion app on your Mac:
1. On your Mac, download it from github.com/cranberryrum/couch-remote (macOS 14 or later).
2. Open it and allow Accessibility access, so it can move the pointer and press keys.
3. Choose "Pair iPhone" from its menu-bar icon, then scan the code with this app or type the code under it.
Your iPhone and Mac need to be on the same Wi-Fi network. Some features need version 0.4.0 or later of the Mac app.
```

The first line is the hook, because only about three lines show before "more". Pro is spelled out
in its own section with "no subscription" up front: one-time prices convert better when people
don't have to hunt for the catch. No price in the text, because it differs by country. Desktop switching
and the code pairing need Mac app 0.3.3 or later; the app switcher, power, paste, pointer size and sound
output need 0.4.0.

## What's New (5.2)

```
• ⌘ shortcuts now work with every letter
• The remote tells you when your Mac isn't answering, instead of ignoring your taps
• Smoother pointer and scrolling
• Air Mouse follows your iPad whichever way you hold it
• Widgets and Shortcuts say what went wrong
• Works better with Voice Control and Switch Control
• The app now shares usage data to help improve it. Turn it off any time: My Macs → info button → Share usage data
Update the Mac app to 0.5.0 for the new ⌘ shortcuts.
```

## What's New (5.1)

```
• Couch Remote Pro: everything free for 7 days, then a one-time purchase. No subscription.
• Already using Couch Remote? Pro is yours, free, as a thank-you.
• Switch, open and quit your Mac's apps
• Sleep, lock, restart or shut down your Mac
• Widgets, Control Center controls, Shortcuts and Siri
• Send links and text to your Mac
• Air Mouse: point your phone to move the pointer
• Change the Mac's sound output, and make its pointer bigger
• Made for iPad, upright and sideways
• No camera? Pair by typing a 6-digit code from your Mac
• Three-finger swipes for Mission Control, App Exposé and switching desktops
For the new features, update the Mac app to 0.4.0.
```

## In-app purchase (App Store Connect → Monetization → In-App Purchases)

- Type: Non-Consumable
- Reference name: Couch Remote Pro
- Product ID: `com.adityakolte.couchremote.ios.pro.lifetime` (must match exactly)
- Price: $9.99 in every territory
- Display name: `Couch Remote Pro`
- Description (55 max): `Every Pro feature, yours for good. No subscription.`
- Review screenshot: the paywall
- Review note: "Pro is a one-time unlock. To find it without a Mac: open the app and tap 'See what's in Pro' on the setup screen. The 7-day trial starts on the first connection to a Mac, and its terms are shown before that."
- Family Sharing: your call. Recommended on: it costs little and reads as generous

## App Privacy (App Store Connect → App Privacy)

"Request a feature" sends ideas to the app's iCloud (CloudKit) database, so the label is no longer
"Data Not Collected". Answer the questionnaire like this (it matches `RemoteiPhone/PrivacyInfo.xcprivacy`):

- **Contact Info → Email Address:** collected, linked to the user, not used for tracking. Purpose: App
  Functionality (to reply about the request). Optional: tick "users can choose not to provide it" if asked.
- **User Content → Other User Content:** collected, linked to the user, not used for tracking. Purpose: App
  Functionality.
- **Usage Data → Product Interaction** and **Other Usage Data:** collected, linked to the user, not
  used for tracking. Purpose: Analytics (events to PostHog; see `docs/ANALYTICS.md`). Linked because
  PostHog stores each event with an IP address and a lasting random ID.
- **Purchases → Purchase History:** the same answers (whether the person has Pro, and purchase events).
- Everything else: not collected.

Publish these answers and the new PRIVACY.md before the first build with analytics goes live.

## Feature requests in CloudKit (one-time setup)

Container: `iCloud.com.adityakolte.couchremote.ios`, record type `FeatureRequest` with `idea`, `email`,
`appVersion`, `iosVersion` (all String).

1. Sign in to Xcode with the developer account (Xcode → Settings → Accounts), then build the iPhone app to
   a device once. Automatic signing creates the container and adds iCloud to the App ID.
2. Send one request from a debug build on a phone signed in to iCloud. That creates the record type in the
   **Development** environment.
3. CloudKit Console (icloud.developer.apple.com) → the container → Development → **Schema → Security
   Roles**: for `FeatureRequest`, `_world` gets **no permissions**, `_icloud` gets **Create** only,
   `_creator` keeps **Read** (people can only ever read back their own request). Without this, anyone
   signed in to iCloud could read every request and email.
4. **Schema → Indexes**: on `FeatureRequest`, add `recordName` as Queryable and `createdTimestamp` as
   Sortable, so the Console
   can list the records.
5. **Deploy Schema Changes…** to Production before the App Store build goes out. TestFlight and App Store
   builds write to Production; Xcode builds write to Development.
6. To read requests: Console → Production → Records → public database → `FeatureRequest` → Query.

## In App Store Connect (no build needed)

1. **Pricing and Availability → Mac (Apple silicon):** turn off "Make this app available". The listing
   currently shows "View in Mac App Store" and "Not verified for macOS". Mac users who install the
   iPhone controller on their Mac get nothing useful, which leads to one-star reviews.
2. **Accessibility:** declare what works (Dark Interface, Larger Text if it does, VoiceOver only if
   you've actually tested it). The section is blank right now.
3. **Secondary category:** add Productivity next to Utilities.
4. **Screenshots:** most people only see the first one or two in search. The first screenshot should
   show the key point, "Your iPhone is your Mac's trackpad", not a settings screen.
5. **App Store Connect → App Information → Privacy Policy URL:** keep it pointing at `PRIVACY.md`. It's
   fine as is.

## App Review Information (App Store Connect → the version → App Review Information)

- Sign-in required: **No**.
- Notes (paste as is):

```
Couch Remote turns the iPhone into a trackpad and keyboard for a Mac on the same Wi-Fi. It needs
the free companion Mac app, which is distributed outside the Mac App Store (signed with Developer
ID and notarized by Apple):

https://github.com/cranberryrum/couch-remote/releases/latest/download/CouchRemote.dmg

In-app purchase: Couch Remote Pro, a one-time non-consumable. You can see it without a Mac: on
first launch, tap "See what's in Pro" on the setup screen. Once connected, tap the "Trial" chip on
My Macs. Restore is at the bottom of the same page.

To test with a Mac:
1. On a Mac (macOS 14 or later), open the DMG and drag CouchRemote to Applications, then open it.
   It lives in the menu bar.
2. When asked, allow it in System Settings → Privacy & Security → Accessibility. This is what lets
   it move the pointer and type.
3. Click the menu bar icon → "Pair iPhone" (or "Show pairing code" in the welcome window). A QR
   code and a 6-digit code appear.
4. On the iPhone (same Wi-Fi network), tap "Scan pairing code" and scan the QR code, or tap
   "No camera? Enter code" and type the 6 digits. Allow Local Network access when iOS asks.
5. The remote opens: drag on the trackpad to move the pointer, tap to click, use two fingers to
   scroll, and the keyboard button to type.

The 7-day trial: the setup screen shows its length, what happens afterwards and the price before
anything starts. It begins on the first connection to a Mac and needs no payment. After it ends,
the trackpad, keyboard and media keys keep working on one Mac; the Pro page offers the purchase
and "Continue free".

No account and no server: the phone controls the Mac directly over the local network. The app also sends
usage events to PostHog; the switch is in My Macs → the info button → Privacy.

"Request a feature" (My Macs → the info button → Request a feature) sends the idea to the
developer through the app's CloudKit public database; it is never shown to other users.
```

Attach a short screen recording of the iPhone controlling a Mac, in case the reviewer has no Mac set up.

## iPad screenshots (13-inch, 2064 × 2752, portrait)

`ipad-native-13-inch/` holds captures of the app running natively on the iPad Pro 13-inch
simulator, with the new iPad layout. The older `03-ipad-13-inch/` set (iPhone captures framed for
iPad) is still there; upload one set or the other, not both.

| File | Ready? | Note |
| --- | --- | --- |
| `01-remote.png` | Draft | Debug preview with no Mac: the header says "MAC" with no name. Retake while connected to a real Mac. |
| `02-my-macs.png` | Yes | Sample Macs, all offline. |
| `03-setup.png` | Yes | "Mac ready to pair", with a sample Mac name. |
| `04-keyboard.png` | Draft | The simulator keyboard shows a Hindi key. Retake with only the English keyboard on. |

- Debug UI (the ladybug icon, the preview's Done button) was painted over with the flat background
  colour. Nothing in the app's code was changed for the screenshots.
- No paywall shot: a command-line build has no StoreKit configuration, so the paywall shows
  "Couldn't reach the App Store". Take it from an Xcode Run, which uses the StoreKit config.
