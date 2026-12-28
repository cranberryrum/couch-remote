import SwiftUI

/// My Macs with nothing paired: the first-run setup.
///
/// The glass display shows what this iPhone can see on the Wi-Fi right now: still looking, then the
/// Mac by name and what it still needs. The three steps on the Mac sit under it and cross
/// themselves off as the Mac reports in, and the bottom key turns into "Scan pairing code" only
/// once there's something to scan.
struct SetupView: View {
    let client: RemoteClient
    let getMacApp: () -> Void
    let scan: () -> Void
    /// Pair by typing the 6-digit code instead of scanning.
    let enterCode: () -> Void

    @Environment(\.theme) private var theme
    @Environment(ProStore.self) private var store
    @Environment(\.presentPro) private var presentPro
    @State private var showHelp = false

    private enum Stage: Equatable {
        case looking
        case needsAccess(NearbyMac)
        case ready(NearbyMac)

        var mac: NearbyMac? {
            switch self {
            case .looking: nil
            case .needsAccess(let mac), .ready(let mac): mac
            }
        }
        var isReady: Bool { if case .ready = self { true } else { false } }
        var analyticsName: String {
            switch self {
            case .looking: "looking"
            case .needsAccess: "needs_access"
            case .ready: "ready"
            }
        }
    }

    /// The Mac furthest along wins, so a second Mac halfway through setup doesn't hide a ready one.
    private var stage: Stage {
        let macs = client.nearbyMacs
        if let mac = macs.first(where: \.isReady) { return .ready(mac) }
        if let mac = macs.first { return .needsAccess(mac) }
        return .looking
    }

    var body: some View {
        let stage = stage
        VStack(spacing: 14) {
            // The keys below stay on screen whatever the phone or text size: the display gives up
            // height first, and if that isn't enough the steps scroll.
            ViewThatFits(in: .vertical) {
                steps(stage)
                ScrollView { steps(stage) }
                    .scrollBounceBehavior(.basedOnSize)
            }
            .frame(maxHeight: .infinity, alignment: .top)

            keys(stage)
        }
        .animation(Motion.standard, value: stage)
        .onChange(of: stage.analyticsName, initial: true) { _, name in
            Analytics.captureOncePerLaunch(.setupStageReached, ["stage": name])
        }
        .sheet(isPresented: $showHelp) {
            SetupHelpSheet()
                .environment(\.theme, theme)
                .onAppear { Analytics.capture(.setupHelpOpened) }
        }
    }

    private func steps(_ stage: Stage) -> some View {
        VStack(spacing: 14) {
            SetupDisplay(mac: stage.mac, ready: stage.isReady)
                .layoutPriority(1)

            Shelf(title: "On your Mac", innerRadius: KeyMetrics.keyRadius, inset: KeyMetrics.gap) {
                Text("MACOS 14+")
                    .font(Faces.label(10.5))
                    .tracking(1)
                    .foregroundStyle(theme.secondary)
            } content: {
                VStack(spacing: KeyMetrics.gap) {
                    step(1, "Install Couch Remote", done: stage.mac != nil, chip: "Get link", action: getMacApp)
                    step(2, "Switch it on in Accessibility", done: stage.isReady, action: { showHelp = true })
                    step(3, "Show the pairing code", done: false, action: scan)
                }
            }

            if store.access == .trialNotStarted { trialNotice }
        }
    }

    private func keys(_ stage: Stage) -> some View {
        VStack(spacing: 2) {
            KeyCluster {
                if stage.isReady {
                    Button(action: scan) {
                        Label("Scan pairing code", systemImage: "qrcode.viewfinder")
                    }
                    .buttonStyle(ProButtonStyle(tray: false))
                    .transition(.opacity)
                } else {
                    HStack(spacing: KeyMetrics.gap) {
                        HomeKey(symbol: "square.and.arrow.up", title: "Send Mac app link", action: getMacApp)
                        HomeKey(symbol: "qrcode.viewfinder", title: "Scan code", action: scan)
                    }
                    .transition(.opacity)
                }
            }
            .animation(Motion.standard, value: stage.isReady)

            Button(stage.isReady ? "No camera? Enter code" : "Not finding it?") {
                if stage.isReady { enterCode() } else { showHelp = true }
            }
                .font(Faces.label(10.5))
                .tracking(1)
                .textCase(.uppercase)
                .foregroundStyle(theme.secondary)
                .frame(maxWidth: .infinity, minHeight: 40)
                .buttonStyle(IconButtonStyle())
                .contentTransition(.opacity)
        }
    }

    /// The deal, before the first connection starts the trial. Opens the paywall, which lists Pro.
    private var trialNotice: some View {
        Button { presentPro(.paywall(.browse)) } label: {
            (Text(store.trialNotice + " ")
             + Text("See what’s in Pro").fontWeight(.semibold).foregroundStyle(theme.foreground))
                .font(.footnote)
                .foregroundStyle(theme.secondary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(IconButtonStyle())
    }

    private func step(_ number: Int, _ title: String, done: Bool, chip: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text("\(number)")
                    .font(Faces.label(11).weight(.semibold))
                    .foregroundStyle(theme.secondary)
                    .frame(width: 14)
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(done ? theme.secondary : theme.foreground)
                    .strikethrough(done, color: theme.secondary.opacity(0.6))
                Spacer(minLength: 8)
                if done {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(theme.good)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                } else if let chip {
                    Text(chip.uppercased())
                        .font(Faces.label(9.5))
                        .tracking(0.9)
                        .foregroundStyle(theme.foreground)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(theme.line.opacity(theme.night ? 1 : 0.35), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(TapStyle(radius: KeyMetrics.keyRadius, outlined: false))
        .accessibilityLabel("Step \(number): \(title)\(done ? ", done" : "")")
    }
}

// MARK: The display

/// The glass display on the setup screen. While looking, a drop lands on the Wi-Fi disc every couple
/// of seconds and a wave runs out through a field of dots; once a Mac turns up the dots go still and
/// the Mac comes into focus where the disc was.
private struct SetupDisplay: View {
    let mac: NearbyMac?
    let ready: Bool

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Where the disc sits, as a fraction of the display.
    private static let center = UnitPoint(x: 0.5, y: 0.44)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
        ZStack {
            DotWave(live: mac == nil && !reduceMotion, center: Self.center, ink: theme.glassText)

            GeometryReader { proxy in
                ZStack {
                    if let mac {
                        Image(systemName: "laptopcomputer")
                            .font(.system(size: 54, weight: .ultraLight))
                            .foregroundStyle(theme.glassText)
                            .id(mac.id)
                            .transition(.focus(scale: 0.92, blur: 8, delay: 0.12))
                    } else {
                        disc.transition(.focus(scale: 0.6, blur: 8))
                    }
                }
                .position(x: proxy.size.width * Self.center.x, y: proxy.size.height * Self.center.y)
            }
            .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.5), value: mac == nil)

            VStack(alignment: .leading, spacing: 0) {
                status
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 3) {
                    Text(mac?.name ?? "No Mac yet")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(theme.glassText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(line)
                        .font(.footnote)
                        .foregroundStyle(theme.glassDim)
                        .lineLimit(2)
                }
                .contentTransition(.opacity)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            // Keep the words clear of the dots passing under them.
            .shadow(color: theme.glass, radius: 4)
            .shadow(color: theme.glass, radius: 10)
        }
        .frame(minHeight: 120, idealHeight: 120, maxHeight: 236)
        .background {
            shape.fill(theme.glass)
                .overlay(shape.fill(LinearGradient(colors: [.white.opacity(theme.night ? 0.03 : 0.08), .clear],
                                                   startPoint: .topLeading, endPoint: UnitPoint(x: 0.5, y: 0.45))))
        }
        .overlay(shape.strokeBorder(.white.opacity(0.04), lineWidth: 1))
        .clipShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mac.map { "\($0.name). \(line)" } ?? "Looking for your Mac on this Wi-Fi. \(line)")
    }

    private var disc: some View {
        Image(systemName: "wifi")
            .font(.system(size: 22, weight: .semibold))
            .foregroundStyle(theme.glassText.opacity(0.9))
            .frame(width: 58, height: 58)
            .background(Circle().fill(.white.opacity(0.04)))
            .overlay(Circle().strokeBorder(.white.opacity(0.08), lineWidth: 1))
    }

    @ViewBuilder private var status: some View {
        HStack(spacing: 7) {
            if mac != nil {
                LED(color: ready ? theme.good : theme.pending, blinking: false)
            }
            Text(statusText)
                .font(Faces.label(10))
                .tracking(1)
                .foregroundStyle(theme.glassDim)
                .contentTransition(.opacity)
        }
    }

    private var statusText: String {
        guard mac != nil else { return "LOOKING ON YOUR WI-FI" }
        return ready ? "READY TO PAIR" : "FOUND · NEEDS ONE SWITCH"
    }

    private var line: String {
        guard let mac else { return "Open Couch Remote on your Mac." }
        if !ready { return "Turn on Couch Remote in Accessibility on the Mac." }
        return mac.showingCode ? "The code is on the Mac. Scan it." : "Click “Show pairing code” on the Mac."
    }
}

/// A field of dots, and while `live`, a drop landing on `center` every couple of seconds: a wave runs
/// out through the dots, each one swelling and brightening as the crest passes, dipping, then giving a
/// smaller second bounce, like a ring on water. The swell dies away with distance.
private struct DotWave: View {
    let live: Bool
    let center: UnitPoint
    let ink: Color

    private static let gap: CGFloat = 13
    private static let period: Double = 2.4
    /// How fast the wave runs out, in points per second.
    private static let speed: Double = 120
    /// The disc's radius plus a little: no dots under it.
    private static let clear: CGFloat = 36
    /// Past this distance the swell has died out.
    private static let reach: Double = 330

    var body: some View {
        TimelineView(.animation(paused: !live)) { context in
            Canvas { g, size in
                let t = live ? context.date.timeIntervalSinceReferenceDate : 0
                let c = CGPoint(x: size.width * center.x, y: size.height * center.y)

                var y = Self.gap / 2 + 2
                while y < size.height {
                    var x = Self.gap / 2 + 3
                    while x < size.width {
                        defer { x += Self.gap }
                        let d = hypot(x - c.x, y - c.y)
                        guard d >= Self.clear else { continue }
                        var scale = 1.0, opacity = 0.1
                        if live {
                            let k = max(0, 1 - d / Self.reach)
                            let phase = (t - d / Self.speed).truncatingRemainder(dividingBy: Self.period)
                            (scale, opacity) = Self.drop(at: (phase < 0 ? phase + Self.period : phase) / Self.period, strength: k)
                        }
                        let r = 1.5 * scale
                        g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                               with: .color(ink.opacity(opacity)))
                    }
                    y += Self.gap
                }

                // The splash where the drop lands: a thin ring leaving the disc.
                if live {
                    let p = (t.truncatingRemainder(dividingBy: Self.period)) / Self.period / 0.22
                    if p < 1 {
                        let eased = 1 - pow(1 - p, 3)
                        let radius = 29 * (0.9 + 0.55 * eased)
                        g.stroke(Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)),
                                 with: .color(ink.opacity(0.35 * (1 - p))), lineWidth: 1)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// One dot's size and brightness at `p` (0…1) through a wave: crest, dip, a smaller second crest, rest.
    private static func drop(at p: Double, strength k: Double) -> (Double, Double) {
        let stops: [(p: Double, scale: Double, opacity: Double)] = [
            (0, 1, 0.1),
            (0.08, 1 + 1.9 * k, 0.12 + 0.85 * k),
            (0.18, 0.7, 0.04),
            (0.28, 1 + 0.8 * k, 0.1 + 0.38 * k),
            (0.42, 1, 0.1),
        ]
        guard p < 0.42 else { return (1, 0.1) }
        for i in 1..<stops.count where p <= stops[i].p {
            let a = stops[i - 1], b = stops[i]
            let f = (p - a.p) / (b.p - a.p)
            let s = f * f * (3 - 2 * f) // smoothstep, so the crest rounds over instead of peaking
            return (a.scale + (b.scale - a.scale) * s, a.opacity + (b.opacity - a.opacity) * s)
        }
        return (1, 0.1)
    }
}

// MARK: Help

/// "Not finding it?": the three things that are almost always the reason.
private struct SetupHelpSheet: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Mac not showing up?")
                    .font(.title2.bold())
                    .foregroundStyle(theme.foreground)
                Text("It's almost always one of these.")
                    .font(.subheadline)
                    .foregroundStyle(theme.secondary)
            }
            .padding(.horizontal, 4)

            Shelf("Check") {
                Card {
                    tip("wifi", "Same Wi-Fi", "The iPhone and the Mac need to be on the same network.")
                    RowDivider()
                    tip("menubar.rectangle", "Mac app open", "Look for the remote icon in the Mac's menu bar.")
                    RowDivider()
                    tip("lock.shield", "Accessibility on", "On the Mac: System Settings › Privacy & Security › Accessibility › Couch Remote.")
                    RowDivider()
                    tip("network", "Local Network on", "On this iPhone: Settings › Couch Remote › Local Network.")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 28)
        .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(theme.sheetBackground)
        .sheetDetents([.fraction(0.7), .large])
        .presentationDragIndicator(.visible)
        .sheetCorners()
        .presentationBackground(theme.sheetBackground)
        .preferredColorScheme(theme.colorScheme)
    }

    private func tip(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.body)
                .frame(width: 24)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.semibold))
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(theme.foreground)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: Focus transition

private struct FocusModifier: ViewModifier {
    let scale: CGFloat
    let blur: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        content.scaleEffect(scale).blur(radius: blur).opacity(opacity)
    }
}

private extension AnyTransition {
    /// Comes into focus: from a little small, soft and clear to sharp. Leaving reverses it.
    static func focus(scale: CGFloat, blur: CGFloat, delay: Double = 0) -> AnyTransition {
        .modifier(
            active: FocusModifier(scale: scale, blur: blur, opacity: 0),
            identity: FocusModifier(scale: 1, blur: 0, opacity: 1)
        )
        .animation(.timingCurve(0.23, 1, 0.32, 1, duration: delay > 0 ? 0.5 : 0.42).delay(delay))
    }
}
