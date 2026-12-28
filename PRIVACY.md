# Privacy Policy

_Last updated: 28 December 2026_

Couch Remote is an iPhone app and a Mac menu-bar app that let you control your own Mac from your own iPhone. What you type, send and control goes only to your own Mac. The iPhone app also sends usage data, which you can turn off.

## What we collect

Two things:

1. **Usage data (iPhone app only).** Which features are used, how setup, connecting and buying Pro go, and what fails, stored with your IP address. It is on unless you turn it off: My Macs → the info button → "Share usage data".
2. **A feature request**, only if you send one.

Couch Remote has no accounts, no servers of its own and no advertising, and it does not follow you across other apps or websites.

## Usage data

- **What is sent.** Events such as "connected to a Mac", "the sleep timer was set to 30 minutes", "a widget was tapped and it worked" or "the Pro page was opened", with counts of the keys and gestures used in a session. Each comes with the app version, iOS version, iPhone model, screen size, language, time zone, whether you are on Wi-Fi, and whether you have the trial, Pro or neither. Buying Pro also sends the price and currency.
- **What is never sent.** Anything you type, copy, paste, share or search for; links; the names of your Macs, apps or speakers; your name, email or Apple ID; the pairing key.
- **Who it is.** Events carry a random ID made up by the app for this purpose, so the developer can tell one person using a feature ten times from ten people. It is not connected to your name, your Apple ID or your feature requests.
- **Your IP address.** PostHog stores the IP address each event was sent from, next to the event. An IP address can point to your internet connection and roughly where you are. The app asks PostHog not to work out a location from it.
- **Where it goes.** To PostHog, an analytics company, on servers in the United States. PostHog processes it for the developer. PostHog's policy: https://posthog.com/privacy
- **Turning it off.** The switch stops it for the whole app, including widgets, controls, Shortcuts and the share sheet.

The Mac app sends no usage data.

## What the apps do with your data

- **Local network.** The iPhone and Mac apps talk directly to each other over your Wi-Fi network. Cursor movements, key presses and the text you type are sent only to your paired Mac. They are encrypted with a key that only your iPhone and Mac share, and they never pass through any server.
- **App switcher, links and clipboard.** While the Apps page or list is open, the Mac app sends your iPhone the names and icons of the apps on the Mac, so you can pick one. Links and text you send to the Mac (with "Paste on Mac", the share sheet or Shortcuts) go to the Mac's browser or clipboard. All of this travels only between your iPhone and your paired Mac, encrypted like everything else; the iPhone keeps app icons in its cache so they show faster next time.
- **Controls, Shortcuts and the share sheet.** These parts of the iPhone app connect to your Mac the same way the app does. To do that they read the pairing key from the iPhone's Keychain, in a group shared only by Couch Remote's own parts.
- **Pairing key.** When you pair, a random key is generated on your Mac and passed to your iPhone through the QR code, or, if you pair by typing a 6-digit code, sent to your iPhone over your Wi-Fi in encrypted form that only your iPhone can open. Each device keeps it in its own Keychain. It never leaves your two devices.
- **Camera.** The iPhone camera is used only to scan the pairing QR code. Nothing is recorded or stored.
- **Couch Remote Pro and the free trial.** Pro is bought through Apple's App Store. Apple handles the payment; the developer receives no personal or payment details, only Apple's usual anonymous sales reports. The app asks the App Store whether this Apple ID owns Pro and which version it first downloaded (people who used Couch Remote before Pro existed keep Pro for free). The start date of the 7-day trial is kept on your iPhone. If usage data is on, PostHog also learns that your trial started, and when.
- **On-device settings.** The iPhone app stores the names of your paired Macs and a few preferences (such as night mode) on the device. The Mac app stores the names of paired iPhones and its own settings on the Mac.
- **Updates (Mac app only).** Once a day the Mac app downloads a small file from GitHub, where it is published, that lists the latest version. If there is a newer one, it downloads it from GitHub, checks its signature, and installs it when you aren't using the remote. These requests contain nothing about you or your Mac (the optional system-profile report of the Sparkle updater is turned off); like any web request, GitHub sees the IP address it comes from. You can turn this off with "Update automatically" in the menu. The iPhone app makes no such request.
- **Feature requests (iPhone app only).** "Request a feature" in the About screen sends nothing until you tap Send. Then it stores your idea, the email address you chose to add (optional), and the app and iOS version in the app's database on Apple's iCloud (CloudKit). Only the developer can read these. The email is used only to reply to you about your idea. Apple attaches an anonymous identifier to the request that is different in every app and does not reveal who you are. To have a request deleted, open an issue or message the developer with roughly what you sent and when. If you aren't signed in to iCloud, the app instead offers to open a pre-filled issue on GitHub, which is public and covered by GitHub's own privacy policy.
- **Mac permissions.** The Mac app asks for Accessibility access so it can move the pointer and press keys on your behalf. It uses this only to carry out the commands you send from your paired iPhone.

## Third parties

Couch Remote uses two third-party SDKs: PostHog in the iPhone app, for the usage data described above, and Sparkle in the Mac app, the open-source updater most Mac apps outside the App Store use. The other outside services are Apple's App Store for purchases and iCloud for feature requests you choose to send, and GitHub for the Mac app's updates (see above).

## Children

Couch Remote is not directed at children and does not ask anyone for personal information. The only contact information it can receive is an email address that someone chooses to add to a feature request. If you believe a child has sent one, contact the developer and it will be deleted.

## Deleting your data

Apart from usage data and any feature requests you sent, everything is stored on your own devices.

- **Pairings.** Use "Forget" on a paired Mac (in the iPhone app) or a paired iPhone (in the Mac app). This deletes the pairing key on that device.
- **Keychain.** Pairing keys and the trial start date are kept in each device's Keychain, which iOS and macOS keep even after an app is deleted. That is why a reinstalled app still knows your Macs and your trial. Use "Forget" before deleting the app to remove the pairing keys. On a Mac, you can also delete the "com.adityakolte.couchremote" items in the Keychain Access app.
- **Settings.** Preferences such as night mode are deleted with the app.
- **Usage data.** Turn off "Share usage data" to stop it. The random ID and your choice are kept in the iPhone's Keychain, so they also survive deleting the app. To have what was already sent deleted, contact the developer with roughly when you used the app. Events carry no name, so it may not be possible to find all of yours. Issues on GitHub are public, so don't post your IP address there.
- **Feature requests.** To have one deleted, contact the developer (see "Feature requests" above).

## Changes

If this policy changes, the updated version will be published at this address with a new date.

## Contact

Questions: open an issue at https://github.com/cranberryrum/couch-remote/issues
