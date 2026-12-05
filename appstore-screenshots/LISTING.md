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

## Promotional text (170 max): 152

```
Pause, skip and turn it up without leaving the couch. Your iPhone becomes a remote, keyboard and trackpad for your Mac. No account, no ads, no tracking.
```

## Description

```
Turn your iPhone into a remote, keyboard and trackpad for your Mac. Watch from bed or the couch without getting up to reach your laptop.

WHAT YOU CAN DO
• Move the cursor, tap to click, double-tap, right-click and drag
• Scroll with two fingers, with natural momentum
• Pinch to zoom the page
• Swipe with three fingers for Mission Control, App Exposé and switching desktops
• Play/pause, skip and volume from one row of buttons
• Fullscreen, mute and Escape in the Controls sheet
• Type on your Mac with your iPhone's keyboard, including dictation, Esc, Tab, arrows and ⌘

COUCH REMOTE PRO
Try everything free for 7 days. Then unlock Pro once, for good: no subscription.
• All your Macs: pair as many as you like and switch in a tap
• Sleep timer: your Mac sleeps on time, even after your phone locks
• Night mode: a dim, warm remote that won't light up the room
• Brightness and zoom
• Captions and tab switching
Without Pro, the remote, trackpad and keyboard keep working on one Mac.

PRIVATE BY DESIGN
Pair once by scanning a QR code on your Mac, or by typing a 6-digit code if you can't use the camera. After that your iPhone and Mac talk directly over your own Wi-Fi, encrypted with a key only the two of them share. No accounts, no servers, no ads, no tracking.

SET UP IN A MINUTE
Couch Remote works with its small free companion app on your Mac:
1. On your Mac, download it from github.com/cranberryrum/couch-remote (macOS 14 or later).
2. Open it and allow Accessibility access, so it can move the pointer and press keys.
3. Choose "Pair iPhone" from its menu-bar icon, then scan the code with this app or type the code under it.
Your iPhone and Mac need to be on the same Wi-Fi network.
```

The first line is the hook, because only about three lines show before "more". Pro is spelled out
in its own section with "no subscription" up front: one-time prices convert better when people
don't have to hunt for the catch. Desktop switching and the code pairing need Mac app 0.3.3 or later.

## What's New (0.4.0)

```
• Couch Remote Pro: try everything free for 7 days, then unlock it once for good. No subscription.
• Already using Couch Remote? Pro is yours, free, as a thank-you.
• New setup screen that shows how far along your Mac is
• No camera? Pair by typing a 6-digit code from your Mac
• Three-finger swipes for Mission Control, App Exposé and switching desktops
• A fresh look throughout
```

## In-app purchase (App Store Connect → Monetization → In-App Purchases)

- Type: Non-Consumable
- Reference name: Couch Remote Pro
- Product ID: `com.adityakolte.couchremote.ios.pro.lifetime` (must match exactly)
- Price: $3.99 (Tier 4) in every territory
- Display name: `Couch Remote Pro`
- Description (55 max): `Every Pro feature, yours for good. No subscription.`
- Review screenshot: the paywall
- Review note: "The 7-day trial starts on the first connection to a Mac and is local to the device. No account or server. Pro is a one-time unlock."
- Family Sharing: your call. Recommended on: it costs little and reads as generous

## App Privacy (App Store Connect → App Privacy)

"Request a feature" sends ideas to the app's iCloud (CloudKit) database, so the label is no longer
"Data Not Collected". Answer the questionnaire like this (it matches `RemoteiPhone/PrivacyInfo.xcprivacy`):

- **Contact Info → Email Address:** collected, linked to the user, not used for tracking. Purpose: App
  Functionality (to reply about the request). Optional: tick "users can choose not to provide it" if asked.
- **User Content → Other User Content:** collected, linked to the user, not used for tracking. Purpose: App
  Functionality.
- Everything else: not collected.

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

To test:
1. On a Mac (macOS 14 or later), open the DMG and drag Couch Remote to Applications, then open it.
   It lives in the menu bar.
2. When asked, allow it in System Settings → Privacy & Security → Accessibility. This is what lets
   it move the pointer and type.
3. Click the menu bar icon → "Show pairing code". A QR code and a 6-digit code appear.
4. On the iPhone (same Wi-Fi network), tap "Scan pairing code" and scan the QR code, or tap
   "Enter code instead" and type the 6 digits. Allow Local Network access when iOS asks.
5. The remote opens: drag on the trackpad to move the pointer, tap to click, use two fingers to
   scroll, and the keyboard button to type.

No account, no server: the phone talks only to the Mac, directly over the local network.

In-app purchase: Couch Remote Pro ($3.99, one time). The 7-day trial starts on the first
connection to a Mac and is local to the device. After it ends, the free plan keeps one Mac and
the basic remote; the paywall offers Pro and "Continue with Free".

"Request a feature" (About → Request a feature) sends the idea to the developer through the
app's CloudKit public database; it is never shown to other users.
