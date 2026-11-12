# App Store listing: Couch Cursor (iPhone)

Copy for App Store Connect. Character counts were checked against Apple's limits.
Name, subtitle, keywords and description only change when you submit a new version. Promotional text
can be changed any time without review.

## Name (30 max): 26

```
Couch Cursor: Mac Trackpad
```

The name is the strongest search signal. "Mac" and "Trackpad" are what people actually search for.
Apple indexes the name, subtitle and keywords together, so none of those words are repeated in the
keywords field.

## Subtitle (30 max): 30

```
Remote mouse, keyboard & media
```

Replaces "Control your mac with Iphone", which has the wrong capitals and spends space on "iPhone"
(it's already an iPhone app).

## Keywords (100 max): 97

```
touchpad,control,wireless,wifi,laptop,macbook,pointer,volume,typing,bed,sofa,tv,clicker,video,air
```

No spaces after commas. No words that are already in the name or subtitle. No other companies' brands:
Netflix and YouTube are trademarks, and Guideline 2.3.7 can get a build rejected for them.

## Promotional text (170 max): 151

```
Pause, skip and turn it up without leaving the couch. Your iPhone becomes a trackpad, keyboard and media remote for your Mac. Free, no account, no ads.
```

## Description

```
Turn your iPhone into a trackpad, keyboard and media remote for your Mac. Watch from bed or the couch without getting up to reach your laptop.

WHAT YOU CAN DO
• Move the cursor, tap to click, double-tap, right-click and drag
• Scroll with two fingers, with natural momentum
• Pinch to zoom the page
• Play/pause, skip and volume from one row of buttons
• Brightness, fullscreen, mute, captions and tab switching in the Controls sheet
• Type on your Mac with your iPhone's keyboard, including dictation, Esc, Tab, arrows and ⌘
• A sleep timer that puts your Mac to sleep for you
• Night mode, and the phone is still allowed to auto-lock

PRIVATE BY DESIGN
Pair once by scanning a QR code on your Mac. After that your iPhone and Mac talk directly over your own Wi-Fi, encrypted with a key only the two of them share. No accounts, no servers, no ads, no tracking.

MULTIPLE MACS
Pair as many Macs as you like and switch between them in the app.

SET UP IN A MINUTE
Couch Cursor works with a small free companion app on your Mac, called CouchRemote:
1. On your Mac, download it from github.com/cranberryrum/couch-remote (macOS 14 or later).
2. Open it and allow Accessibility access, so it can move the pointer and press keys.
3. Choose "Pair New iPhone…" from its menu-bar icon, then scan the code with this app.
Your iPhone and Mac need to be on the same Wi-Fi network.

Free and open source.
```

Changes from the live description: the first line is the hook, because only about three lines show
before "more". The Mac app is named once, as Couch Cursor's companion called CouchRemote, so people don't
think they have the wrong app. Setup is numbered steps.

## What's New (next version)

```
• Rate or share Couch Cursor from the About screen
• Small fixes and polish
```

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
