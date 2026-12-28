import RemoteKit
import SwiftUI

// MARK: Modes

/// The pages of keys. The tape under the glass picks one.
enum DeckMode: Int, CaseIterable, Identifiable {
    case media, video, display, apps, power

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .media: "MEDIA"
        case .video: "VIDEO"
        case .display: "DISPLAY"
        case .apps: "APPS"
        case .power: "POWER"
        }
    }
}

// MARK: Key echo

private struct KeyEchoKey: EnvironmentKey {
    static let defaultValue: @MainActor (String) -> Void = { _ in }
}

extension EnvironmentValues {
    /// Keys say what they just did ("VOL +"); the tape shows it in place of the mode's name.
    var keyEcho: @MainActor (String) -> Void {
        get { self[KeyEchoKey.self] }
        set { self[KeyEchoKey.self] = newValue }
    }
}

private struct NoteKeyUsageKey: EnvironmentKey {
    static let defaultValue: @MainActor (String) -> Void = { _ in }
}

extension EnvironmentValues {
    /// Counts a key press for the usage events.
    fileprivate var noteKeyUsage: @MainActor (String) -> Void {
        get { self[NoteKeyUsageKey.self] }
        set { self[NoteKeyUsageKey.self] = newValue }
    }
}

private struct MacAnswersKey: EnvironmentKey {
    static let defaultValue: @MainActor () -> Bool = { true }
}

extension EnvironmentValues {
    /// False while the link is down or stuck: a key then says so instead of claiming it worked.
    fileprivate var macAnswers: @MainActor () -> Bool {
        get { self[MacAnswersKey.self] }
        set { self[MacAnswersKey.self] = newValue }
    }
}

/// What the tape says when a key can't reach the Mac.
nonisolated let notConnectedEcho = "NOT CONNECTED"

// MARK: The tape

/// A dark strip of tape with the modes on it and a red needle in the middle. Scrub it (or tap
/// a name) and it clicks into place on a mode. `progress` is continuous (0…last) so the key pages can
/// follow it exactly, mid-scrub included.
struct ModeTape: View {
    @Binding var progress: CGFloat
    /// What the last key did. Shown in place of the selected mode's name while set.
    let echo: String?

    @Environment(\.theme) private var theme
    @State private var dragStart: CGFloat?
    @State private var lastDetent = 0

    private static let snap = Animation.spring(duration: 0.38, bounce: 0)
    private var selected: Int { Int(progress.rounded()).clamped(to: 0...(DeckMode.allCases.count - 1)) }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let cell = width * 0.34
            ZStack {
                theme.chip

                ZStack {
                TapeTicks(offset: -progress * cell)
                    .opacity(0.5)

                ForEach(DeckMode.allCases) { mode in
                    let isSelected = mode.rawValue == selected
                    TextMorph(
                        isSelected ? (echo ?? mode.title) : mode.title,
                        config: .init(timing: .curve(0.2), alignment: .center, fadeEdge: 2)
                    )
                    .font(Faces.label(11))
                    .tracking(1.6)
                    .foregroundStyle(theme.chipText)
                    .fixedSize()
                    .opacity(isSelected ? 1 : (echo == nil ? 0.38 : 0))
                    .animation(Motion.quick, value: echo == nil)
                    .position(x: width / 2 + (CGFloat(mode.rawValue) - progress) * cell, y: proxy.size.height / 2)
                }
                }
                // Names and marks fade out towards the ends; the tape itself stays solid.
                .mask(
                    LinearGradient(
                        stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.22),
                                .init(color: .black, location: 0.78), .init(color: .clear, location: 1)],
                        startPoint: .leading, endPoint: .trailing
                    )
                )

                Needle()
                    .fill(theme.accent)
                    .frame(width: 8, height: proxy.size.height)
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
            .gesture(drag(cell: cell))
            .simultaneousGesture(
                SpatialTapGesture().onEnded { value in
                    let offset = (value.location.x - width / 2) / cell
                    go(to: Int((progress + offset).rounded()))
                }
            )
        }
        .frame(height: 30)
        .accessibilityElement()
        .accessibilityLabel("Keys")
        .accessibilityValue(DeckMode(rawValue: selected)?.title.capitalized ?? "")
        .accessibilityAdjustableAction { direction in
            go(to: selected + (direction == .increment ? 1 : -1))
        }
        .onAppear { lastDetent = selected }
    }

    private func drag(cell: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { value in
                let start = dragStart ?? progress
                dragStart = start
                var p = start - value.translation.width / cell
                let last = CGFloat(DeckMode.allCases.count - 1)
                if p < 0 { p *= 0.3 } else if p > last { p = last + (p - last) * 0.3 } // rubber band at the ends
                progress = p
                detent(Int(p.rounded()))
            }
            .onEnded { value in
                let start = dragStart ?? progress
                dragStart = nil
                let predicted = start - value.predictedEndTranslation.width / cell
                // A flick moves one mode at most, so the tape never skips past what you meant.
                let here = Int(progress.rounded())
                let target = Int(predicted.rounded()).clamped(to: (here - 1)...(here + 1))
                go(to: target)
            }
    }

    private func go(to index: Int) {
        let target = index.clamped(to: 0...(DeckMode.allCases.count - 1))
        detent(target)
        withAnimation(Self.snap) { progress = CGFloat(target) }
    }

    /// One click per mode, the moment it lands under the needle.
    private func detent(_ index: Int) {
        let index = index.clamped(to: 0...(DeckMode.allCases.count - 1))
        guard index != lastDetent else { return }
        lastDetent = index
        Haptics.toggle()
    }
}

/// Fine marks along the bottom edge of the tape. They move with it.
private struct TapeTicks: View {
    let offset: CGFloat
    @Environment(\.theme) private var theme

    var body: some View {
        Canvas { context, size in
            let pitch: CGFloat = 6
            let shift = offset.truncatingRemainder(dividingBy: pitch * 5)
            var x = shift - pitch * 5
            var index = 0
            while x < size.width + pitch {
                let tall = index % 5 == 0
                let h: CGFloat = tall ? 6 : 3.5
                context.fill(Path(CGRect(x: x, y: size.height - h, width: 1, height: h)), with: .color(theme.chipText.opacity(tall ? 0.45 : 0.25)))
                x += pitch
                index += 1
            }
        }
        .allowsHitTesting(false)
    }
}

/// A small triangle at the top and bottom edge, pointing in at the selected mode.
private struct Needle: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width, h: CGFloat = 5
        path.move(to: CGPoint(x: rect.midX - w / 2, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX + w / 2, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY + h))
        path.closeSubpath()
        path.move(to: CGPoint(x: rect.midX - w / 2, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX + w / 2, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - h))
        path.closeSubpath()
        return path
    }
}

// MARK: The pages

/// The key tray is a window. The pages sit side by side on a track behind it and slide
/// through it, following the tape 1:1.
struct DeckPages: View {
    let client: RemoteClient
    @Environment(\.theme) private var theme
    @Environment(\.keyEcho) private var keyEcho
    let progress: CGFloat
    @Binding var keyboardActive: Bool
    @Binding var night: Bool
    /// The keys' height: the iPhone's 136, taller on iPad where there's room.
    var height: CGFloat = 136

    private static let pageGap: CGFloat = 8

    /// Restart or Shut Down waiting for the confirmation dialog.
    @State private var confirming: SystemAction?
    @State private var showApps = false
    @State private var watchingApps = false

    /// The Apps page is in the window: keep its keys up to date while it is.
    private var onAppsPage: Bool { Int(progress.rounded()) == DeckMode.apps.rawValue && client.macHasActions }

    var body: some View {
        KeyCluster {
            GeometryReader { proxy in
                let width = proxy.size.width
                HStack(spacing: Self.pageGap) {
                    ForEach(DeckMode.allCases) { mode in
                        let distance = progress - CGFloat(mode.rawValue)
                        page(mode)
                            .frame(width: width, height: height)
                            .opacity(1 - min(1, abs(distance)) * 0.5)
                            // Only the page in the window takes touches and VoiceOver focus.
                            .allowsHitTesting(abs(distance) < 0.5)
                            .accessibilityHidden(abs(distance) >= 0.5)
                    }
                }
                .offset(x: -progress * (width + Self.pageGap))
                .frame(width: width, height: height, alignment: .leading)
            }
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: KeyMetrics.keyRadius, style: .continuous))
        }
        .environment(\.macAnswers) { [client] in client.isAnswering }
        .environment(\.noteKeyUsage) { [client] in client.usage?.used($0, .key) }
        .onChange(of: onAppsPage, initial: true) { _, on in
            guard on != watchingApps else { return }
            watchingApps = on
            if on { client.apps.watch() } else { client.apps.unwatch() }
        }
        .onDisappear {
            if watchingApps { client.apps.unwatch() }
            watchingApps = false
        }
        .sheet(isPresented: $showApps) {
            AppsSheet(client: client)
                .environment(\.theme, theme)
                .presentationDragIndicator(.visible)
        }
        .confirmationDialog(
            confirming == .shutDown ? "Shut down \(macName)?" : "Restart \(macName)?",
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            titleVisibility: .visible,
            presenting: confirming
        ) { action in
            Button(action == .shutDown ? "Shut Down" : "Restart", role: .destructive) {
                guard client.isAnswering else { return keyEcho(notConnectedEcho) }
                client.send(.system(action))
                Analytics.capture(.powerActionUsed, ["action": action == .shutDown ? "shut_down" : "restart"])
            }
        } message: { action in
            Text(action == .shutDown
                 ? "Apps are asked to quit first, so one with unsaved work can stop it. You'll need to turn the Mac on yourself."
                 : "Apps are asked to quit first, so one with unsaved work can stop it. Connect again once it's back.")
        }
    }

    /// Kept while reconnecting, when it isn't known: "update the Mac app" would be wrong then.
    private var hasActions: Bool { client.macHasActions || client.isReconnecting }

    private var macName: String { client.activeMac?.displayName ?? "your Mac" }

    @ViewBuilder
    private func page(_ mode: DeckMode) -> some View {
        switch mode {
        case .media:
            DeckGrid {
                // The Mac's own ⏮ / ⏭ keys: Spotify, Music, Podcasts and browser players all follow them.
                DeckKey(echo: "PREVIOUS TRACK", firesOnPress: true, action: { client.send(.media(.previous)) }) {
                    KeyIcon("backward.end.fill")
                }
            } wide: {
                DeckKey(echo: "PLAY / PAUSE", firesOnPress: true, action: { client.send(.media(.playPause)) }) {
                    PlayPauseIcon()
                }
            } end: {
                DeckKey(echo: "NEXT TRACK", firesOnPress: true, action: { client.send(.media(.next)) }) {
                    KeyIcon("forward.end.fill")
                }
            } bottom: {
                DeckKey(echo: "VOL −", firesOnPress: true, repeats: true, action: { client.send(.media(.volumeDown)) }) {
                    KeyIcon("speaker.wave.1.fill")
                }
                DeckKey(echo: "VOL +", firesOnPress: true, repeats: true, action: { client.send(.media(.volumeUp)) }) {
                    KeyIcon("speaker.wave.3.fill")
                }
                DeckKey(echo: "MUTE", action: { client.send(.media(.mute)) }) {
                    KeyIcon("speaker.slash.fill")
                }
                DeckKey(echo: "KEYBOARD", needsMac: false, action: { keyboardActive = true }) {
                    KeyIcon("keyboard")
                }
            }
            .accessibilityElement(children: .contain)

        case .video:
            DeckRows {
                // Arrow keys seek in YouTube and most web players (5 s on YouTube); music apps ignore them.
                HStackColumns(spans: [1, 2, 1]) {
                    DeckKey(echo: "SEEK BACK", firesOnPress: true, repeats: true, action: { client.send(.key(.arrowLeft)) }) {
                        KeyIcon("gobackward")
                    }
                    DeckKey(echo: "PLAY / PAUSE", firesOnPress: true, action: { client.send(.media(.playPause)) }) {
                        PlayPauseIcon()
                    }
                    DeckKey(echo: "SEEK FORWARD", firesOnPress: true, repeats: true, action: { client.send(.key(.arrowRight)) }) {
                        KeyIcon("goforward")
                    }
                }
            } bottom: {
                HStackColumns(columns: 5, spans: [1, 1, 1, 1, 1]) {
                    DeckKey(echo: "FULLSCREEN", action: { client.send(.key(.f)) }) {
                        KeyIcon("arrow.up.left.and.arrow.down.right")
                    }
                    DeckKey(echo: "CAPTIONS", pro: .videoKeys, action: { client.send(.key(.c)) }) {
                        KeyIcon("captions.bubble.fill")
                    }
                    DeckKey(echo: "PREVIOUS TAB", pro: .videoKeys, action: { client.send(.key(.tab, modifiers: [.control, .shift])) }) {
                        KeyIcon("arrow.left.to.line")
                    }
                    DeckKey(echo: "NEXT TAB", pro: .videoKeys, action: { client.send(.key(.tab, modifiers: .control)) }) {
                        KeyIcon("arrow.right.to.line")
                    }
                    DeckKey(echo: "ESC", action: { client.send(.key(.escape)) }) {
                        Text("esc").font(.system(size: 17, weight: .semibold, design: .rounded))
                    }
                }
            }

        case .display:
            DeckRows {
                HStackColumns(spans: [1, 1, 1, 1]) {
                    DeckKey(echo: "BRIGHT −", pro: .display, firesOnPress: true, repeats: true, action: { client.send(.media(.brightnessDown)) }) {
                        KeyIcon("sun.min.fill", size: 17)
                    }
                    DeckKey(echo: "BRIGHT +", pro: .display, firesOnPress: true, repeats: true, action: { client.send(.media(.brightnessUp)) }) {
                        KeyIcon("sun.max.fill", size: 22)
                    }
                    DeckKey(echo: "ZOOM OUT", pro: .display, firesOnPress: true, repeats: true, action: { client.send(.key(.minus, modifiers: .command)) }) {
                        KeyIcon("minus.magnifyingglass")
                    }
                    DeckKey(echo: "ZOOM IN", pro: .display, firesOnPress: true, repeats: true, action: { client.send(.key(.equal, modifiers: .command)) }) {
                        KeyIcon("plus.magnifyingglass")
                    }
                }
            } bottom: {
                HStackColumns(spans: [3, 1]) {
                    SleepSliderKey(client: client)
                    DeckKey(echo: night ? "NIGHT OFF" : "NIGHT ON", pro: .nightMode, lit: night, needsMac: false, action: {
                        Haptics.toggle()
                        night.toggle()
                    }) {
                        KeyIcon(night ? "moon.fill" : "moon")
                    }
                }
            }

        case .apps:
            if hasActions {
                let running = client.apps.deck
                DeckRows {
                    HStackColumns(spans: [1, 1, 1, 1]) {
                        ForEach(0..<4, id: \.self) { appKey(running, $0) }
                    }
                } bottom: {
                    HStackColumns(spans: [1, 1, 1, 1]) {
                        ForEach(4..<7, id: \.self) { appKey(running, $0) }
                        DeckKey(echo: "ALL APPS", pro: .apps, action: { showApps = true }) {
                            KeyIcon("square.grid.3x3.fill")
                        }
                    }
                }
            } else {
                updateNote("Update Couch Remote on your Mac, from its menu-bar icon, to switch apps from here.")
            }

        case .power:
            if hasActions {
                DeckRows {
                    HStackColumns(spans: [2, 1, 1]) {
                        DeckKey(echo: "SLEEP", pro: .power, action: { power(.sleep, "sleep") }) {
                            KeyIcon("moon.zzz.fill")
                        }
                        DeckKey(echo: "SCREEN OFF", pro: .power, action: { power(.displayOff, "screen_off") }) {
                            KeyIcon("display")
                        }
                        DeckKey(echo: "LOCK", pro: .power, action: { power(.lockScreen, "lock") }) {
                            KeyIcon("lock.fill")
                        }
                    }
                } bottom: {
                    HStackColumns(spans: [2, 2]) {
                        DeckKey(echo: "RESTART", pro: .power, action: { confirming = .restart }) {
                            KeyIcon("arrow.clockwise")
                        }
                        DeckKey(echo: "SHUT DOWN", pro: .power, action: { confirming = .shutDown }) {
                            KeyIcon("power")
                        }
                    }
                }
            } else {
                updateNote("Update Couch Remote on your Mac, from its menu-bar icon, to sleep, lock or restart it from here.")
            }
        }
    }

    private func power(_ action: SystemAction, _ name: String) {
        client.send(.system(action))
        Analytics.capture(.powerActionUsed, ["action": name])
    }

    /// An older Mac app would ignore these keys without a word, so say what to do instead.
    private func updateNote(_ text: String) -> some View {
        VStack(spacing: 6) {
            KeyIcon("arrow.up.circle")
            Text(text)
                .font(.footnote)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(theme.secondary)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// One of the Mac's open apps (see `MacAppsModel.deck`); the one in front is lit.
    /// An empty slot when fewer are open.
    @ViewBuilder
    private func appKey(_ running: [MacApp], _ index: Int) -> some View {
        if index < running.count {
            let app = running[index]
            DeckKey(echo: app.name.uppercased(), usageName: "switch_app", pro: .apps, lit: app.isActive, action: { client.apps.perform(.open, app) }) {
                AppIconView(image: client.apps.icons[app.bundleID], size: 38)
                    .onAppear { client.apps.needIcon(app.bundleID) }
            }
        } else {
            RoundedRectangle(cornerRadius: KeyMetrics.keyRadius, style: .continuous)
                .strokeBorder(theme.line.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .accessibilityHidden(true)
        }
    }
}

// MARK: Layout helpers

/// Two rows of keys, the tray's gap between them.
private struct DeckRows<Top: View, Bottom: View>: View {
    @ViewBuilder var top: Top
    @ViewBuilder var bottom: Bottom

    var body: some View {
        VStack(spacing: KeyMetrics.gap) {
            top.frame(maxHeight: .infinity)
            bottom.frame(maxHeight: .infinity)
        }
    }
}

/// The media page: previous track, a wide play key, next track / four keys.
private struct DeckGrid<Start: View, Wide: View, End: View, Bottom: View>: View {
    @ViewBuilder var start: Start
    @ViewBuilder var wide: Wide
    @ViewBuilder var end: End
    @ViewBuilder var bottom: Bottom

    var body: some View {
        DeckRows {
            HStackColumns(spans: [1, 2, 1]) {
                start
                wide
                end
            }
        } bottom: {
            HStackColumns(spans: [1, 1, 1, 1]) { bottom }
        }
    }
}

/// Lays keys out on a grid (four columns unless told otherwise); each key spans the given number of columns.
private struct HStackColumns: Layout {
    var columns = 4
    let spans: [Int]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 320, height: 66))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let gap = KeyMetrics.gap
        let count = CGFloat(columns)
        let column = (bounds.width - gap * (count - 1)) / count
        var x = bounds.minX
        for (index, subview) in subviews.enumerated() {
            let span = CGFloat(index < spans.count ? spans[index] : 1)
            let width = column * span + gap * (span - 1)
            subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + gap
        }
    }
}

// MARK: Keys

/// An SF Symbol, sized for a key.
struct KeyIcon: View {
    let name: String
    var size: CGFloat = 20

    init(_ name: String, size: CGFloat = 20) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Image(systemName: name).font(.system(size: size, weight: .semibold))
    }
}

/// The red play triangle and the pause bars, the one bit of colour on the keys.
private struct PlayPauseIcon: View {
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "play.fill").foregroundStyle(theme.accent)
            Image(systemName: "pause.fill")
        }
        .font(.system(size: 22, weight: .semibold))
    }
}

/// One key. Icon only, centred; what it did shows on the tape. Pro keys show a small lock when
/// locked and open the paywall instead.
private struct DeckKey<Label: View>: View {
    let echo: String
    /// What usage events call this key; nil makes it from `echo`. Set it when `echo` is a name from the Mac.
    var usageName: String?
    var pro: ProFeature?
    /// Seek, volume and the steppers act on touch-down; the rest act on release.
    var firesOnPress = false
    var repeats = false
    /// A small red light in the corner (night mode on).
    var lit = false
    /// False for keys that only change something on the phone.
    var needsMac = true
    let action: () -> Void
    @ViewBuilder var label: Label

    @Environment(\.theme) private var theme
    @Environment(ProStore.self) private var store
    @Environment(\.presentPro) private var presentPro
    @Environment(\.keyEcho) private var keyEcho

    @Environment(\.noteKeyUsage) private var noteUsage
    @Environment(\.macAnswers) private var macAnswers
    @State private var press = PressRecord()

    private var locked: Bool { pro != nil && !store.isUnlocked }

    /// "VOL +" → "vol_up", "PLAY / PAUSE" → "play_pause".
    private static func usageName(_ echo: String) -> String {
        echo.replacingOccurrences(of: "+", with: "up").replacingOccurrences(of: "−", with: "down")
            .lowercased().split { !$0.isLetter }.joined(separator: "_")
    }

    var body: some View {
        if let pro, locked {
            Button { presentPro(.paywall(.locked(pro))) } label: { face }
                .buttonStyle(TapStyle(radius: KeyMetrics.keyRadius, outlined: false))
                .accessibilityLabel("\(echo.capitalized), part of Pro")
        } else if firesOnPress {
            Button {
                if !press.firedOnPress { fire() }
            } label: { face }
                .buttonStyle(PressFireStyle(radius: KeyMetrics.keyRadius, outlined: false, repeats: repeats, record: press, fire: fire))
                .accessibilityLabel(echo.capitalized)
        } else {
            Button(action: fire) { face }
                .buttonStyle(TapStyle(radius: KeyMetrics.keyRadius, outlined: false))
                .accessibilityLabel(echo.capitalized)
        }
    }

    private var face: some View {
        label
            .foregroundStyle(theme.foreground)
            .opacity(locked ? 0.35 : 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .topTrailing) {
                if locked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(theme.secondary)
                        .padding(10)
                } else if lit {
                    Circle()
                        .fill(theme.accent)
                        .frame(width: 6, height: 6)
                        .shadow(color: theme.accent.opacity(0.8), radius: 3)
                        .padding(10)
                }
            }
    }

    private func fire() {
        guard !needsMac || macAnswers() else { return keyEcho(notConnectedEcho) }
        action()
        keyEcho(echo)
        noteUsage(usageName ?? Self.usageName(echo))
    }
}

/// The Mac's sleep timer as one wide key you slide along. Under your finger it turns into a 0–90
/// minute ruler, ticking every 5 minutes; let go to set it. Tap it to cancel a running timer. The
/// key's own words never change: what you're setting shows on the tape, the countdown on the glass.
private struct SleepSliderKey: View {
    let client: RemoteClient

    @Environment(\.theme) private var theme
    @Environment(ProStore.self) private var store
    @Environment(\.presentPro) private var presentPro
    @Environment(\.keyEcho) private var keyEcho

    @State private var pressed = false
    @State private var sliding = false
    @State private var minutes: Int?
    @State private var wasRunning = false

    private static let maxMinutes = 90
    private static let step = 5
    private static let inset: CGFloat = 14

    var body: some View {
        if store.isUnlocked {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                key(remaining: client.sleepTimerRemaining(at: context.date).flatMap { $0 > 0 ? $0 : nil })
            }
        } else {
            Button { presentPro(.paywall(.locked(.sleepTimer))) } label: {
                content(fill: 0, locked: true)
            }
            .buttonStyle(TapStyle(radius: KeyMetrics.keyRadius, outlined: false))
            .accessibilityLabel("Sleep timer, part of Pro")
        }
    }

    private func key(remaining: Int?) -> some View {
        let fill: CGFloat = {
            if sliding, let minutes { return CGFloat(minutes) / CGFloat(Self.maxMinutes) }
            if let remaining { return min(1, CGFloat(remaining) / CGFloat(Self.maxMinutes * 60)) }
            return 0
        }()
        return GeometryReader { proxy in
            content(fill: fill, locked: false)
                .background(KeyFace(pressed: pressed, radius: KeyMetrics.keyRadius))
                .scaleEffect(pressed && !sliding ? Motion.pressedScale : 1)
                .animation(pressed ? Motion.keyDown : Motion.keyUp, value: pressed)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in changed(value, width: proxy.size.width, running: remaining != nil) }
                        .onEnded { _ in ended() }
                )
        }
        .accessibilityElement()
        .accessibilityLabel("Mac sleep timer")
        .accessibilityValue(remaining.map { "\($0 / 60) minutes left" } ?? "Off")
        .accessibilityAdjustableAction { direction in
            guard client.isAnswering else { return keyEcho(notConnectedEcho) }
            let current = (remaining ?? 0) / 60
            let next = direction == .increment ? min(Self.maxMinutes, (current / 15 + 1) * 15) : max(0, (current - 1) / 15 * 15)
            if next > 0 { client.setSleepTimer(minutes: next) } else { client.cancelSleepTimer() }
        }
    }

    private func content(fill: CGFloat, locked: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: KeyMetrics.keyRadius, style: .continuous)
        return GeometryReader { proxy in
            let track = proxy.size.width - Self.inset * 2
            ZStack(alignment: .leading) {
                if fill > 0 {
                    Rectangle()
                        .fill(theme.accent.opacity(0.14))
                        .frame(width: Self.inset + track * fill)
                        .overlay(alignment: .trailing) {
                            if sliding { Rectangle().fill(theme.accent).frame(width: 2) }
                        }
                }
                if sliding {
                    RulerTicks(steps: Self.maxMinutes / Self.step)
                        .padding(.horizontal, Self.inset)
                        .frame(height: 6)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 9)
                }
                HStack(spacing: 12) {
                    KeyIcon("timer", size: 19)
                    Text("SLIDE TO SLEEP MAC")
                        .font(Faces.label(11))
                        .tracking(1.2)
                        .foregroundStyle(theme.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundStyle(theme.foreground)
                .padding(.leading, 18)
                .opacity(locked ? 0.35 : 1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .clipShape(shape)
            .overlay(alignment: .topTrailing) {
                if locked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(theme.secondary)
                        .padding(10)
                }
            }
        }
    }

    private func changed(_ value: DragGesture.Value, width: CGFloat, running: Bool) {
        if !pressed {
            pressed = true
            wasRunning = running
            Haptics.keyDown()
        }
        if !sliding {
            guard abs(value.translation.width) > 6 else { return }
            sliding = true
        }
        let fraction = ((value.location.x - Self.inset) / (width - Self.inset * 2)).clamped(to: 0...1)
        let m = Int((fraction * CGFloat(Self.maxMinutes / Self.step)).rounded()) * Self.step
        if m != minutes {
            minutes = m
            Haptics.repeatTick()
            keyEcho(m > 0 ? "MAC SLEEPS IN \(m) MIN" : "MAC STAYS AWAKE")
        }
    }

    private func ended() {
        Haptics.keyUp()
        if !client.isAnswering {
            keyEcho(notConnectedEcho)
        } else if sliding, let minutes {
            if minutes > 0 {
                client.setSleepTimer(minutes: minutes)
            } else if wasRunning {
                client.cancelSleepTimer()
            }
        } else if wasRunning {
            client.cancelSleepTimer()
            keyEcho("MAC STAYS AWAKE")
        } else {
            keyEcho("SLIDE TO SET A TIME")
        }
        pressed = false
        sliding = false
        minutes = nil
    }
}

/// The ruler's marks: one per step, a taller one every 30 minutes.
private struct RulerTicks: View {
    let steps: Int
    @Environment(\.theme) private var theme

    var body: some View {
        Canvas { context, size in
            for i in 0...steps {
                let x = size.width * CGFloat(i) / CGFloat(steps)
                let tall = i % 6 == 0
                let h = tall ? size.height : size.height * 0.55
                context.fill(Path(CGRect(x: x - 0.5, y: size.height - h, width: 1, height: h)), with: .color(theme.secondary.opacity(tall ? 0.8 : 0.5)))
            }
        }
        .allowsHitTesting(false)
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self { min(max(self, range.lowerBound), range.upperBound) }
}
