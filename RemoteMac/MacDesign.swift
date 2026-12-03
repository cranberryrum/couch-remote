import AppKit
import SwiftUI

/// The iPhone app's look, for the Mac: warm grey paper, keys on trays, a dark glass display,
/// small mono labels, and one red key for the thing to do next. Follows the Mac's light/dark setting.
struct MacTheme {
    var dark = false

    var background: Color { dark ? Color(hex: 0x161617) : Color(hex: 0xECECEA) }
    var foreground: Color { dark ? Color(hex: 0xE9E9E5) : Color(hex: 0x1A1A1A) }
    var secondary: Color { dark ? Color(hex: 0x8A8A86) : Color(hex: 0x7A7A76) }
    var line: Color { dark ? Color(hex: 0x0B0B0C) : Color(hex: 0xC6C6C1) }
    var tray: Color { dark ? line : line.opacity(0.55) }
    var shelf: Color { dark ? line : line.opacity(0.45) }

    var keyTop: Color { dark ? Color(hex: 0x29292B) : Color(hex: 0xF4F4F1) }
    var keyBottom: Color { dark ? Color(hex: 0x1F1F21) : Color(hex: 0xE2E2DE) }
    var keyPressed: Color { dark ? Color(hex: 0x1C1C1E) : Color(hex: 0xDDDDD8) }
    var keyHighlight: Color { dark ? .white.opacity(0.05) : .white.opacity(0.9) }

    var glass: Color { dark ? Color(hex: 0x0C0C0D) : Color(hex: 0x1B1B1D) }
    var glassText: Color { Color(hex: 0xE9E9E5) }
    var glassDim: Color { dark ? Color(hex: 0x6E6E72) : Color(hex: 0x86868A) }

    var good: Color { dark ? Color(hex: 0x3DBA6A) : Color(hex: 0x2FA35A) }
    var pending: Color { Color(hex: 0xE0952B) }
    var redTop: Color { Color(hex: 0xEF4A3D) }
    var redBottom: Color { Color(hex: 0xD63327) }

    /// The window background, as AppKit wants it (follows light/dark by itself).
    static let windowColor = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0x16 / 255, green: 0x16 / 255, blue: 0x17 / 255, alpha: 1)
            : NSColor(srgbRed: 0xEC / 255, green: 0xEC / 255, blue: 0xEA / 255, alpha: 1)
    }
}

enum MacMetrics {
    static let gap: CGFloat = 4
    static let keyRadius: CGFloat = 14
    static let trayRadius: CGFloat = 18
    static let card: CGFloat = 20
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

private struct MacThemeKey: EnvironmentKey {
    static let defaultValue = MacTheme()
}

extension EnvironmentValues {
    var macTheme: MacTheme {
        get { self[MacThemeKey.self] }
        set { self[MacThemeKey.self] = newValue }
    }
}

/// Sets the theme from the system appearance and paints the background.
struct Themed<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder var content: Content

    var body: some View {
        let theme = MacTheme(dark: scheme == .dark)
        content
            .environment(\.macTheme, theme)
            .background(theme.background)
    }
}

enum MacFaces {
    static func label(_ size: CGFloat = 10) -> Font { .system(size: size, weight: .medium, design: .monospaced) }
}

/// A small mono caps label, like the iPhone app's.
struct MonoLabel: View {
    let text: String
    var size: CGFloat = 10
    var color: Color?
    @Environment(\.macTheme) private var theme

    var body: some View {
        Text(text.uppercased())
            .font(MacFaces.label(size))
            .tracking(size * 0.1)
            .foregroundStyle(color ?? theme.secondary)
            .lineLimit(1)
    }
}

/// A status light. Blinking means "waiting on something".
struct MacLED: View {
    let color: Color
    var blinking = false
    @State private var dim = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .shadow(color: color.opacity(0.8), radius: 4)
            .opacity(dim ? 0.25 : 1)
            .onAppear {
                guard blinking else { return }
                withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) { dim = true }
            }
    }
}

/// A group with its title on the tray: what's in it, small and mono, above the keys.
struct MacShelf<Content: View, Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content
    @Environment(\.macTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                MonoLabel(text: title, size: 10)
                Spacer(minLength: 8)
                trailing
            }
            .padding(.horizontal, 10)
            .padding(.top, 9)
            .padding(.bottom, 8)
            VStack(spacing: MacMetrics.gap) { content }
        }
        .padding(MacMetrics.gap)
        .background(theme.shelf, in: RoundedRectangle(cornerRadius: MacMetrics.keyRadius + MacMetrics.gap, style: .continuous))
    }
}

extension MacShelf where Trailing == EmptyView {
    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.init(title: title, trailing: { EmptyView() }, content: content)
    }
}

/// Keys sit on a tray, one gap inside it.
struct MacTray<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.macTheme) private var theme

    var body: some View {
        content
            .padding(MacMetrics.gap)
            .background(theme.tray, in: RoundedRectangle(cornerRadius: MacMetrics.trayRadius, style: .continuous))
    }
}

/// A key: a soft gradient face with a lit top edge; it presses in.
struct KeyStyle: ButtonStyle {
    var radius: CGFloat = MacMetrics.keyRadius
    @Environment(\.macTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        configuration.label
            .foregroundStyle(theme.foreground)
            .background {
                if configuration.isPressed {
                    shape.fill(theme.keyPressed)
                } else {
                    shape.fill(LinearGradient(colors: [theme.keyTop, theme.keyBottom], startPoint: .top, endPoint: .bottom))
                        .overlay(shape.strokeBorder(LinearGradient(colors: [theme.keyHighlight, .clear], startPoint: .top, endPoint: .center), lineWidth: 1))
                }
            }
            .contentShape(shape)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.14), value: configuration.isPressed)
    }
}

/// The one red key: the thing to do next.
struct PrimaryKeyStyle: ButtonStyle {
    @Environment(\.macTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: MacMetrics.keyRadius, style: .continuous)
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background {
                shape.fill(LinearGradient(colors: [theme.redTop, theme.redBottom], startPoint: .top, endPoint: .bottom))
                    .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center), lineWidth: 1))
                    .brightness(configuration.isPressed ? -0.06 : 0)
            }
            .contentShape(shape)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(isEnabled ? 1 : 0.5)
            .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.14), value: configuration.isPressed)
    }
}

/// Quiet text-only actions ("Not now", "Quit").
struct QuietStyle: ButtonStyle {
    @Environment(\.macTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(MacFaces.label(10))
            .tracking(1)
            .textCase(.uppercase)
            .foregroundStyle(theme.secondary)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
    }
}

/// An on/off switch drawn like the rest: a key-coloured knob in a tray, green when on.
struct KeySwitch: View {
    let isOn: Bool
    @Environment(\.macTheme) private var theme

    var body: some View {
        Capsule()
            .fill(isOn ? theme.good : theme.line.opacity(theme.dark ? 1 : 0.7))
            .frame(width: 32, height: 19)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle()
                    .fill(LinearGradient(colors: [.white, Color(hex: 0xEDEDEA)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 15, height: 15)
                    .shadow(color: .black.opacity(0.2), radius: 1, y: 1)
                    .padding(2)
            }
            .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.2), value: isOn)
    }
}

/// The dark glass display: a soft sheen, a hairline edge, and a field of dots behind what's on it.
struct GlassDisplay<Content: View>: View {
    var height: CGFloat = 196
    var wave = false
    var waveCenter = UnitPoint(x: 0.5, y: 0.45)
    @ViewBuilder var content: Content
    @Environment(\.macTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MacMetrics.card, style: .continuous)
        ZStack {
            DotField(live: wave, center: waveCenter, ink: theme.glassText)
            content
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .background {
            shape.fill(theme.glass)
                .overlay(shape.fill(LinearGradient(colors: [.white.opacity(theme.dark ? 0.03 : 0.08), .clear],
                                                   startPoint: .topLeading, endPoint: UnitPoint(x: 0.5, y: 0.45))))
        }
        .overlay(shape.strokeBorder(.white.opacity(0.05), lineWidth: 1))
        .clipShape(shape)
    }
}

/// The same dot field as on the iPhone. While `live`, a drop lands on `center` every 2.4 s and a wave
/// runs out through the dots (swell, dip, smaller second swell), dying away with distance.
struct DotField: View {
    let live: Bool
    let center: UnitPoint
    let ink: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let gap: CGFloat = 13
    private static let period: Double = 2.4
    private static let speed: Double = 120
    private static let clear: CGFloat = 36
    private static let reach: Double = 330

    var body: some View {
        let animate = live && !reduceMotion
        TimelineView(.animation(paused: !animate)) { context in
            Canvas { g, size in
                let t = animate ? context.date.timeIntervalSinceReferenceDate : 0
                let c = CGPoint(x: size.width * center.x, y: size.height * center.y)
                var y = Self.gap / 2 + 2
                while y < size.height {
                    var x = Self.gap / 2 + 3
                    while x < size.width {
                        defer { x += Self.gap }
                        let d = hypot(x - c.x, y - c.y)
                        if live && d < Self.clear { continue }
                        var scale = 1.0, opacity = 0.1
                        if animate {
                            let k = max(0, 1 - d / Self.reach)
                            let phase = (t - d / Self.speed).truncatingRemainder(dividingBy: Self.period)
                            (scale, opacity) = Self.drop(at: (phase < 0 ? phase + Self.period : phase) / Self.period, strength: k)
                        }
                        let r = 1.5 * scale
                        g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(ink.opacity(opacity)))
                    }
                    y += Self.gap
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func drop(at p: Double, strength k: Double) -> (Double, Double) {
        let stops: [(p: Double, scale: Double, opacity: Double)] = [
            (0, 1, 0.1), (0.08, 1 + 1.9 * k, 0.12 + 0.85 * k), (0.18, 0.7, 0.04), (0.28, 1 + 0.8 * k, 0.1 + 0.38 * k), (0.42, 1, 0.1),
        ]
        guard p < 0.42 else { return (1, 0.1) }
        for i in 1..<stops.count where p <= stops[i].p {
            let a = stops[i - 1], b = stops[i]
            let f = (p - a.p) / (b.p - a.p)
            let s = f * f * (3 - 2 * f)
            return (a.scale + (b.scale - a.scale) * s, a.opacity + (b.opacity - a.opacity) * s)
        }
        return (1, 0.1)
    }
}

/// Text on the glass keeps a soft dark edge so the dots never get in the way of reading it.
extension View {
    func onGlass(_ theme: MacTheme) -> some View {
        shadow(color: theme.glass, radius: 3).shadow(color: theme.glass, radius: 8)
    }
}

/// Our windows: no title bar strip, the warm grey all the way up, traffic lights over the content.
extension NSWindow {
    func adoptCouchRemoteLook() {
        styleMask.insert(.fullSizeContentView)
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        backgroundColor = MacTheme.windowColor
        isMovableByWindowBackground = true
    }
}
