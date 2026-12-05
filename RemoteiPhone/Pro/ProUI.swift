import RemoteKit
import SwiftUI

// MARK: Color

extension Theme {
    /// Pro's one color: a warm gold by day, the night palette's amber at night.
    var pro: Color { night ? Color(red: 0.70, green: 0.45, blue: 0.18) : Color(red: 1.0, green: 0.80, blue: 0.42) }
    var proDeep: Color { night ? Color(red: 0.50, green: 0.30, blue: 0.12) : Color(red: 1.0, green: 0.58, blue: 0.30) }
    var proGradient: LinearGradient {
        LinearGradient(colors: [pro, proDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    /// Text on a gold fill.
    var onPro: Color { night ? .black : Color(red: 0.16, green: 0.10, blue: 0.02) }
}

// MARK: What Pro includes

/// Every Pro feature, in the order the paywall lists them.
enum ProFeature: String, CaseIterable, Identifiable {
    case macs, sleepTimer, nightMode, display, videoKeys, apps, power, widgets, shortcuts, sendToMac,
         volumeButtons, airMouse, pointer, soundOutput, future

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .macs: "laptopcomputer"
        case .sleepTimer: "moon.zzz.fill"
        case .nightMode: "moon.stars.fill"
        case .display: "sun.max.fill"
        case .videoKeys: "captions.bubble.fill"
        case .apps: "square.grid.2x2.fill"
        case .power: "power"
        case .widgets: "widget.small"
        case .shortcuts: "square.2.layers.3d"
        case .sendToMac: "square.and.arrow.up"
        case .volumeButtons: "button.vertical.left.press.fill"
        case .airMouse: "gyroscope"
        case .pointer: "cursorarrow"
        case .soundOutput: "headphones"
        case .future: "sparkles"
        }
    }

    var title: String {
        switch self {
        case .macs: "All your Macs"
        case .sleepTimer: "Sleep timer"
        case .nightMode: "Night mode"
        case .display: "Brightness and zoom"
        case .videoKeys: "Captions and tabs"
        case .apps: "App switcher"
        case .power: "Sleep, lock and power"
        case .widgets: "Widgets and controls"
        case .shortcuts: "Shortcuts and Siri"
        case .sendToMac: "Send to Mac"
        case .volumeButtons: "Volume buttons"
        case .airMouse: "Air Mouse"
        case .pointer: "Bigger pointer"
        case .soundOutput: "Sound output"
        case .future: "Everything new"
        }
    }

    var detail: String {
        switch self {
        case .macs: "Pair as many Macs as you like and switch in a tap."
        case .sleepTimer: "Your Mac sleeps on time, even after your phone locks."
        case .nightMode: "A dim, warm remote that won't light up the room."
        case .display: "Dim the screen or zoom in without getting up."
        case .videoKeys: "Turn on subtitles and hop between browser tabs."
        case .apps: "Open, switch to and quit your Mac's apps from the couch."
        case .power: "Sleep, lock, restart or shut down the Mac, or just turn its screen off."
        case .widgets: "Play, pause and change the volume from the Home Screen, Lock Screen and Control Center."
        case .shortcuts: "Run Mac commands, open links and apps from Shortcuts, Siri and automations."
        case .sendToMac: "Share a link or text from any app and it lands on the Mac."
        case .volumeButtons: "Your iPhone's volume buttons turn the Mac up and down."
        case .airMouse: "Point your phone to move the pointer, like a TV remote."
        case .pointer: "Make the Mac's pointer easy to see from across the room."
        case .soundOutput: "Switch the Mac between speakers, headphones, AirPods and the TV."
        case .future: "Every Pro feature added from here on is included."
        }
    }

    /// The paywall headline when you tap this locked feature.
    var lockedHeadline: String {
        switch self {
        case .macs: "All your Macs, with Pro"
        case .sleepTimer: "Sleep timer is Pro"
        case .nightMode: "Night mode is Pro"
        case .display: "Brightness and zoom are Pro"
        case .videoKeys: "Captions and tabs are Pro"
        case .apps: "The app switcher is Pro"
        case .power: "Sleep, lock and power are Pro"
        case .widgets: "Widgets are Pro"
        case .shortcuts: "Shortcuts are Pro"
        case .sendToMac: "Send to Mac is Pro"
        case .volumeButtons: "Volume buttons are Pro"
        case .airMouse: "Air Mouse is Pro"
        case .pointer: "A bigger pointer is Pro"
        case .soundOutput: "Sound output is Pro"
        case .future: "Get Pro"
        }
    }

    /// What stays free, in one line.
    static let freeSummary = "Trackpad, keyboard, play/pause, seek and volume on one Mac."
}

// MARK: Pieces

/// The small "PRO" tag next to anything that is part of Pro: a dark mono chip, like a label on the deck.
struct ProPill: View {
    var locked = false
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 4) {
            if locked {
                Image(systemName: "lock.fill").font(.system(size: 8, weight: .bold))
            }
            Text("PRO").font(Faces.label(9.5)).tracking(0.8)
        }
        .foregroundStyle(theme.classic ? theme.onPro : theme.chipText)
        .padding(.horizontal, 7)
        .frame(height: 18)
        .background {
            if theme.classic {
                Capsule().fill(theme.proGradient)
            } else {
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(theme.chip)
            }
        }
        .accessibilityLabel(locked ? "Pro, locked" : "Pro")
    }
}

/// The app icon, as it sits on the Pro display.
struct ProHeroIcon: View {
    var size: CGFloat = 84
    @Environment(\.theme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)
        Image("AppIconImage")
            .resizable()
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
            .accessibilityHidden(true)
    }
}

/// The top of every Pro screen: the app on the remote's glass display, with where you stand.
struct ProDisplay: View {
    var icon: CGFloat = 64
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProHeroIcon(size: icon)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(alignment: .lastTextBaseline) {
                Text("Couch Remote")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(theme.glassText)
                Spacer(minLength: 8)
                Text("PRO")
                    .font(Faces.label(11))
                    .tracking(1.2)
                    .foregroundStyle(theme.glassDim)
            }
        }
        .padding(16)
        .frame(height: 168)
        .background {
            let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
            shape.fill(theme.glass)
                .overlay(
                    shape.fill(LinearGradient(colors: [.white.opacity(theme.night ? 0.03 : 0.08), .clear],
                                              startPoint: .topLeading, endPoint: UnitPoint(x: 0.5, y: 0.45)))
                )
                .overlay(shape.strokeBorder(.white.opacity(0.04), lineWidth: 1))
        }
    }
}

/// The paywall's display: each Pro feature, playing live on the remote's glass.
/// It moves on by itself until you touch it; swipe or tap to step through, or pick a feature below.
struct ProShowcase: View {
    @Binding var page: Int
    /// Set once someone touches it; it stops moving on by itself.
    @Binding var held: Bool

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let features = ProFeature.allCases

    private var feature: ProFeature { features[page] }
    /// Night mode's page wears the night palette's amber.
    private var ink: Color { feature == .nightMode ? Color(hex: 0xD08A3B) : theme.glassText }
    private var dim: Color { feature == .nightMode ? Color(hex: 0x6C5537) : theme.glassDim }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                FeatureScene(feature: feature, tick: Int(context.date.timeIntervalSinceReferenceDate), ink: ink, dim: dim, animate: !reduceMotion)
                    .id(page)
                    .transition(.blurReplace)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            Text(feature.title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(ink)
                .id("caption-\(page)")
                .transition(.opacity)
        }
        .padding(16)
        .frame(height: 212)
        .background {
            let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
            shape.fill(feature == .nightMode ? Color(hex: 0x0C0C0D) : theme.glass)
                .overlay(
                    shape.fill(LinearGradient(colors: [.white.opacity(theme.night ? 0.03 : 0.08), .clear],
                                              startPoint: .topLeading, endPoint: UnitPoint(x: 0.5, y: 0.45)))
                )
                .overlay(shape.strokeBorder(.white.opacity(0.04), lineWidth: 1))
        }
        .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .gesture(
            DragGesture(minimumDistance: 14)
                .onEnded { value in
                    guard abs(value.translation.width) > 40, abs(value.translation.width) > abs(value.translation.height) else { return }
                    step(value.translation.width < 0 ? 1 : -1)
                }
        )
        .onTapGesture { step(1) }
        .sensoryFeedback(.selection, trigger: page)
        .animation(Motion.easeOut(0.32), value: page)
        .task(id: page) {
            guard !reduceMotion else { return }
            try? await Task.sleep(for: .seconds(3.6))
            guard !held, !Task.isCancelled else { return }
            page = (page + 1) % features.count
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Shows the next Pro feature")
    }

    private func step(_ by: Int) {
        held = true
        page = (page + by + features.count) % features.count
    }
}

/// A feature, acted out live on a display: what plays on each disc.
struct FeatureScene: View {
    let feature: ProFeature
    let tick: Int
    let ink: Color
    let dim: Color
    var animate = true

    @Environment(\.theme) private var theme
    private var reduceMotion: Bool { !animate }
    private var page: Int { ProFeature.allCases.firstIndex(of: feature) ?? 0 }

    var body: some View {
        switch feature {
        case .macs:
            // Three Macs; the one in use moves along each second.
            let live = tick % 3
            HStack(spacing: 26) {
                ForEach(Array(["laptopcomputer", "macmini", "desktopcomputer"].enumerated()), id: \.offset) { i, symbol in
                    Image(systemName: symbol)
                        .font(.system(size: 34, weight: .light))
                        .frame(height: 40, alignment: .bottom)
                    .foregroundStyle(ink)
                    .opacity(i == live ? 1 : 0.35)
                    .scaleEffect(i == live ? 1.06 : 1)
                    .animation(Motion.easeOut(0.3), value: live)
                }
            }
        case .sleepTimer:
            let left = 29 * 60 + 59 - tick % 600
            HStack(spacing: 14) {
                Image(systemName: "moon.zzz.fill")
                    .font(.system(size: 26, weight: .regular))
                    .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
                Text(String(format: "%02d:%02d", left / 60, left % 60))
                    .font(Faces.clock(46))
                    .contentTransition(.numericText(countsDown: true))
                    .animation(Motion.standard, value: left)
            }
            .foregroundStyle(ink)
        case .nightMode:
            HStack(spacing: 16) {
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 40, weight: .light))
                    .symbolEffect(.bounce, value: page)
                Text("DIM · WARM").font(Faces.label(11)).tracking(1.2)
            }
            .foregroundStyle(ink)
        case .display:
            // A brightness meter that breathes up and down.
            let level = [3, 5, 7, 9, 10, 8, 6, 4][tick % 8]
            HStack(spacing: 14) {
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 30, weight: .light))
                    .rotationEffect(.degrees(Double(level) * 9))
                HStack(spacing: 4) {
                    ForEach(0..<10, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(i < level ? ink : dim.opacity(0.35))
                            .frame(width: 8, height: 26)
                    }
                }
                .animation(Motion.easeOut(0.4), value: level)
            }
            .foregroundStyle(ink)
        case .videoKeys:
            let lines = ["“I'll be right back.”", "“Did you hear that?”", "“Not without you.”"]
            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    Text("‹ TAB").font(Faces.label(10)).tracking(1)
                    Text("CC").font(Faces.label(10)).tracking(1)
                        .padding(.horizontal, 6).frame(height: 18)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(ink.opacity(0.6), lineWidth: 1))
                    Text("TAB ›").font(Faces.label(10)).tracking(1)
                }
                .foregroundStyle(dim)
                Text(lines[(tick / 2) % lines.count])
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .contentTransition(.opacity)
                    .animation(Motion.standard, value: tick / 2)
            }
        case .apps:
            // Four app tiles; the one in front moves along each second, like ⌘-Tab.
            let front = tick % 4
            HStack(spacing: 14) {
                ForEach(Array(["safari", "music.note", "play.tv", "doc.text"].enumerated()), id: \.offset) { i, symbol in
                    Image(systemName: symbol)
                        .font(.system(size: 20, weight: .medium))
                        .frame(width: 46, height: 46)
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(ink.opacity(0.6), lineWidth: 1))
                        .foregroundStyle(ink)
                        .opacity(i == front ? 1 : 0.35)
                        .scaleEffect(i == front ? 1.1 : 1)
                        .animation(Motion.easeOut(0.3), value: front)
                }
            }
        case .power:
            // The power keys, lit one after another.
            let lit = tick % 4
            HStack(spacing: 14) {
                ForEach(Array(["moon.zzz.fill", "display", "lock.fill", "power"].enumerated()), id: \.offset) { i, symbol in
                    Image(systemName: symbol)
                        .font(.system(size: 18, weight: .medium))
                        .frame(width: 46, height: 46)
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(ink.opacity(0.6), lineWidth: 1))
                        .foregroundStyle(ink)
                        .opacity(i == lit ? 1 : 0.35)
                        .animation(Motion.easeOut(0.3), value: lit)
                }
            }
        case .shortcuts:
            // A Shortcuts action, its command changing every two seconds.
            let commands = ["PAUSE THE MAC", "OPEN MUSIC", "LOCK THE MAC"]
            HStack(spacing: 12) {
                Image(systemName: "square.2.layers.3d")
                    .font(.system(size: 26, weight: .light))
                Text(commands[(tick / 2) % commands.count])
                    .font(Faces.label(12)).tracking(1.2)
                    .contentTransition(.opacity)
                    .animation(Motion.standard, value: tick / 2)
                    .frame(width: 140, alignment: .leading)
            }
            .foregroundStyle(ink)
        case .sendToMac:
            // A link leaving the phone and landing on the Mac.
            let sent = tick % 2 == 1
            HStack(spacing: 18) {
                Image(systemName: "iphone").font(.system(size: 30, weight: .light))
                Image(systemName: "link")
                    .font(.system(size: 16, weight: .semibold))
                    .offset(x: sent && !reduceMotion ? 18 : -18)
                    .opacity(sent ? 1 : 0.5)
                    .animation(Motion.easeOut(0.5), value: sent)
                    .frame(width: 50)
                Image(systemName: "laptopcomputer").font(.system(size: 34, weight: .light))
            }
            .foregroundStyle(ink)
        case .airMouse:
            // The phone tilting, the pointer following.
            let right = tick % 2 == 0
            HStack(spacing: 30) {
                Image(systemName: "iphone")
                    .font(.system(size: 30, weight: .light))
                    .rotationEffect(.degrees(reduceMotion ? 0 : right ? 14 : -14))
                Image(systemName: "cursorarrow")
                    .font(.system(size: 22, weight: .regular))
                    .offset(x: reduceMotion ? 0 : right ? 24 : -24)
                    .frame(width: 80)
            }
            .foregroundStyle(ink)
            .animation(Motion.easeOut(0.6), value: right)
        case .soundOutput:
            // The output moving from speakers to headphones to AirPods to the TV.
            let outputs = [("speaker.wave.2.fill", "SPEAKERS"), ("headphones", "HEADPHONES"), ("airpods", "AIRPODS"), ("tv", "TV")]
            let now = outputs[tick % outputs.count]
            HStack(spacing: 14) {
                Image(systemName: now.0)
                    .font(.system(size: 28, weight: .light))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 40)
                Text(now.1).font(Faces.label(12)).tracking(1.2)
                    .contentTransition(.opacity)
                    .frame(width: 110, alignment: .leading)
            }
            .foregroundStyle(ink)
            .animation(Motion.standard, value: tick)
        case .widgets:
            // A small widget's keys, pressed one after another.
            let pressed = tick % 4
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(0..<2, id: \.self) { row in
                    GridRow {
                        ForEach(0..<2, id: \.self) { column in
                            let i = row * 2 + column
                            Image(systemName: ["playpause.fill", "forward.fill", "speaker.wave.1.fill", "speaker.wave.3.fill"][i])
                                .font(.system(size: 15, weight: .semibold))
                                .frame(width: 44, height: 34)
                                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(ink.opacity(0.6), lineWidth: 1))
                                .foregroundStyle(ink)
                                .opacity(i == pressed ? 1 : 0.4)
                                .scaleEffect(i == pressed ? 0.94 : 1)
                                .animation(Motion.easeOut(0.25), value: pressed)
                        }
                    }
                }
            }
        case .volumeButtons:
            // The side buttons going up, then down.
            let level = [4, 5, 6, 7, 6, 5, 4, 3][tick % 8]
            HStack(spacing: 14) {
                Text(tick % 8 < 4 ? "VOL +" : "VOL −")
                    .font(Faces.label(11)).tracking(1.2)
                    .foregroundStyle(dim)
                    .frame(width: 54, alignment: .leading)
                HStack(spacing: 4) {
                    ForEach(0..<10, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(i < level ? ink : dim.opacity(0.35))
                            .frame(width: 8, height: 26)
                    }
                }
                .animation(Motion.easeOut(0.3), value: level)
            }
        case .pointer:
            // The pointer growing, then settling, like finding it across the room.
            let big = tick % 3 == 0
            Image(systemName: "cursorarrow")
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(ink)
                .scaleEffect(big && !reduceMotion ? 2 : 1)
                .animation(.spring(duration: 0.45, bounce: 0.2), value: big)
        case .future:
            Image(systemName: "sparkles")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(ink)
                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: !reduceMotion)
        }
    }
}

/// Where you stand with Pro, for a shelf's title line: a light and a word.
struct ProStatusTag: View {
    var light = true
    @Environment(ProStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        StatusTag(text: text, color: color, light: light)
    }

    private var text: String {
        switch store.access {
        case .trialNotStarted: return "7-DAY TRIAL"
        case .trial:
            guard let days = store.trialDaysLeft else { return "TRIAL" }
            return days <= 1 ? "TRIAL ENDS TODAY" : "TRIAL · \(days) DAYS LEFT"
        case .free: return "FREE PLAN"
        case .pro(let source): return source == .earlySupporter ? "PRO · EARLY SUPPORTER" : "PRO · YOURS"
        }
    }

    private var color: Color {
        switch store.access {
        case .pro: theme.good
        case .trial: theme.pending
        case .trialNotStarted, .free: theme.secondary.opacity(0.5)
        }
    }
}

/// One feature line: the symbol on a small key, a title, and a sentence.
struct ProFeatureRow: View {
    let feature: ProFeature
    var compact = false
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(alignment: compact ? .center : .top, spacing: 14) {
            Image(systemName: feature.symbol)
                .font(.system(size: compact ? 14 : 16, weight: .semibold))
                .foregroundStyle(theme.foreground)
                .frame(width: compact ? 32 : 38, height: compact ? 32 : 38)
                .background(KeyFace(pressed: false, radius: compact ? 9 : 11, outlined: true))
            VStack(alignment: .leading, spacing: 2) {
                Text(feature.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.foreground)
                if !compact {
                    Text(feature.detail)
                        .font(.footnote)
                        .foregroundStyle(theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The one button that pays or confirms: a red key on its tray (amber at night), like the remote's.
struct ProButtonStyle: ButtonStyle {
    /// Off when the button already sits in a titled tray (a `Shelf`).
    var tray = true
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let key = RoundedRectangle(cornerRadius: KeyMetrics.keyRadius, style: .continuous)
        let pressed = configuration.isPressed
        configuration.label
            .font(.headline)
            .foregroundStyle(theme.night ? Color(hex: 0x161617) : .white)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background {
                key.fill(LinearGradient(
                    colors: theme.night ? [Color(hex: 0xD9934A), Color(hex: 0xB8742C)] : [Color(hex: 0xEF4A3D), Color(hex: 0xD63327)],
                    startPoint: .top, endPoint: .bottom
                ))
                .overlay(key.strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center), lineWidth: 1))
                .brightness(pressed ? -0.06 : 0)
            }
            .scaleEffect(pressed && !reduceMotion ? 0.98 : 1)
            .padding(tray ? KeyMetrics.gap : 0)
            .background(tray ? theme.line.opacity(theme.night ? 1 : 0.55) : .clear, in: RoundedRectangle(cornerRadius: KeyMetrics.trayRadius, style: .continuous))
            .opacity(isEnabled ? 1 : 0.5)
            .animation(Motion.press, value: pressed)
            .onChange(of: pressed) { _, now in if now { Haptics.keyDown() } else { Haptics.keyUp() } }
    }
}

// MARK: Presenting Pro screens

enum ProSheet: Identifiable {
    case paywall(PaywallContext)
    case trialStarted
    /// Right after buying Pro.
    case purchased
    case earlySupporter
    case chooseFreeMac([PairedMac])
    case debug
    /// Debug: the remote screen without a connection.
    case remotePreview

    var id: String {
        switch self {
        case .paywall(let context): "paywall.\(context.id)"
        case .trialStarted: "trialStarted"
        case .purchased: "purchased"
        case .earlySupporter: "earlySupporter"
        case .chooseFreeMac: "chooseFreeMac"
        case .debug: "debug"
        case .remotePreview: "remotePreview"
        }
    }
}

extension ProSheet {
    var isDebug: Bool { if case .debug = self { true } else { false } }
    var isFullScreen: Bool {
        switch self {
        case .paywall, .remotePreview: true
        default: false
        }
    }
}

enum PaywallContext: Identifiable, Equatable {
    /// Opened from the Pro chip.
    case browse
    /// Tapped something locked.
    case locked(ProFeature)
    /// First open after the trial ran out.
    case trialEnded

    var id: String {
        switch self {
        case .browse: "browse"
        case .locked(let feature): "locked.\(feature.rawValue)"
        case .trialEnded: "trialEnded"
        }
    }
}

private struct PresentProKey: EnvironmentKey {
    static let defaultValue: @MainActor (ProSheet) -> Void = { _ in }
}

extension EnvironmentValues {
    /// Shows a Pro screen from the nearest presenter (the root, or the sheet you're in).
    var presentPro: @MainActor (ProSheet) -> Void {
        get { self[PresentProKey.self] }
        set { self[PresentProKey.self] = newValue }
    }
}

/// Owns one Pro sheet slot. Applied at the root and inside each sheet that has Pro controls,
/// because a view that is already presenting a sheet can't present a second one.
private struct ProPresenter: ViewModifier {
    let client: RemoteClient?
    @Environment(ProStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var sheet: ProSheet?
    /// What to show after the current sheet closes (the free-Mac picker after the trial-ended paywall).
    @State private var next: ProSheet?

    func body(content: Content) -> some View {
        content
            .environment(\.presentPro) { requested in
                if sheet == nil { sheet = requested } else { next = requested }
            }
            // The paywall (and the debug remote) take the whole screen; everything else is a sheet.
            .sheet(item: Binding(get: { sheet?.isFullScreen == false ? sheet : nil }, set: { sheet = $0 }), onDismiss: showNext) { item in
                sheetView(for: item)
            }
            .fullScreenCover(item: Binding(get: { sheet?.isFullScreen == true ? sheet : nil }, set: { sheet = $0 }), onDismiss: showNext) { item in
                sheetView(for: item)
            }
            // onDismiss doesn't always fire (a StoreKit alert over the paywall can swallow it), so a
            // closed slot also shows what's queued. showNext clears the queue, so it runs once.
            .onChange(of: sheet?.id) { _, id in
                if id == nil { showNext(after: .milliseconds(650)) }
            }
    }

    private func showNext() { showNext(after: .milliseconds(350)) }

    private func showNext(after delay: Duration) {
        if let queued = next {
            next = nil
            Task {
                try? await Task.sleep(for: delay)
                if sheet == nil { sheet = queued }
            }
        }
    }

    private func sheetView(for item: ProSheet) -> some View {
        // Pro screens wear the same shell as the rest of the app; only the debug panel stays classic.
        let sheetTheme = item.isDebug ? Theme(night: theme.night, classic: true) : Theme(night: theme.night)
        return ProSheetContent(item: item, client: client) { follow in next = follow }
            .environment(store)
            .environment(\.theme, sheetTheme)
            .preferredColorScheme(sheetTheme.colorScheme)
    }
}

extension View {
    func proPresenter(client: RemoteClient? = nil) -> some View {
        modifier(ProPresenter(client: client))
    }
}

private struct ProSheetContent: View {
    let item: ProSheet
    let client: RemoteClient?
    /// Queue another sheet for when this one closes.
    let then: (ProSheet) -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            switch item {
            case .paywall(let context):
                PaywallView(context: context) {
                    // After the trial-ended paywall, someone with several Macs picks the free one.
                    if context == .trialEnded, let macs = client?.pairedMacs, macs.count > 1 {
                        then(.chooseFreeMac(macs))
                    }
                }
                .presentationDetents([.large])
            case .trialStarted:
                TrialStartedSheet()
                    .presentationDetents([.large])
            case .purchased:
                PurchasedSheet()
                    .sheetDetents([.medium, .large])
            case .earlySupporter:
                EarlySupporterSheet()
                    .sheetDetents([.medium, .large])
            case .chooseFreeMac(let macs):
                FreeMacPicker(macs: macs)
                    .sheetDetents([.medium, .large])
            case .debug:
                DebugPanel(client: client)
                    .presentationDetents([.large])
            case .remotePreview:
                if let client {
                    RemotePreview(client: client)
                        .presentationDetents([.large])
                }
            }
        }
        .presentationDragIndicator(.visible)
        .sheetCorners()
        .presentationBackground(theme.sheetBackground)
    }
}

// MARK: Gating

// MARK: Status chips and cards

/// "Trial · 3 days left", "Get Pro", or nothing on Pro. Tapping opens the paywall.
struct ProStatusChip: View {
    @Environment(ProStore.self) private var store
    @Environment(\.presentPro) private var presentPro
    @Environment(\.theme) private var theme

    var body: some View {
        switch store.access {
        case .trial:
            chip(trialText, filled: (store.trialDaysLeft ?? 7) <= 1)
        case .free:
            chip("Get Pro", filled: true)
        case .trialNotStarted, .pro:
            EmptyView()
        }
    }

    private var trialText: String {
        guard let days = store.trialDaysLeft else { return "Trial" }
        return days <= 1 ? "Trial ends today" : "Trial · \(days) days left"
    }

    private func chip(_ text: String, filled: Bool) -> some View {
        Button {
            presentPro(.paywall(.browse))
        } label: {
            HStack(spacing: 7) {
                if filled {
                    Image(systemName: "sparkles").font(.system(size: 10, weight: .bold))
                } else {
                    LED(color: theme.pending)
                }
                Text(text.uppercased()).font(Faces.label(10)).tracking(0.8).monospacedDigit()
            }
            .foregroundStyle(filled ? (theme.night ? Color(hex: 0x161617) : .white) : theme.foreground)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background {
                if filled {
                    Capsule().fill(theme.accent)
                } else {
                    KeyFace(pressed: false, radius: 15, outlined: true)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(IconButtonStyle())
    }
}

/// The remote screen with no Mac connected, to review the layout in the simulator.
private struct RemotePreview: View {
    let client: RemoteClient
    @AppStorage("nightMode") private var night = false
    @State private var idle = IdleManager()
    @State private var home = HomePull()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        RemoteScreen(client: client, idle: idle, night: $night, home: home)
            .overlay(alignment: .topTrailing) {
                Button("Done") { dismiss() }
                    .font(.headline)
                    .padding(.horizontal, 20)
            }
            .environment(\.theme, Theme(night: night))
            .background(Theme(night: night).background)
            .preferredColorScheme(Theme(night: night).colorScheme)
    }
}

