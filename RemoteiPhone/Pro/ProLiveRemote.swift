import SwiftUI

// MARK: The live remote

/// The paywall's hero: the remote itself (glass, tape and keys, as on the remote screen), playing
/// each Pro feature in turn. Keys press themselves, the glass shows what happened, and for Night
/// mode the whole paywall goes dark. Nothing here talks to a Mac; it's a demo built from the same
/// parts as the real remote, so it always looks like the app.
struct ProLiveRemote: View {
    /// Which feature is playing, as an index into `ProFeature.demoOrder`.
    @Binding var scene: Int
    /// Set once someone picks a feature; the demo then stays on it a little longer before moving on.
    @Binding var held: Bool

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pressed: DemoKey.ID?

    private var feature: ProFeature { ProFeature.demoOrder[scene] }
    private var mode: DeckMode { feature.demoPage }

    var body: some View {
        VStack(spacing: 6) {
            glass
            DemoTape(mode: mode)
            DemoDeck(mode: mode, pressed: pressed)
        }
        .task(id: scene) { await play() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(feature.title). \(feature.detail)")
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
            }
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
        .frame(height: 140)
        .animation(Motion.easeOut(0.32), value: feature)
    }

    // MARK: Playback

    /// Presses this scene's key every 1.4 s while it plays, then moves on to the next feature.
    private func play() async {
        pressed = nil
        let key = feature.demoKey
        let length: Duration = held ? .seconds(6) : .milliseconds(3200)
        if let key, !reduceMotion {
            try? await Task.sleep(for: .milliseconds(650))
            for _ in 0..<2 {
                guard !Task.isCancelled else { return }
                withAnimation(Motion.keyDown) { pressed = key }
                try? await Task.sleep(for: .milliseconds(170))
                withAnimation(Motion.keyUp) { pressed = nil }
                try? await Task.sleep(for: .milliseconds(1200))
            }
        } else {
            try? await Task.sleep(for: length)
        }
        if key != nil { try? await Task.sleep(for: held ? .seconds(3) : .milliseconds(100)) }
        guard !Task.isCancelled, !reduceMotion else { return }
        held = false
        scene = (scene + 1) % ProFeature.demoOrder.count
    }
}

// MARK: Which page and key each feature plays on

extension ProFeature {
    /// The order the live remote plays them in: the most visible first.
    static let demoOrder: [ProFeature] = [
        .videoKeys, .display, .apps, .sleepTimer, .nightMode, .airMouse, .soundOutput,
        .macs, .power, .widgets, .shortcuts, .sendToMac, .pointer, .future,
    ]

    /// A short name for the chips under the remote.
    var chip: String {
        switch self {
        case .macs: "All your Macs"
        case .sleepTimer: "Sleep timer"
        case .nightMode: "Night mode"
        case .display: "Brightness, zoom"
        case .videoKeys: "Captions, tabs"
        case .apps: "Open apps"
        case .power: "Sleep, lock, power"
        case .widgets: "Widgets"
        case .shortcuts: "Siri, Shortcuts"
        case .sendToMac: "Send to Mac"
        case .airMouse: "Air Mouse"
        case .pointer: "Big pointer"
        case .soundOutput: "Sound output"
        case .future: "Future features"
        }
    }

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

// MARK: Tape

/// The mode tape, as on the remote: names slide under the red needle when the page changes.
private struct DemoTape: View {
    let mode: DeckMode
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let cell = width * 0.34
            let progress = CGFloat(mode.rawValue)
            ZStack {
                theme.chip
                ZStack {
                    Canvas { context, size in
                        let pitch: CGFloat = 6
                        var x = (-progress * cell).truncatingRemainder(dividingBy: pitch * 5) - pitch * 5
                        var index = 0
                        while x < size.width + pitch {
                            let tall = index % 5 == 0
                            let h: CGFloat = tall ? 6 : 3.5
                            context.fill(Path(CGRect(x: x, y: size.height - h, width: 1, height: h)),
                                         with: .color(theme.chipText.opacity(tall ? 0.45 : 0.25)))
                            x += pitch
                            index += 1
                        }
                    }
                    .opacity(0.5)
                    ForEach(DeckMode.allCases) { item in
                        Text(item.title)
                            .font(Faces.label(11))
                            .tracking(1.6)
                            .foregroundStyle(theme.chipText)
                            .fixedSize()
                            .opacity(item == mode ? 1 : 0.38)
                            .position(x: width / 2 + (CGFloat(item.rawValue) - progress) * cell, y: proxy.size.height / 2)
                    }
                }
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.22),
                                             .init(color: .black, location: 0.78), .init(color: .clear, location: 1)],
                                     startPoint: .leading, endPoint: .trailing))
                DemoNeedle()
                    .fill(theme.accent)
                    .frame(width: 8, height: proxy.size.height)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .animation(.spring(duration: 0.45, bounce: 0), value: mode)
        }
        .frame(height: 28)
    }
}

private struct DemoNeedle: Shape {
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
            .frame(height: 104)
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

// MARK: Chips

/// Every Pro feature as a small chip; the one playing is lit. Tap one to play it.
struct ProFeatureChips: View {
    @Binding var scene: Int
    @Binding var held: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        ChipFlow(spacing: 5) {
            ForEach(Array(ProFeature.demoOrder.enumerated()), id: \.element) { index, feature in
                let on = index == scene
                Button {
                    held = true
                    scene = index
                } label: {
                    Text(feature.chip)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(on ? theme.glassText : theme.secondary)
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(on ? theme.glass : theme.keyTop, in: Capsule())
                        .overlay(Capsule().strokeBorder(theme.border, lineWidth: on ? 0 : 0.5))
                }
                .buttonStyle(IconButtonStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .animation(Motion.quick, value: scene)
        .sensoryFeedback(.selection, trigger: held ? scene : -1)
    }
}

/// Lays chips out in rows, wrapping to the next line when one doesn't fit.
private struct ChipFlow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0; var y: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].items.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].items.isEmpty {
                let y = rows[rows.count - 1].y + rows[rows.count - 1].height + spacing
                rows.append(Row(y: y))
            }
            var row = rows[rows.count - 1]
            row.width = row.items.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.items.append(index)
            rows[rows.count - 1] = row
        }
        return rows
    }
}
