# Privacy Policy

_Last updated: 5 December 2026_

Couch Remote is an iPhone app and a Mac menu-bar app that let you control your own Mac from your own iPhone. It is built so that nobody, including its developer, receives your data, apart from a feature request you choose to send.

## What we collect

Only a feature request, and only if you send one. Couch Remote has no accounts, no servers of its own, no analytics, no advertising and no tracking. The developer cannot see what you do in the app.

## What the apps do with your data

- **Local network.** The iPhone and Mac apps talk directly to each other over your Wi-Fi network. Cursor movements, key presses and the text you type are sent only to your paired Mac. They are encrypted with a key that only your iPhone and Mac share, and they never pass through any server.
- **App switcher, links and clipboard.** While the Apps page or list is open, the Mac app sends your iPhone the names and icons of the apps on the Mac, so you can pick one. Links and text you send to the Mac (with "Paste on Mac", the share sheet or Shortcuts) go to the Mac's browser or clipboard. All of this travels only between your iPhone and your paired Mac, encrypted like everything else; the iPhone keeps app icons in its cache so they show faster next time.
- **Controls, Shortcuts and the share sheet.** These parts of the iPhone app connect to your Mac the same way the app does. To do that they read the pairing key from the iPhone's Keychain, in a group shared only by Couch Remote's own parts.
- **Pairing key.** When you pair, a random key is generated on your Mac and passed to your iPhone through the QR code, or, if you pair by typing a 6-digit code, sent to your iPhone over your Wi-Fi in encrypted form that only your iPhone can open. Each device keeps it in its own Keychain. It never leaves your two devices.
- **Camera.** The iPhone camera is used only to scan the pairing QR code. Nothing is recorded or stored.
- **Couch Remote Pro and the free trial.** Pro is bought through Apple's App Store. Apple handles the payment; the developer receives no personal or payment details, only Apple's usual anonymous sales reports. The app asks the App Store whether this Apple ID owns Pro and which version it first downloaded (people who used Couch Remote before Pro existed keep Pro for free). The start date of the 7-day trial is stored only on your iPhone.
- **On-device settings.** The iPhone app stores the names of your paired Macs and a few preferences (such as night mode) on the device. The Mac app stores the names of paired iPhones and its own settings on the Mac.
- **Updates (Mac app only).** Once a day the Mac app downloads a small file from GitHub, where it is published, that lists the latest version. If there is a newer one, it downloads it from GitHub, checks its signature, and installs it when you aren't using the remote. These requests contain nothing about you or your Mac (the optional system-profile report of the Sparkle updater is turned off); like any web request, GitHub sees the IP address it comes from. You can turn this off with "Update automatically" in the menu. The iPhone app makes no such request.
- **Feature requests (iPhone app only).** "Request a feature" in the About screen sends nothing until you tap Send. Then it stores your idea, the email address you chose to add (optional), and the app and iOS version in the app's database on Apple's iCloud (CloudKit). Only the developer can read these. The email is used only to reply to you about your idea. Apple attaches an anonymous identifier to the request that is different in every app and does not reveal who you are. To have a request deleted, open an issue or message the developer with roughly what you sent and when. If you aren't signed in to iCloud, the app instead offers to open a pre-filled issue on GitHub, which is public and covered by GitHub's own privacy policy.
- **Mac permissions.** The Mac app asks for Accessibility access so it can move the pointer and press keys on your behalf. It uses this only to carry out the commands you send from your paired iPhone.

## Third parties

Couch Remote uses no third-party SDKs except Sparkle, the open-source updater most Mac apps outside the App Store use, and shares nothing with anyone. The only outside services are Apple's App Store for purchases and iCloud for feature requests you choose to send, and GitHub for the Mac app's updates (see above).

## Children

Couch Remote is not directed at children and does not ask anyone for personal information. The only personal information it can receive is an email address that someone chooses to add to a feature request. If you believe a child has sent one, contact the developer and it will be deleted.

## Deleting your data

Apart from any feature requests you sent, everything is stored on your own devices.

- **Pairings.** Use "Forget" on a paired Mac (in the iPhone app) or a paired iPhone (in the Mac app). This deletes the pairing key on that device.
- **Keychain.** Pairing keys and the trial start date are kept in each device's Keychain, which iOS and macOS keep even after an app is deleted. That is why a reinstalled app still knows your Macs and your trial. Use "Forget" before deleting the app to remove the pairing keys. On a Mac, you can also delete the "com.adityakolte.couchremote" items in the Keychain Access app.
- **Settings.** Preferences such as night mode are deleted with the app.
- **Feature requests.** To have one deleted, contact the developer (see "Feature requests" above).

## Changes

If this policy changes, the updated version will be published at this address with a new date.

## Contact

Questions: open an issue at https://github.com/cranberryrum/couch-remote/issues
