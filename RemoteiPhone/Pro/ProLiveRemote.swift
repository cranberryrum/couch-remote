import SwiftUI

// MARK: The live remote

/// The paywall's hero: the remote itself (glass and keys, as on the remote screen), playing
/// each Pro feature in turn. Swipe the glass to go from one feature to the next; keys press
/// themselves, the glass shows what happened, and for Night mode the whole paywall goes dark. Nothing here talks to a Mac; it's a demo built from the same
/// parts as the real remote, so it always looks like the app.
struct ProLiveRemote: View {
    /// Which feature is playing, as an index into `ProFeature.demoOrder`.
    @Binding var scene: Int
    /// Set once someone picks a feature; the demo then stays on it a little longer before moving on.
    @Binding var held: Bool

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pressed: DemoKey.ID?
    /// Hides the swipe hint once someone has swiped.
    @State private var swiped = false
    /// How far a finger has dragged the glass, while it's down.
    /// Springs back when the finger lifts.
    @GestureState(resetTransaction: Transaction(animation: .spring(duration: 0.3))) private var drag: CGFloat = 0

    private var feature: ProFeature { ProFeature.demoOrder[scene] }
    private var mode: DeckMode { feature.demoPage }

    var body: some View {
        VStack(spacing: 8) {
            glass
            DemoDeck(mode: mode, pressed: pressed)
        }
        .task(id: scene) { await play() }
        .sensoryFeedback(.selection, trigger: scene)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(feature.title). \(feature.detail)")
        .accessibilityHint("Swipe up or down to hear the other Pro features")
        .accessibilityAdjustableAction { direction in
            let count = ProFeature.demoOrder.count
            held = true
            scene = (scene + (direction == .increment ? 1 : count - 1)) % count
        }
    }

    // MARK: Glass

    private var glass: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return ZStack {
            theme.glass
            DemoScanLines()
            TimelineView(.periodic(from: .now, by: 1)) { context in
                FeatureScene(feature: feature, tick: Int(context.date.timeIntervalSinceReferenceDate),
                             ink: theme.glassText, dim: theme.glassDim, animate: !reduceMotion)
                    .id(feature)
                    .transition(.blurReplace)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.top, 14)
                    // The scene follows the finger and fades as it goes.
                    .offset(x: drag)
                    .opacity(1 - min(abs(drag) / 260, 0.6))
            }
        }
        .contentShape(Rectangle())
        .gesture(swipe)
        .overlay(alignment: .bottomLeading) {
            Text("‹  SWIPE  ›")
                .font(Faces.label(9))
                .tracking(1.4)
                .foregroundStyle(theme.glassDim)
                .padding(.leading, 14)
                .padding(.bottom, 13)
                .opacity(swiped ? 0 : 1)
                .animation(Motion.standard, value: swiped)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .top) {
            HStack {
                HStack(spacing: 4) {
                    Text("WORK LAPTOP")
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                }
                .foregroundStyle(theme.glassText)
                Spacer()
                Text("2 MS").foregroundStyle(theme.glassDim)
            }
            .font(Faces.readout(10.5))
            .tracking(1)
            .padding(.horizontal, 15)
            .padding(.top, 12)
        }
        .overlay(alignment: .bottomTrailing) {
            let on = feature == .airMouse
            HStack(spacing: 5) {
                Circle()
                    .fill(on ? theme.accent : theme.glassDim.opacity(0.35))
                    .frame(width: 5, height: 5)
                    .shadow(color: on ? theme.accent.opacity(0.7) : .clear, radius: 3)
                Text("AIR").font(Faces.label(9)).tracking(1).foregroundStyle(theme.glassDim)
            }
            .padding(.horizontal, 8)
            .frame(height: 20)
            .overlay(Capsule().strokeBorder(theme.glassDim.opacity(0.35), lineWidth: 1))
            .padding(10)
            .animation(Motion.quick, value: on)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(theme.line, lineWidth: 1))
        .frame(height: 144)
        .animation(Motion.easeOut(0.32), value: feature)
    }

    /// Swipe the glass: past 50 points, or a quick flick, moves one feature that way. Short drags
    /// spring back.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 12)
            .updating($drag) { value, state, _ in
                // A little resistance, so the scene trails the finger without leaving the glass.
                state = value.translation.width * 0.6
            }
            .onEnded { value in
                let flick = value.predictedEndTranslation.width
                let by = value.translation.width < -50 || flick < -160 ? 1
                    : value.translation.width > 50 || flick > 160 ? -1 : 0
                guard by != 0 else { return }
                let count = ProFeature.demoOrder.count
                held = true
                swiped = true
                withAnimation(Motion.easeOut(0.32)) { scene = (scene + by + count) % count }
            }
    }

    // MARK: Playback

    /// Presses this scene's key twice, then moves on to the next feature. Each scene plays for
    /// 3.5 s, or 9 s once someone has swiped or tapped an arrow, so they can read it.
    private func play() async {
        pressed = nil
        let clock = ContinuousClock()
        let start = clock.now
        if let key = feature.demoKey, !reduceMotion {
            try? await Task.sleep(for: .milliseconds(650))
            for _ in 0..<2 {
                guard !Task.isCancelled else { return }
                withAnimation(Motion.keyDown) { pressed = key }
                try? await Task.sleep(for: .milliseconds(170))
                withAnimation(Motion.keyUp) { pressed = nil }
                try? await Task.sleep(for: .milliseconds(1200))
            }
        }
        try? await Task.sleep(until: start + (held ? .seconds(9) : .milliseconds(3500)), clock: clock)
        guard !Task.isCancelled, !reduceMotion else { return }
        held = false
        withAnimation(.smooth(duration: 0.5)) { scene = (scene + 1) % ProFeature.demoOrder.count }
    }
}

// MARK: Which page and key each feature plays on

extension ProFeature {
    /// The order the live remote plays them in: the most visible first.
    static let demoOrder: [ProFeature] = [
        .videoKeys, .display, .sleepTimer, .nightMode, .soundOutput, .apps, .power,
        .airMouse, .pointer, .macs, .widgets, .shortcuts, .sendToMac, .future,
    ]

    /// The key page shown under the glass while this feature plays.
    var demoPage: DeckMode {
        switch self {
        case .videoKeys: .video
        case .display, .sleepTimer: .display
        case .apps: .apps
        case .power: .power
        default: .media
        }
    }

    /// The key that presses itself, if any.
    var demoKey: DemoKey.ID? {
        switch self {
        case .videoKeys: "captions"
        case .display: "brightUp"
        case .apps: "app0"
        case .sleepTimer: "slider"
        case .nightMode: "play"
        case .power: "lock"
        case .soundOutput: "volUp"
        default: nil
        }
    }
}

private struct DemoScanLines: View {
    var body: some View {
        Canvas { context, size in
            var y: CGFloat = 0
            while y < size.height {
                context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.white.opacity(0.03)))
                y += 3
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: Keys

/// One key on a demo page: what's printed on it and how many columns it spans.
struct DemoKey: Identifiable {
    typealias ID = String
    enum Face {
        case symbol(String, size: CGFloat = 20)
        case playPause
        case text(String)
        case slider
        case app(String, Color, Color = .white)
    }
    let id: ID
    let face: Face
    var span = 1
}

/// The pages of keys, laid out exactly like `DeckPages`.
private extension DeckMode {
    /// Rows of keys, and how many columns each row is divided into.
    var demoRows: [(columns: Int, keys: [DemoKey])] {
        switch self {
        case .media:
            [(4, [.init(id: "prev", face: .symbol("backward.end.fill")), .init(id: "play", face: .playPause, span: 2),
                  .init(id: "next", face: .symbol("forward.end.fill"))]),
             (4, [.init(id: "volDown", face: .symbol("speaker.wave.1.fill")), .init(id: "volUp", face: .symbol("speaker.wave.3.fill")),
                  .init(id: "mute", face: .symbol("speaker.slash.fill")), .init(id: "keyboard", face: .symbol("keyboard"))])]
        case .video:
            [(4, [.init(id: "back", face: .symbol("gobackward")), .init(id: "vplay", face: .playPause, span: 2),
                  .init(id: "fwd", face: .symbol("goforward"))]),
             (5, [.init(id: "full", face: .symbol("arrow.up.left.and.arrow.down.right")), .init(id: "captions", face: .symbol("captions.bubble.fill")),
                  .init(id: "tabPrev", face: .symbol("arrow.left.to.line")), .init(id: "tabNext", face: .symbol("arrow.right.to.line")),
                  .init(id: "esc", face: .text("esc"))])]
        case .display:
            [(4, [.init(id: "brightDown", face: .symbol("sun.min.fill", size: 17)), .init(id: "brightUp", face: .symbol("sun.max.fill", size: 22)),
                  .init(id: "zoomOut", face: .symbol("minus.magnifyingglass")), .init(id: "zoomIn", face: .symbol("plus.magnifyingglass"))]),
             (4, [.init(id: "slider", face: .slider, span: 3), .init(id: "night", face: .symbol("moon"))])]
        case .apps:
            [(4, [.init(id: "app0", face: .app("music.note", Color(hex: 0xF2304A))), .init(id: "app1", face: .app("play.tv.fill", Color(hex: 0x1C1C1E))),
                  .init(id: "app2", face: .app("safari.fill", Color(hex: 0x1F7BFF))), .init(id: "app3", face: .app("note.text", Color(hex: 0xF7B500)))]),
             (4, [.init(id: "app4", face: .app("photo.fill", Color(hex: 0x34C759))), .init(id: "app5", face: .app("envelope.fill", Color(hex: 0x1A73FF))),
                  .init(id: "app6", face: .app("apple.terminal.fill", Color(hex: 0x2C2C2E))), .init(id: "all", face: .symbol("square.grid.3x3.fill"))])]
        case .power:
            [(4, [.init(id: "sleep", face: .symbol("moon.zzz.fill"), span: 2), .init(id: "screen", face: .symbol("display")),
                  .init(id: "lock", face: .symbol("lock.fill"))]),
             (4, [.init(id: "restart", face: .symbol("arrow.clockwise"), span: 2), .init(id: "power", face: .symbol("power"), span: 2)])]
        }
    }
}

private struct DemoDeck: View {
    let mode: DeckMode
    let pressed: DemoKey.ID?

    var body: some View {
        KeyCluster {
            VStack(spacing: KeyMetrics.gap) {
                ForEach(Array(mode.demoRows.enumerated()), id: \.offset) { _, row in
                    DemoRow(columns: row.columns, keys: row.keys, pressed: pressed)
                }
            }
            .frame(height: 92)
            .id(mode)
            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 4)), removal: .opacity))
        }
        .animation(Motion.easeOut(0.3), value: mode)
    }
}

private struct DemoRow: View {
    let columns: Int
    let keys: [DemoKey]
    let pressed: DemoKey.ID?

    var body: some View {
        GeometryReader { proxy in
            let gap = KeyMetrics.gap
            let column = (proxy.size.width - gap * CGFloat(columns - 1)) / CGFloat(columns)
            HStack(spacing: gap) {
                ForEach(keys) { key in
                    DemoKeyView(key: key, down: pressed == key.id)
                        .frame(width: column * CGFloat(key.span) + gap * CGFloat(key.span - 1))
                }
            }
        }
    }
}

private struct DemoKeyView: View {
    let key: DemoKey
    let down: Bool

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        face
            .foregroundStyle(theme.foreground)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(KeyFace(pressed: down, radius: KeyMetrics.keyRadius))
            .scaleEffect(down && !reduceMotion ? Motion.pressedScale : 1)
    }

    @ViewBuilder
    private var face: some View {
        switch key.face {
        case .symbol(let name, let size):
            KeyIcon(name, size: size)
        case .playPause:
            HStack(spacing: 3) {
                Image(systemName: "play.fill").foregroundStyle(theme.accent)
                Image(systemName: "pause.fill")
            }
            .font(.system(size: 22, weight: .semibold))
        case .text(let text):
            Text(text).font(.system(size: 17, weight: .semibold, design: .rounded))
        case .slider:
            HStack(spacing: 10) {
                KeyIcon("timer", size: 18)
                Text("SLIDE TO SLEEP MAC")
                    .font(Faces.label(9.5))
                    .tracking(1)
                    .foregroundStyle(theme.secondary)
                Spacer(minLength: 0)
            }
            .padding(.leading, 14)
        case .app(let symbol, let fill, let ink):
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ink)
                .frame(width: 32, height: 32)
                .background(fill.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}

// MARK: Caption

/// Under the remote: the name of what's playing, one line on what it does, where it is in the
/// run ("3 OF 14"), and arrows for anyone who doesn't think to swipe.
struct ProFeatureCaption: View {
    @Binding var scene: Int
    @Binding var held: Bool
    @Environment(\.theme) private var theme

    private var count: Int { ProFeature.demoOrder.count }
    private var feature: ProFeature { ProFeature.demoOrder[scene] }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(feature.title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(theme.foreground)
                Text(feature.detail)
                    .font(.subheadline)
                    .foregroundStyle(theme.secondary)
                    .lineLimit(2, reservesSpace: true)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .id(feature)
            .transition(.blurReplace)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true) // the remote above reads it out

            HStack {
                Text("\(scene + 1) OF \(count)")
                    .font(Faces.label(11))
                    .tracking(1)
                    .monospacedDigit()
                    .foregroundStyle(theme.secondary)
                    .contentTransition(.numericText(value: Double(scene)))
                Spacer()
                HStack(spacing: 8) {
                    arrow("chevron.left", label: "Previous feature") { step(-1) }
                    arrow("chevron.right", label: "Next feature") { step(1) }
                }
            }
        }
        .padding(.horizontal, 2)
        .animation(Motion.easeOut(0.3), value: scene)
    }

    private func arrow(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(theme.foreground)
                .frame(width: 36, height: 36)
                .background(KeyFace(pressed: false, radius: 18, outlined: true))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(IconButtonStyle())
        .accessibilityLabel(label)
    }

    private func step(_ by: Int) {
        held = true
        withAnimation(.smooth(duration: 0.4)) { scene = (scene + by + count) % count }
    }
}
