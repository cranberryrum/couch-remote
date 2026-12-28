# Usage events

The iPhone app, its widgets and its share sheet send usage events to PostHog. The list lives in
`Analytics.Event` (`RemoteShared/Analytics.swift`). The Mac app sends nothing.

They go to the PostHog project **Couch Remote** (US, project 397914). Its token is `Analytics.projectToken`;
set that to nil and nothing is sent.

PostHog stores the sender's IP address (`$ip`) with every event, so don't call this data anonymous.
`PRIVACY.md`, the About switch and the App Privacy answers all say so. If the project's "Discard client
IP data" setting is ever turned on, update them.

## The questions these answer

| Question | Look at |
|---|---|
| Where do new people get stuck? | Funnel: `app_opened` (is_first_open) → `setup_stage_reached` (ready) → `pairing_started` → `mac_paired` → `first_action_sent` |
| Do people come back? | Retention on `mac_connected` |
| Which features earn their place? | `remote_action_used` by `action` (people, and sum of `count`) |
| Are widgets, controls, Shortcuts and the share sheet used, and do they work? | `quick_action_used` by `source`, then by `result` |
| What makes people buy? | Funnel: `paywall_shown` → `purchase_started` → `purchase_completed`, by `trigger` and `feature` |
| Does the trial convert? | Funnel: `trial_started` → `purchase_completed`, 14-day window |
| What breaks? | `connection_failed` by `reason`; `connection_dropped` per `mac_connected` |

## On every event

`surface` (app, widget_extension, share_extension), `plan` (not_started, trial, free, pro,
early_supporter; unknown until the app has run), `build_type` (debug, release). PostHog adds the app
version, iOS version, device model, language and time zone.

In PostHog, filter out `build_type = debug` as test traffic. The app and its extensions share one
random ID, so a widget tap and an app open count as one person.

## The events

### Opening the app
| Event | When | Properties |
|---|---|---|
| `app_opened` | Launch, or back from the background | is_first_open, is_cold_start, days_since_first_open, paired_macs |
| `app_updated` | First open on a new version | from_version |
| `link_opened` | A `couchremote://` link opened the app | target: remote, pro, pairing, other |
| `daily_snapshot` | Once a day | paired_macs, widgets, widget_kinds, controls, night_mode, air_mouse, voice_over |

### Setup and pairing
| Event | When | Properties |
|---|---|---|
| `setup_stage_reached` | Setup screen moves on (once per stage per launch) | stage: looking, needs_access, ready |
| `setup_help_opened` | "Mac not showing up?" | |
| `mac_app_sheet_opened`, `mac_app_link_sent` | Getting the Mac app | how: share, copy |
| `scanner_opened`, `camera_permission_answered`, `qr_rejected` | Scanning | allowed |
| `code_entry_opened`, `code_submitted` | 6-digit code | camera_off; result |
| `local_network_denied` | iOS blocks the local network (once per launch) | has_paired_mac |
| `pairing_started`, `mac_paired` | A pairing begins, then works | method: scanner, code, camera_app; is_first_mac, is_re_pair, is_replacement |
| `first_action_sent` | The first key or gesture ever | action, kind, seconds_after_connecting |

### Connecting
| Event | When | Properties |
|---|---|---|
| `mac_connected` | A session starts | from: tap, link, pair, resume; seconds; mac_protocol |
| `connection_failed` | It never connected | reason, from, seconds |
| `connection_dropped` | Lost mid-session, retrying | |

### The remote
| Event | When | Properties |
|---|---|---|
| `remote_session_ended` | Leaving the remote | reason, seconds, actions, actions_used, pages_opened, drops, latency_ms |
| `remote_action_used` | At session end, one per key or gesture used | action, kind: key, gesture, menu; count |
| `sleep_timer_set`, `sleep_timer_cancelled` | | minutes |
| `night_mode_changed`, `air_mouse_changed`, `pointer_size_changed` | | on; size |
| `sound_output_selected` | | kind (never the name) |
| `sent_to_mac` | "Paste on Mac" | kind: text, link; result |
| `mac_app_action` | Apps page or list | action: open, hide, quit |
| `power_action_used` | Power page | action |
| `mac_renamed`, `mac_forgotten`, `free_mac_chosen` | My Macs | paired_macs; from |

### Outside the app
| Event | When | Properties |
|---|---|---|
| `quick_action_used` | A widget, control, shortcut or share ran | source: widget, control, shortcut, share_sheet; action; widget; result; seconds |

`shortcut` includes Siri. `result` is ok, no_mac, not_reachable, rejected, accessibility_off, mac_… (why the Mac hung up), mac_too_old, too_long,
needs_pro, nothing_to_send or error.

### Pro
| Event | When | Properties |
|---|---|---|
| `trial_started` | First connection | |
| `paywall_shown`, `paywall_closed` | | trigger: browse, locked_feature, trial_ended; feature; seconds, features_viewed, last_feature, bought |
| `paywall_feature_viewed` | A swipe or arrow, not the demo moving by itself | viewed |
| `paywall_price_failed` | The App Store gave no price | |
| `purchase_started`, `purchase_completed` | | trigger, feature, price, currency; was_pending |
| `purchase_failed` | | reason: cancelled, pending, unverified, store_not_reachable, error |
| `purchases_restored`, `purchase_refunded` | | found |

### Growth
`about_opened`, `about_link_tapped` (link), `review_prompt_requested` (good_sessions; iOS decides
whether to show it), `feature_requested` (result: ok, failed, github).

## Rules for a new event

1. Say which question it answers. If there isn't one, don't add it.
2. Add it to `Analytics.Event` and to this page.
3. Never send what someone typed, copied, shared or searched, or the name of a Mac, app or speaker.
   If it's a new kind of data, update `PRIVACY.md`, the three `PrivacyInfo.xcprivacy` files and the
   App Store privacy answers first.
4. For anything that repeats, count it in `UsageSession`. Don't send one event per press.

## Testing without PostHog

Debug builds log each event (subsystem `com.adityakolte.couchremote.ios`, category `analytics`).
Launch with `COUCHREMOTE_DEBUG_ANALYTICS_HOST=http://127.0.0.1:8787` to send to a local server
instead; the widgets and share sheet follow. `off` undoes it.
