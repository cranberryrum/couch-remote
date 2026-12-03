import RemoteKit
import SwiftUI
import UIKit

// MARK: Haptics

/// A real key has two clicks: one going down, a softer one coming back up. Every key fires both,
/// from the touch itself (never after an animation), so the click lands with the finger.
@MainActor
enum Haptics {
    private static let down = UIImpactFeedbackGenerator(style: .rigid)
    private static let up = UIImpactFeedbackGenerator(style: .soft)
    private static let tick = UIImpactFeedbackGenerator(style: .light)
    private static let selection = UISelectionFeedbackGenerator()
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let glide = UIImpactFeedbackGenerator(style: .light)

    static func keyDown() {
        down.impactOccurred(intensity: 0.8)
        up.prepare()
    }

    static func keyUp() {
        up.impactOccurred(intensity: 0.45)
        down.prepare()
    }

    /// Each repeat while a key is held (seek, volume, brightness).
    static func repeatTick() {
        tick.impactOccurred(intensity: 0.35)
        tick.prepare()
    }

    /// Flipping a switch or picking from a list.
    static func toggle() {
        selection.selectionChanged()
    }

    /// A firm click: the remote letting go when you pull it home, or landing back up.
    static func thunk() {
        medium.impactOccurred(intensity: 0.85)
        medium.prepare()
    }

    /// The faintest tick while a finger glides across the trackpad.
    static func glideTick() {
        glide.impactOccurred(intensity: 0.3)
        glide.prepare()
    }

    static func prepare() {
        down.prepare()
        tick.prepare()
    }
}

// MARK: The key

/// A key cap: a face that is a touch lighter at the top, with a thin highlight along its top edge.
/// No lip or drop shadow under it, so the tray's rounded corners stay clean. Pressed, the face
/// darkens and a soft shadow sits inside its top edge.
struct KeyFace: View {
    let pressed: Bool
    var radius: CGFloat = 0
    /// Keys on their own get the thin outline; keys in a tray share the tray's frame.
    var outlined = false

    @Environment(\.theme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape
            .fill(
                pressed
                    ? AnyShapeStyle(theme.keyPressed)
                    : AnyShapeStyle(LinearGradient(colors: [theme.keyTop, theme.keyBottom], startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                shape
                    .strokeBorder(
                        LinearGradient(colors: [theme.keyHighlight, .clear], startPoint: .top, endPoint: .center),
                        lineWidth: 1
                    )
                    .opacity(pressed ? 0.2 : 1)
            )
            .overlay(
                shape
                    .stroke(Color.black.opacity(theme.night ? 0.4 : 0.08), lineWidth: 6)
                    .blur(radius: 4)
                    .offset(y: 2)
                    .clipShape(shape)
                    .opacity(pressed ? 1 : 0)
            )
            .overlay {
                if outlined { shape.strokeBorder(theme.line, lineWidth: 1) }
            }
    }
}

/// Wraps the old dark surface for the classic (Pro) screens and the Recorder key for everything else.
struct ControlSurface<Content: View>: View {
    let isPressed: Bool
    var radius: CGFloat = Radius.control
    var prominent = false
    var outlined = true
    @ViewBuilder var content: Content

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if theme.classic {
            content
                .background(
                    isPressed ? theme.controlFillPressed : (prominent ? theme.controlFillProminent : theme.controlFill),
                    in: RoundedRectangle(cornerRadius: radius, style: .continuous)
                )
                .scaleEffect(isPressed && !reduceMotion ? Motion.pressedScale : 1)
                .animation(Motion.press, value: isPressed)
        } else {
            content
                .background(KeyFace(pressed: isPressed, radius: radius, outlined: outlined))
                .contentShape(Rectangle())
                .scaleEffect(isPressed && !reduceMotion ? Motion.pressedScale : 1)
                .animation(isPressed ? Motion.keyDown : Motion.keyUp, value: isPressed)
        }
    }
}

/// A normal tap: acts on release, so a touch that turns into a scroll cancels cleanly. Clicks down
/// on touch and up on release.
struct TapStyle: ButtonStyle {
    var radius: CGFloat = Radius.control
    var prominent = false
    /// False for keys inside a `KeyCluster`, which draws the frame.
    var outlined = true

    func makeBody(configuration: Configuration) -> some View {
        ControlSurface(isPressed: configuration.isPressed, radius: radius, prominent: prominent, outlined: outlined) {
            configuration.label
        }
        .onChange(of: configuration.isPressed) { _, pressed in
            if pressed { Haptics.keyDown() } else { Haptics.keyUp() }
        }
    }
}

/// Fires on touch-down and, if `repeats`, keeps firing while held (after a short delay), with a
/// small tick on each repeat. Releasing, sliding off, or the touch turning into a scroll all stop it.
struct PressFireStyle: ButtonStyle {
    var radius: CGFloat = Radius.control
    var prominent = false
    var outlined = true
    var repeats = false
    let fire: () -> Void

    func makeBody(configuration: Configuration) -> some View {
        PressFireBody(configuration: configuration, radius: radius, prominent: prominent, outlined: outlined, repeats: repeats, fire: fire)
    }
}

private struct PressFireBody: View {
    let configuration: ButtonStyleConfiguration
    let radius: CGFloat
    let prominent: Bool
    let outlined: Bool
    let repeats: Bool
    let fire: () -> Void

    @State private var repeater: Task<Void, Never>?

    var body: some View {
        ControlSurface(isPressed: configuration.isPressed, radius: radius, prominent: prominent, outlined: outlined) {
            configuration.label
        }
        .onChange(of: configuration.isPressed) { _, pressed in
            stop()
            guard !UIAccessibility.isVoiceOverRunning else { return }
            guard pressed else {
                Haptics.keyUp()
                return
            }
            Haptics.keyDown()
            fire()
            if repeats { start() }
        }
        .onDisappear { stop() }
    }

    private func start() {
        repeater = Task {
            try? await Task.sleep(for: Tuning.repeatDelay)
            while !Task.isCancelled {
                fire()
                Haptics.repeatTick()
                try? await Task.sleep(for: Tuning.repeatInterval)
            }
        }
    }

    private func stop() {
        repeater?.cancel()
        repeater = nil
    }
}

/// Bare icon buttons in the top bar: a soft dim and shrink on press, no background.
struct IconButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.55 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.92 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

// MARK: Clusters

/// Keys set into one shallow tray, like the button block on a recorder. Lay keys out inside with
/// `Grid(horizontalSpacing: KeyMetrics.gap, verticalSpacing: KeyMetrics.gap)` or stacks with the same gap.
nonisolated enum KeyMetrics {
    /// Space between keys, and between the keys and the tray's edge.
    static let gap: CGFloat = 4
    /// Every key in a tray: Apple's continuous (squircle) corner.
    static let keyRadius: CGFloat = 16
    /// The tray: the key radius plus the gap, so the corners stay concentric.
    static let trayRadius: CGFloat = keyRadius + gap
}

struct KeyCluster<Content: View>: View {
    var radius: CGFloat = KeyMetrics.trayRadius
    @ViewBuilder var content: Content

    @Environment(\.theme) private var theme

    var body: some View {
        // Each key rounds its own corners; the tray sits one gap outside them.
        content
            .padding(KeyMetrics.gap)
            .background(theme.line.opacity(theme.night ? 1 : 0.55), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// What sits on a key: the symbol in the middle, a small mono label in the corner.
struct KeyLabel: View {
    var symbol: String?
    var glyph: String?
    let title: String
    var tint: Color?
    var symbolSize: CGFloat = 20

    @Environment(\.theme) private var theme

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: symbolSize, weight: .semibold))
                } else if let glyph {
                    Text(glyph)
                        .font(.system(size: symbolSize - 2, weight: .semibold, design: .rounded))
                }
            }
            .foregroundStyle(tint ?? theme.foreground)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Text(title.uppercased())
                .font(Faces.label(9))
                .tracking(0.6)
                .foregroundStyle(theme.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.leading, 12)
                .padding(.bottom, 10)
        }
    }
}
