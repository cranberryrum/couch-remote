// Couch Remote — Framer code component for adityakolte.com/sides/couch-remote
//
// How to use: in Framer, Assets → Code → "+" → New component, name it CouchRemotePage,
// replace everything with this file, then drag it onto a new page (Width: Fill, Height: Fit).
// Keep your site's nav and footer on the page; this is only the body in between.
//
// Images load from the public GitHub repo by default. To serve them from Framer instead,
// pick images in the component's properties panel (Icon, Screen 1–5).
// The layout responds to the component's own width (container queries), so it works on
// every breakpoint, in the canvas and on the live site.

import { addPropertyControls, ControlType } from "framer"

const CDN = "https://cdn.jsdelivr.net/gh/cranberryrum/couch-remote@main"
const DEFAULTS = {
    icon: `${CDN}/docs/icon.png`,
    shots: [
        `${CDN}/appstore-screenshots/iphone-dynamic-island-v2/clean/1206x2622/01-remote.png`,
        `${CDN}/appstore-screenshots/iphone-dynamic-island-v2/clean/1206x2622/02-controls.png`,
        `${CDN}/appstore-screenshots/iphone-dynamic-island-v2/clean/1206x2622/03-keyboard.png`,
        `${CDN}/appstore-screenshots/iphone-dynamic-island-v2/clean/1206x2622/04-display.png`,
        `${CDN}/appstore-screenshots/iphone-dynamic-island-v2/clean/1206x2622/05-my-macs.png`,
    ],
}

const SHOTS = [
    { caption: "trackpad + media row", alt: "The main screen: a large trackpad with play, seek and volume buttons below it." },
    { caption: "controls sheet", alt: "The Controls sheet with fullscreen, mute, captions, escape, tab switching, brightness, zoom, sleep timer and night mode." },
    { caption: "type with your phone", alt: "Typing on the Mac with the iPhone keyboard, with an Esc, Tab, arrows and Command row." },
    { caption: "brightness & zoom", alt: "Brightness and zoom controls for the Mac display." },
    { caption: "several Macs, one remote", alt: "My Macs: a list of paired Macs with online status and a Connect button." },
]

const FEATURES = [
    {
        title: "a trackpad that feels like one",
        body: "pointer acceleration, tap to click, two-finger tap to right-click, two-finger scroll with momentum, pinch to zoom, tap-then-hold to drag. motion goes out once per display frame, so it keeps up on a 120hz screen.",
    },
    {
        title: "movie-night buttons",
        body: "play/pause, seek and volume sit in one row and use the system media keys, so whatever the browser is playing responds. fullscreen, captions, mute, tabs and brightness live in a pull-up sheet.",
    },
    {
        title: "the real iOS keyboard",
        body: "what you type is diffed against what's already sent, so autocorrect, predictive text and dictation corrections land correctly on the Mac. emoji and any language work.",
    },
    {
        title: "a sleep timer the Mac keeps",
        body: "the timer runs on the Mac, so it still puts it to sleep after your phone locks. plus a true-black night mode, and the phone is allowed to auto-lock.",
    },
]

const STATS = [
    { value: "2", label: "native apps, one shared package" },
    { value: "0", label: "third-party dependencies" },
    { value: "~2 wks", label: "from first commit to App Store submission" },
    { value: "0.3.2", label: "current version, on iPhone and Mac" },
]

type Img = { src?: string; srcSet?: string; alt?: string } | undefined

interface Props {
    icon?: Img
    shot1?: Img
    shot2?: Img
    shot3?: Img
    shot4?: Img
    shot5?: Img
    backHref?: string
    appStoreUrl?: string
    dmgUrl?: string
    githubUrl?: string
    twitterUrl?: string
    style?: React.CSSProperties
}

/**
 * @framerSupportedLayoutWidth any-prefer-fixed
 * @framerSupportedLayoutHeight auto
 * @framerIntrinsicWidth 900
 */
export default function CouchRemotePage(props: Props) {
    const {
        backHref = "https://adityakolte.com/sides",
        appStoreUrl = "https://apps.apple.com/app/couch-cursor/id6828748924",
        dmgUrl = "https://github.com/cranberryrum/couch-remote/releases/latest/download/CouchRemote.dmg",
        githubUrl = "https://github.com/cranberryrum/couch-remote",
        twitterUrl = "https://twitter.com/adityakvlte",
        style,
    } = props
    const pick = (img: Img, fallback: string) => ({ src: img?.src || fallback, srcSet: img?.src ? img.srcSet : undefined })
    const icon = pick(props.icon, DEFAULTS.icon)
    const shots = [props.shot1, props.shot2, props.shot3, props.shot4, props.shot5].map((s, i) => pick(s, DEFAULTS.shots[i]))
    const ext = { target: "_blank", rel: "noopener" }

    return (
        <div className="cr" style={style}>
            <style>{CSS}</style>
            <div className="cr-in">
                <a className="cr-back" href={backHref}>← sides</a>

                <header className="cr-top">
                    <img className="cr-icon" src={icon.src} srcSet={icon.srcSet} width={64} height={64} alt="Couch Remote app icon" />
                    <h1>couch remote</h1>
                    <p className="cr-sub">your iPhone as a trackpad, keyboard &amp; media remote for your Mac</p>

                    <div className="cr-scene" role="img" aria-label="A finger moves on the iPhone's trackpad and the cursor moves on the Mac across the room.">
                        <div className="cr-mac">
                            <div className="cr-lid">
                                <div className="cr-screen">
                                    <div className="cr-menubar">
                                        <span className="cr-mb-l"><i /><i /><i /><i /></span>
                                        <span className="cr-mb-r"><i /><i /><img src={icon.src} alt="" /><i className="cr-clock" /></span>
                                    </div>
                                    <div className="cr-win">
                                        <div className="cr-win-bar"><i /><i /><i /><span /></div>
                                        <div className="cr-video">
                                            <div className="cr-play" />
                                            <div className="cr-progress"><span /></div>
                                        </div>
                                    </div>
                                    <svg className="cr-cursor" viewBox="0 0 12 18" aria-hidden="true"><path d="M1 1v14l3.6-3.4L7 17l2.4-1-2.3-5.2H12z" fill="#000" stroke="#fff" strokeWidth="1.2" strokeLinejoin="round" /></svg>
                                    <div className="cr-notch" />
                                </div>
                            </div>
                            <div className="cr-base"><span /></div>
                        </div>
                        <div className="cr-phone">
                            <div className="cr-phone-in">
                                <div className="cr-app">
                                    <div className="cr-status"><b>9:41</b><span><i /><i /><i /></span></div>
                                    <div className="cr-app-head"><span className="cr-dot" />MacBook Pro</div>
                                    <div className="cr-pad"><div className="cr-touch" /></div>
                                    <div className="cr-media"><i className="cr-m-back" /><i className="cr-m-play" /><i className="cr-m-fwd" /><i className="cr-m-vol" /></div>
                                    <div className="cr-home" />
                                </div>
                                <div className="cr-island" />
                            </div>
                        </div>
                    </div>

                    <div className="cr-dl">
                        <a className="cr-store" href={appStoreUrl} {...ext}>
                            <svg viewBox="0 0 16 16" fill="currentColor" aria-hidden="true"><path d="M11.18 8.5c-.02-1.6 1.3-2.37 1.36-2.41-.74-1.09-1.9-1.24-2.31-1.25-.98-.1-1.92.58-2.42.58-.5 0-1.27-.57-2.09-.55-1.07.02-2.07.63-2.62 1.59-1.12 1.95-.29 4.82.8 6.4.53.77 1.17 1.64 2 1.61.8-.03 1.11-.52 2.08-.52.97 0 1.25.52 2.1.5.87-.01 1.42-.78 1.95-1.56.61-.89.86-1.76.88-1.8-.02-.01-1.69-.65-1.71-2.58zM9.6 3.81c.44-.54.74-1.28.66-2.03-.64.03-1.42.43-1.88.96-.41.47-.77 1.24-.67 1.97.71.06 1.44-.36 1.89-.9z" /></svg>
                            <span><small>Download on the</small>App Store</span>
                        </a>
                        <a className="cr-store" href={dmgUrl}>
                            <svg viewBox="0 0 16 16" fill="currentColor" aria-hidden="true"><path d="M11.18 8.5c-.02-1.6 1.3-2.37 1.36-2.41-.74-1.09-1.9-1.24-2.31-1.25-.98-.1-1.92.58-2.42.58-.5 0-1.27-.57-2.09-.55-1.07.02-2.07.63-2.62 1.59-1.12 1.95-.29 4.82.8 6.4.53.77 1.17 1.64 2 1.61.8-.03 1.11-.52 2.08-.52.97 0 1.25.52 2.1.5.87-.01 1.42-.78 1.95-1.56.61-.89.86-1.76.88-1.8-.02-.01-1.69-.65-1.71-2.58zM9.6 3.81c.44-.54.74-1.28.66-2.03-.64.03-1.42.43-1.88.96-.41.47-.77 1.24-.67 1.97.71.06 1.44-.36 1.89-.9z" /></svg>
                            <span><small>Download for</small>macOS</span>
                        </a>
                    </div>
                    <p className="cr-dl-meta">
                        free · iPhone on iOS 17+, Mac on macOS 14+ · <a href={githubUrl} {...ext}>source on GitHub</a>
                    </p>
                </header>

                <p className="cr-lede cr-text">
                    the laptop is across the room, or shut and plugged into a monitor. i'm in bed with youtube or netflix
                    playing in a browser, and i don't want to get up to pause, skip, fix the volume or type a search. so i
                    built two small native apps that let my phone do it, over wi-fi.
                </p>

                <div className="cr-chips">
                    <span>iOS 17+ &amp; macOS 14+</span>
                    <span>Swift 6 · SwiftUI</span>
                    <span>no third-party code</span>
                    <span>Nov 2026</span>
                </div>

                <section>
                    <h2>the app</h2>
                    <p className="cr-text cr-muted">the phone is the controller: a full-screen trackpad, one calm row of playback buttons, and everything else one tap away.</p>
                    <div className="cr-shots">
                        {shots.map((s, i) => (
                            <figure key={i}>
                                <img src={s.src} srcSet={s.srcSet} loading="lazy" alt={SHOTS[i].alt} />
                                <figcaption>{SHOTS[i].caption}</figcaption>
                            </figure>
                        ))}
                    </div>
                </section>

                <section>
                    <h2>what it does</h2>
                    <div className="cr-grid">
                        {FEATURES.map((f) => (
                            <div className="cr-card" key={f.title}>
                                <h3>{f.title}</h3>
                                <p>{f.body}</p>
                            </div>
                        ))}
                    </div>
                </section>

                <section>
                    <h2>a remote that can type shouldn't be open to the whole wi-fi</h2>
                    <p className="cr-text">
                        laptops join café and office networks, so this was the part i spent the most care on. nothing is
                        trusted by default. you pair once by scanning a QR code the Mac shows for five minutes; that code
                        carries a random key only the two devices share, kept in the Keychain on both sides.
                    </p>
                    <div className="cr-flow" role="img" aria-label="iPhone connects to the Mac menu-bar app over TLS with a pre-shared key on local Wi-Fi; the Mac turns messages into real mouse, keyboard and media-key events.">
                        <div className="cr-node"><b>iPhone</b><span>trackpad, keys, media</span></div>
                        <div className="cr-wire"><div className="cr-line" /><span>TLS 1.2 + pre-shared key · local wi-fi</span></div>
                        <div className="cr-node"><b>Mac menu-bar app</b><span>real mouse, keyboard &amp; media-key events</span></div>
                    </div>
                    <p className="cr-text cr-gap">
                        every connection is encrypted with no plaintext fallback, and the phone has to prove which pairing it
                        is before the Mac lets it take over, so a half-open connection can never kick out the phone you're
                        actually holding. no accounts, no servers in between, no ads.
                    </p>
                </section>

                <section>
                    <h2>how it's built</h2>
                    <ul className="cr-list cr-text">
                        <li>Swift 6 and SwiftUI on both sides, Network.framework for Bonjour discovery and the encrypted transport.</li>
                        <li>one shared Swift package, <code>RemoteKit</code>, holds the wire protocol, the pairing rules and the transport. it's unit tested, including real TLS handshakes with the right key, a wrong key and a plaintext peer.</li>
                        <li>a small hand-rolled binary protocol that tolerates version drift: an older app skips messages it doesn't know, so a new phone still works with an old Mac, minus the new feature.</li>
                        <li>every feel constant (cursor speed, scroll gain, momentum, tap and drag thresholds) lives in one <code>Tuning.swift</code>, so tuning the trackpad was a matter of editing numbers and trying it from the couch.</li>
                        <li>the Mac app needs Accessibility permission and can't be sandboxed, so it ships as a notarized DMG from GitHub, and it checks for updates once a day without installing anything on its own.</li>
                    </ul>
                    <div className="cr-stats">
                        {STATS.map((s) => (
                            <div className="cr-stat" key={s.label}><b>{s.value}</b><span>{s.label}</span></div>
                        ))}
                    </div>
                </section>

                <section>
                    <h2>try it</h2>
                    <p className="cr-text">
                        get <a href={appStoreUrl} {...ext}>Couch Cursor on the App Store</a> (free, that's the iPhone app's
                        store name), install the <a href={dmgUrl}>Mac app</a>, then pair from its menu-bar icon. it's MIT
                        licensed and the <a href={githubUrl} {...ext}>code is on GitHub</a>. built for one person's couch, so
                        expect a rough edge or two. more things i've made are at{" "}
                        <a href={backHref}>adityakolte.com/sides</a>.
                    </p>
                </section>

                <nav className="cr-pager" aria-label="More">
                    <a className="cr-btn cr-ghost" href={backHref}>← more at adityakolte.com/sides</a>
                    <a className="cr-btn cr-primary" href={twitterUrl} {...ext}>tell me what you think</a>
                </nav>
            </div>
        </div>
    )
}

addPropertyControls(CouchRemotePage, {
    icon: { type: ControlType.ResponsiveImage, title: "Icon" },
    shot1: { type: ControlType.ResponsiveImage, title: "Screen 1" },
    shot2: { type: ControlType.ResponsiveImage, title: "Screen 2" },
    shot3: { type: ControlType.ResponsiveImage, title: "Screen 3" },
    shot4: { type: ControlType.ResponsiveImage, title: "Screen 4" },
    shot5: { type: ControlType.ResponsiveImage, title: "Screen 5" },
    backHref: { type: ControlType.String, title: "Back link", defaultValue: "https://adityakolte.com/sides" },
    appStoreUrl: { type: ControlType.String, title: "App Store", defaultValue: "https://apps.apple.com/app/couch-cursor/id6828748924" },
    dmgUrl: { type: ControlType.String, title: "Mac DMG", defaultValue: "https://github.com/cranberryrum/couch-remote/releases/latest/download/CouchRemote.dmg" },
    githubUrl: { type: ControlType.String, title: "GitHub", defaultValue: "https://github.com/cranberryrum/couch-remote" },
    twitterUrl: { type: ControlType.String, title: "Twitter", defaultValue: "https://twitter.com/adityakvlte" },
})

// Everything is scoped under .cr. Sizes follow the component's width via container queries.
const CSS = `
.cr {
  --ink: #111110; --body: rgb(61, 60, 60); --ink-2: #4a4a48; --ink-3: #787775; --soft: rgb(137, 136, 135);
  --line: rgba(0, 0, 0, 0.08); --card: #fff; --ease: cubic-bezier(0.23, 1, 0.32, 1);
  container-type: inline-size; width: 100%;
  font: 500 18px/1.55 "Inter Display", "Inter", -apple-system, BlinkMacSystemFont, sans-serif;
  letter-spacing: -0.2px; color: var(--body);
  -webkit-font-smoothing: antialiased; -moz-osx-font-smoothing: grayscale;
}
.cr *, .cr *::before, .cr *::after { box-sizing: border-box; }
.cr img { display: block; max-width: 100%; }
.cr h1, .cr h2, .cr h3 { margin: 0; font-weight: 500; color: var(--ink); text-wrap: balance; font-family: inherit; }
.cr p { margin: 0; text-wrap: pretty; }
.cr a { color: inherit; }
.cr a:focus-visible { outline: 2px solid #0066ff; outline-offset: 3px; border-radius: 8px; }
.cr-in { max-width: 900px; margin: 0 auto; padding: 0 16px; }
.cr-text { max-width: 640px; }
.cr-muted { color: var(--soft); }

.cr-back { display: inline-flex; font-size: 16px; color: var(--ink-3) !important; text-decoration: none; transition: color 150ms ease-out; }

/* ---------- dark hero ---------- */
.cr-top {
  margin-top: 24px; position: relative; overflow: hidden; text-align: center;
  background: radial-gradient(120% 70% at 50% 62%, #262624 0%, #121211 55%, #0b0b0a 100%);
  border-radius: 28px; padding: 48px 40px 36px; color: #a3a29e;
  box-shadow: 0 0 0 1px rgba(0,0,0,0.9), 0 30px 60px -30px rgba(0,0,0,0.45);
}
.cr-icon { width: 64px; height: 64px; border-radius: 15px; margin: 0 auto; box-shadow: 0 0 0 0.5px rgba(255,255,255,0.12), 0 8px 24px rgba(0,0,0,0.5); }
.cr-top h1 { margin-top: 18px; color: #fff; font-size: 44px; line-height: 1.1; letter-spacing: -1.4px; }
.cr-sub { margin: 10px auto 0 !important; max-width: 440px; color: #a3a29e; font-size: 18px; line-height: 1.4; }
.cr-lede { margin-top: 48px !important; font-size: 20px; line-height: 1.5; letter-spacing: -0.3px; }

/* scene: everything inside is sized in cqw of the scene, so it scales as one picture */
.cr-scene { container-type: inline-size; position: relative; width: 100%; max-width: 680px; margin: 40px auto 0; aspect-ratio: 100 / 58; }

.cr-mac { position: absolute; left: 3cqw; bottom: 0; width: 78cqw; }
.cr-lid {
  background: #0c0c0c; border-radius: 2.6cqw 2.6cqw 0 0; padding: 1.15cqw 1.15cqw 1.6cqw;
  box-shadow: inset 0 0 0 0.25cqw #2c2c2e, inset 0 0 0 0.4cqw #0c0c0c, 0 0 0 0.18cqw #4a4a4d;
}
.cr-screen {
  position: relative; aspect-ratio: 16 / 10; border-radius: 1.2cqw 1.2cqw 0.4cqw 0.4cqw; overflow: hidden;
  background: radial-gradient(90% 120% at 15% 110%, #f39b6d 0%, transparent 55%), radial-gradient(80% 90% at 95% 0%, #5b6cff 0%, transparent 60%), linear-gradient(160deg, #2a2f6b 0%, #6b3f8f 55%, #c4677a 100%);
}
.cr-notch { position: absolute; top: 0; left: 50%; transform: translateX(-50%); width: 12%; height: 3.6%; background: #0c0c0c; border-radius: 0 0 0.8cqw 0.8cqw; }
.cr-menubar { position: absolute; inset: 0 0 auto; height: 3.6%; background: rgba(20,20,30,0.35); backdrop-filter: blur(8px); display: flex; align-items: center; justify-content: space-between; padding: 0 1.4cqw; }
.cr-menubar span { display: flex; align-items: center; gap: 1.1cqw; height: 100%; }
.cr-menubar i { display: block; width: 2.6cqw; height: 0.5cqw; border-radius: 0.3cqw; background: rgba(255,255,255,0.75); }
.cr-mb-l i:first-child { width: 0.9cqw; height: 0.9cqw; border-radius: 50%; background: #fff; }
.cr-menubar img { width: 1.35cqw; height: 1.35cqw; border-radius: 0.3cqw; box-shadow: 0 0 0 0.25cqw rgba(255,255,255,0.35); }
.cr-menubar .cr-clock { width: 3.6cqw; }
.cr-win {
  position: absolute; left: 8%; right: 8%; top: 10%; bottom: 9%; border-radius: 1cqw; overflow: hidden;
  background: #18181a; box-shadow: 0 0 0 0.12cqw rgba(255,255,255,0.12), 0 2cqw 4cqw rgba(0,0,0,0.45);
}
.cr-win-bar { height: 7%; display: flex; align-items: center; gap: 0.6cqw; padding: 0 1.2cqw; background: #232326; }
.cr-win-bar i { width: 0.85cqw; height: 0.85cqw; border-radius: 50%; background: #ff5f57; }
.cr-win-bar i:nth-child(2) { background: #febc2e; }
.cr-win-bar i:nth-child(3) { background: #28c840; }
.cr-win-bar span { margin: 0 auto; width: 30%; height: 45%; border-radius: 0.5cqw; background: #343438; }
.cr-video {
  position: relative; height: 93%;
  background: radial-gradient(60% 80% at 70% 35%, #ffb36b 0%, transparent 60%), radial-gradient(70% 70% at 20% 80%, #1f4b6e 0%, transparent 70%), linear-gradient(180deg, #3b2b4f 0%, #1a1a2a 100%);
}
.cr-play { position: absolute; left: 50%; top: 46%; transform: translate(-50%, -50%); width: 6cqw; height: 6cqw; border-radius: 50%; background: rgba(0,0,0,0.35); backdrop-filter: blur(6px); }
.cr-play::after { content: ""; position: absolute; left: 40%; top: 30%; border-style: solid; border-width: 1.2cqw 0 1.2cqw 2cqw; border-color: transparent transparent transparent #fff; }
.cr-progress { position: absolute; left: 4%; right: 4%; bottom: 7%; height: 0.45cqw; border-radius: 1cqw; background: rgba(255,255,255,0.3); }
.cr-progress span { display: block; height: 100%; width: 62%; border-radius: inherit; background: #fff; transform-origin: left; animation: cr-prog 8s linear infinite; }
.cr-cursor { position: absolute; left: 50%; top: 50%; width: 1.7cqw; filter: drop-shadow(0 0.2cqw 0.3cqw rgba(0,0,0,0.4)); animation: cr-cursor 5s cubic-bezier(0.45, 0, 0.55, 1) infinite; }
.cr-base {
  position: relative; height: 2.2cqw; margin: 0 -7%;
  background: linear-gradient(180deg, #d9dadc 0%, #b9babd 45%, #8d8e91 100%);
  border-radius: 0.3cqw 0.3cqw 2.4cqw 2.4cqw / 0.3cqw 0.3cqw 1.6cqw 1.6cqw;
  box-shadow: 0 1.8cqw 3cqw -1cqw rgba(0,0,0,0.7);
}
.cr-base span { position: absolute; left: 50%; top: 0; transform: translateX(-50%); width: 15%; height: 45%; border-radius: 0 0 1cqw 1cqw; background: linear-gradient(180deg, #9d9ea1, #b6b7ba); }

.cr-phone {
  position: absolute; right: 3cqw; bottom: -1cqw; width: 21cqw; aspect-ratio: 1206 / 2510;
  border-radius: 3.8cqw; padding: 0.55cqw; transform: rotate(5deg); transform-origin: bottom center;
  background: linear-gradient(135deg, #9a9a9f 0%, #4d4d52 30%, #2b2b2e 60%, #7d7d82 100%);
  box-shadow: 0 3cqw 5cqw -1.5cqw rgba(0,0,0,0.85), -1cqw 0 3cqw rgba(0,0,0,0.35);
}
.cr-phone::before, .cr-phone::after { content: ""; position: absolute; width: 0.35cqw; border-radius: 0.3cqw; background: #5a5a5f; }
.cr-phone::before { left: -0.3cqw; top: 22%; height: 9%; box-shadow: 0 6cqw 0 #5a5a5f; }
.cr-phone::after { right: -0.3cqw; top: 30%; height: 14%; }
.cr-phone-in { position: relative; width: 100%; height: 100%; border-radius: 3.3cqw; padding: 0.6cqw; background: #000; overflow: hidden; }
.cr-app { position: relative; width: 100%; height: 100%; border-radius: 2.8cqw; overflow: hidden; background: linear-gradient(180deg, #17171a 0%, #0d0d0f 100%); display: flex; flex-direction: column; padding: 0 1.2cqw 0.9cqw; }
.cr-status { height: 7%; display: flex; align-items: center; justify-content: space-between; padding: 0 1.6cqw; color: #fff; }
.cr-status b { font-size: 1.05cqw; font-weight: 600; letter-spacing: 0; }
.cr-status span { display: flex; gap: 0.35cqw; }
.cr-status i { width: 0.75cqw; height: 0.5cqw; border-radius: 0.15cqw; background: #fff; }
.cr-status i:last-child { width: 1.4cqw; }
.cr-app-head { margin-top: 1.4cqw; display: flex; align-items: center; gap: 0.6cqw; padding: 0 0.4cqw; color: #fff; font-size: 1.15cqw; font-weight: 600; letter-spacing: -0.02cqw; text-align: left; white-space: nowrap; }
.cr-dot { width: 0.7cqw; height: 0.7cqw; border-radius: 50%; background: #34c759; box-shadow: 0 0 0.6cqw #34c759; }
.cr-pad { position: relative; flex: 1; margin-top: 1.2cqw; border-radius: 2cqw; background: radial-gradient(120% 80% at 50% 0%, #26262b 0%, #1b1b1f 70%); box-shadow: inset 0 0 0 0.12cqw rgba(255,255,255,0.08); }
.cr-media { margin-top: 1cqw; display: grid; grid-template-columns: repeat(4, 1fr); gap: 0.6cqw; }
.cr-media i { position: relative; aspect-ratio: 1.25; border-radius: 1.1cqw; background: #222226; box-shadow: inset 0 0 0 0.1cqw rgba(255,255,255,0.06); }
.cr-media i::after { content: ""; position: absolute; left: 50%; top: 50%; transform: translate(-50%, -50%); }
.cr-m-play { background: #fff !important; }
.cr-m-play::after { border-style: solid; border-width: 0.6cqw 0 0.6cqw 0.95cqw; border-color: transparent transparent transparent #000; margin-left: 0.12cqw; }
.cr-m-back::after, .cr-m-fwd::after { width: 1.3cqw; height: 0.75cqw; background: #fff; clip-path: polygon(0 50%, 50% 0, 50% 50%, 100% 0, 100% 100%, 50% 50%, 50% 100%); }
.cr-m-fwd::after { transform: translate(-50%, -50%) scaleX(-1); }
.cr-m-vol::after { width: 1.2cqw; height: 0.85cqw; background: #fff; clip-path: polygon(0 30%, 30% 30%, 65% 0, 65% 100%, 30% 70%, 0 70%, 0 30%, 78% 35%, 100% 20%, 100% 80%, 78% 65%); }
.cr-home { width: 34%; height: 0.35cqw; border-radius: 1cqw; background: rgba(255,255,255,0.7); margin: 1.1cqw auto 0; }
.cr-island { position: absolute; top: 2.3%; left: 50%; transform: translateX(-50%); width: 30%; height: 3.6%; border-radius: 3cqw; background: #000; }
.cr-touch {
  position: absolute; left: 50%; top: 50%; width: 4.4cqw; height: 4.4cqw; margin: -2.2cqw 0 0 -2.2cqw; border-radius: 50%;
  background: radial-gradient(circle, rgba(255,255,255,0.85) 0%, rgba(255,255,255,0.35) 55%, rgba(255,255,255,0) 72%);
  animation: cr-touch 5s cubic-bezier(0.45, 0, 0.55, 1) infinite;
}
@keyframes cr-cursor {
  0%, 100% { transform: translate(-14cqw, 6cqw); }
  30% { transform: translate(8cqw, -7cqw); }
  55% { transform: translate(14cqw, 4cqw); }
  78% { transform: translate(-2cqw, 9cqw); }
}
@keyframes cr-touch {
  0%, 100% { transform: translate(-4.2cqw, 1.8cqw); }
  30% { transform: translate(2.4cqw, -2.1cqw); }
  55% { transform: translate(4.2cqw, 1.2cqw); }
  78% { transform: translate(-0.6cqw, 2.7cqw); }
}
@keyframes cr-prog { from { transform: scaleX(0.35); } to { transform: scaleX(1); } }

/* white download buttons */
.cr-dl { margin-top: 44px; display: flex; flex-wrap: wrap; justify-content: center; gap: 12px; }
.cr-store {
  display: inline-flex; align-items: center; gap: 10px; height: 56px; min-width: 188px; padding: 0 22px 0 18px; border-radius: 14px;
  background: #fff; color: #000 !important; text-decoration: none; text-align: left;
  transition: background-color 150ms ease-out, transform 160ms var(--ease);
}
.cr-store:active { transform: scale(0.97); }
.cr-store svg { width: 26px; height: 26px; flex: none; margin-top: -3px; }
.cr-store span { display: flex; flex-direction: column; font-size: 21px; font-weight: 600; line-height: 1.05; letter-spacing: -0.4px; }
.cr-store small { font-size: 11.5px; font-weight: 500; letter-spacing: 0; line-height: 1.2; color: #3a3a3a; }
.cr-dl-meta { margin-top: 16px !important; font-size: 14px; color: #7d7c78; }
.cr-dl-meta a { color: #c8c7c3; text-underline-offset: 3px; text-decoration-color: rgba(255,255,255,0.3); }
.cr-top a:focus-visible { outline-color: #fff; }

.cr-chips { margin-top: 24px; display: flex; flex-wrap: wrap; gap: 8px; }
.cr-chips span { font-size: 14px; line-height: 1; color: var(--ink-2); padding: 8px 12px; border-radius: 999px; background: rgba(0,0,0,0.04); }

.cr-btn {
  display: inline-flex; align-items: center; gap: 8px; min-height: 44px; padding: 0 18px; border-radius: 999px;
  text-decoration: none; font-size: 16px; line-height: 1; letter-spacing: -0.2px;
  transition: background-color 150ms ease-out, transform 160ms var(--ease);
}
.cr-btn:active { transform: scale(0.97); }
.cr-btn svg { width: 16px; height: 16px; flex: none; }
.cr-primary { background: var(--ink); color: #fff !important; }
.cr-ghost { background: var(--card); color: var(--ink) !important; box-shadow: inset 0 0 0 1px var(--line); }

.cr section { margin-top: 88px; }
.cr h2 { font-size: 24px; line-height: 1.4; letter-spacing: -0.4px; margin-bottom: 16px; }
.cr-gap { margin-top: 24px !important; }

.cr-shots {
  margin-top: 24px; display: grid; grid-auto-flow: column; grid-auto-columns: calc((100% - 48px) / 5); gap: 12px;
  overflow-x: auto; scroll-snap-type: x mandatory; scrollbar-width: none; padding-bottom: 4px;
}
.cr-shots::-webkit-scrollbar { display: none; }
.cr-shots figure { margin: 0; scroll-snap-align: start; }
.cr-shots img { width: 100%; height: auto; aspect-ratio: 1206 / 2622; border-radius: 18px; background: #1c1c1c; box-shadow: 0 0 0 1px var(--line); }
.cr-shots figcaption { margin-top: 10px; font-size: 14px; line-height: 1.35; color: var(--soft); }

.cr-grid { display: grid; grid-template-columns: repeat(2, 1fr); gap: 12px; }
.cr-card { background: var(--card); border-radius: 20px; padding: 22px 22px 24px; box-shadow: inset 0 0 0 1px var(--line); }
.cr-card h3 { font-size: 18px; line-height: 1.35; letter-spacing: -0.3px; }
.cr-card p { margin-top: 8px; font-size: 16px; line-height: 1.5; color: var(--soft); }

.cr-flow {
  margin-top: 24px; display: grid; grid-template-columns: 1fr auto 1fr; align-items: center; gap: 12px;
  background: var(--card); border-radius: 20px; padding: 24px; box-shadow: inset 0 0 0 1px var(--line);
}
.cr-node { text-align: center; }
.cr-node b { display: block; font-weight: 500; color: var(--ink); font-size: 17px; }
.cr-node span { display: block; margin-top: 2px; font-size: 14px; color: var(--soft); line-height: 1.35; }
.cr-wire { display: flex; flex-direction: column; align-items: center; gap: 6px; min-width: 160px; }
.cr-wire span { font-size: 13px; color: var(--ink-3); white-space: nowrap; }
.cr-line { width: 100%; height: 1px; position: relative; background: repeating-linear-gradient(90deg, #bdbcba 0 6px, transparent 6px 11px); }
.cr-line::after { content: ""; position: absolute; right: -1px; top: -4px; border: 4.5px solid transparent; border-left: 7px solid #bdbcba; border-right: 0; }

.cr-list { padding: 0; margin: 0; list-style: none; }
.cr-list li { position: relative; padding-left: 20px; }
.cr-list li + li { margin-top: 10px; }
.cr-list li::before { content: ""; position: absolute; left: 2px; top: 0.7em; width: 6px; height: 6px; border-radius: 50%; background: #c9c8c6; }
.cr code { font: 500 0.86em/1 ui-monospace, "SF Mono", Menlo, monospace; letter-spacing: 0; padding: 2px 6px; border-radius: 6px; background: rgba(0,0,0,0.05); color: var(--ink-2); }

.cr-stats { margin-top: 24px; display: grid; grid-template-columns: repeat(4, 1fr); gap: 12px; }
.cr-stat { background: var(--card); border-radius: 20px; padding: 20px; box-shadow: inset 0 0 0 1px var(--line); }
.cr-stat b { display: block; font-weight: 500; font-size: 28px; letter-spacing: -0.8px; color: var(--ink); line-height: 1.1; font-variant-numeric: tabular-nums; }
.cr-stat span { display: block; margin-top: 6px; font-size: 14px; color: var(--soft); line-height: 1.35; }

.cr-pager { margin-top: 96px; display: flex; flex-wrap: wrap; justify-content: space-between; gap: 12px; }

@media (hover: hover) and (pointer: fine) {
  .cr-back:hover { color: var(--ink) !important; }
  .cr-primary:hover { background: #2a2a28; }
  .cr-ghost:hover { background: #f2f2f1; }
  .cr-store:hover { background: #e9e9e7; }
  .cr-dl-meta a:hover { color: #fff; }
}
@media (prefers-reduced-motion: reduce) {
  .cr-btn:active, .cr-store:active { transform: none; }
  .cr-cursor, .cr-touch, .cr-progress span { animation: none; }
}

@container (max-width: 720px) {
  .cr { font-size: 17px; }
  .cr-top { padding: 36px 16px 28px; border-radius: 22px; }
  .cr-icon { width: 56px; height: 56px; border-radius: 13px; }
  .cr-top h1 { font-size: 34px; letter-spacing: -1px; }
  .cr-sub { font-size: 16px; }
  .cr-scene { margin-top: 28px; }
  .cr-dl { margin-top: 32px; flex-direction: column; align-items: stretch; }
  .cr-store { justify-content: center; }
  .cr-lede { font-size: 18px; margin-top: 36px !important; }
  .cr section { margin-top: 64px; }
  .cr-shots { grid-auto-columns: 44%; margin-right: -16px; padding-right: 16px; }
  .cr-grid { grid-template-columns: 1fr; }
  .cr-stats { grid-template-columns: repeat(2, 1fr); }
  .cr-flow { grid-template-columns: 1fr; padding: 20px; }
  .cr-wire { min-width: 0; padding: 4px 0; }
  .cr-line { width: 1px; height: 28px; background: repeating-linear-gradient(180deg, #bdbcba 0 6px, transparent 6px 11px); }
  .cr-line::after { right: -4px; top: auto; bottom: -1px; border: 4.5px solid transparent; border-top: 7px solid #bdbcba; border-bottom: 0; }
  .cr-wire span { white-space: normal; text-align: center; }
}
`
