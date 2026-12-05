import RemoteKit
import SwiftUI

// MARK: Keys on My Macs

/// A key for My Macs, in the remote's style: the symbol in the middle, a small mono label under it.
/// Meant to sit in a `KeyCluster` tray.
struct HomeKey: View {
    let symbol: String
    let title: String
    var pro = false
    var tint: Color?
    let action: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            VStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 21, weight: .semibold))
                HStack(spacing: 6) {
                    Text(title.uppercased())
                        .font(Faces.label(10))
                        .tracking(0.8)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if pro { ProPill(locked: true) }
                }
            }
            .foregroundStyle(tint ?? theme.foreground)
            .frame(maxWidth: .infinity, minHeight: 78)
            .contentShape(Rectangle())
        }
        .buttonStyle(TapStyle(radius: KeyMetrics.keyRadius, outlined: false))
        .accessibilityLabel(title)
    }
}

// MARK: Swipe to forget

/// Swipe a Mac's row left to uncover a red Forget key behind it.
///
/// While the finger is down the row is the finger (1:1, rubber-banded past the right edge). On
/// release a spring takes over from the finger's speed: it opens to show the key, or closes. Swipe
/// past 60% of the row and the key fills it; let go there and it asks to forget straight away.
/// A tap on an open row closes it.
struct SwipeToForget<Content: View>: View {
    @Binding var isOpen: Bool
    /// Told when a swipe starts and ends, so the row's own tap can stand down.
    let onSwiping: (Bool) -> Void
    let onForget: () -> Void
    @ViewBuilder var content: Content

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var offset: CGFloat = 0
    @State private var width: CGFloat = 360
    @State private var axis: Axis?
    @State private var startOffset: CGFloat = 0
    @State private var pastOpen = false
    @State private var pastFull = false

    private static var openWidth: CGFloat { 84 }
    private var fullWidth: CGFloat { width * 0.6 }

    var body: some View {
        let reveal = max(0, -offset)
        ZStack(alignment: .trailing) {
            forgetKey(reveal: reveal)

            content
                .overlay {
                    if isOpen {
                        // Tapping an open row closes it instead of connecting.
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { close() }
                    }
                }
                .offset(x: offset)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .simultaneousGesture(drag)
        .onChange(of: isOpen) { _, open in
            if !open, axis == nil, offset != 0 { withAnimation(.spring(duration: 0.3, bounce: 0)) { offset = 0 } }
        }
        .accessibilityAction(named: "Forget") { onForget() }
    }

    private func forgetKey(reveal: CGFloat) -> some View {
        let keyWidth = max(0, reveal - KeyMetrics.gap * 2)
        let progress = (reveal / Self.openWidth).clamped(to: 0...1)
        return Button {
            Haptics.toggle()
            onForget()
            close()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: "trash.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .scaleEffect(0.6 + 0.4 * progress)
                if pastFull {
                    Text("FORGET")
                        .font(Faces.label(10))
                        .tracking(0.8)
                        .transition(.opacity)
                }
            }
            .foregroundStyle(Color.white)
            .opacity(progress)
            .frame(width: keyWidth)
            .frame(maxHeight: .infinity)
            .background(theme.accent, in: RoundedRectangle(cornerRadius: KeyMetrics.keyRadius, style: .continuous))
        }
        .buttonStyle(IslandlessPressStyle())
        .opacity(reveal > 6 ? 1 : 0)
        .animation(Motion.quick, value: pastFull)
        .accessibilityHidden(true)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                if axis == nil {
                    // Decide once: a mostly-sideways start is a swipe, anything else is left to scrolling.
                    axis = abs(value.translation.width) > abs(value.translation.height) ? .horizontal : .vertical
                    startOffset = offset
                    if axis == .horizontal { onSwiping(true) }
                }
                guard axis == .horizontal else { return }
                var x = startOffset + value.translation.width
                if x > 0 { x *= 0.2 }                                   // rubber band to the right
                if -x > width { x = -width - (-x - width) * 0.2 }      // and past the far edge
                offset = x

                let nowOpen = -x > Self.openWidth
                if nowOpen != pastOpen { pastOpen = nowOpen; if nowOpen { Haptics.glideTick() } }
                let nowFull = -x > fullWidth
                if nowFull != pastFull { pastFull = nowFull; nowFull ? Haptics.thunk() : Haptics.toggle() }
            }
            .onEnded { value in
                defer {
                    axis = nil
                    // Let the row's tap (which ends with this same touch) see the swipe first.
                    Task { try? await Task.sleep(for: .milliseconds(250)); onSwiping(false) }
                }
                guard axis == .horizontal else { return }
                let projected = startOffset + value.predictedEndTranslation.width
                if pastFull {
                    pastFull = false
                    withAnimation(.spring(duration: 0.3, bounce: 0)) { offset = -width }
                    onForget()
                    Task {
                        try? await Task.sleep(for: .milliseconds(350))
                        close()
                    }
                } else if -projected > Self.openWidth / 2 {
                    isOpen = true
                    withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.4, bounce: 0.15)) { offset = -Self.openWidth }
                } else {
                    close()
                }
                pastOpen = -offset > Self.openWidth
            }
    }

    private func close() {
        isOpen = false
        pastOpen = false
        pastFull = false
        withAnimation(.spring(duration: 0.3, bounce: 0)) { offset = 0 }
    }
}

/// Presses in a little, nothing else (the Forget key draws its own face).
struct IslandlessPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(Motion.easeOut(0.14), value: configuration.isPressed)
    }
}

// MARK: The display

extension PairedMac {
    /// A picture of the kind of Mac, guessed from its name.
    var symbolName: String {
        let name = displayName.lowercased()
        if name.contains("macbook") || name.contains("laptop") { return "laptopcomputer" }
        if name.contains("mini") { return "macmini" }
        if name.contains("studio") && !name.contains("imac") { return "macstudio" }
        return "desktopcomputer"
    }
}

/// The top of My Macs: the Mac you'll most likely use, on the remote's own glass display.
/// The whole display is one button: it connects, or reopens the remote when it's already live.
struct MacDisplay: View {
    let mac: PairedMac
    let status: String
    let online: Bool
    let live: Bool
    let connecting: Bool
    let locked: Bool
    let action: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    if locked {
                        HStack(spacing: 4) {
                            Image(systemName: "lock.fill").font(.system(size: 9, weight: .bold))
                            Text("PRO").font(Faces.label(10)).tracking(0.6)
                        }
                        .foregroundStyle(theme.glassText)
                    }
                }

                Image(systemName: mac.symbolName)
                    .font(.system(size: 60, weight: .ultraLight))
                    .foregroundStyle(theme.glassText)
                    .opacity(online || live ? 0.95 : 0.4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentTransition(.symbolEffect(.replace))

                HStack(alignment: .lastTextBaseline, spacing: 10) {
                    Text(mac.displayName)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(theme.glassText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    cue
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .frame(height: 188)
            .background {
                let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                shape.fill(theme.glass)
                    .overlay(
                        shape.fill(LinearGradient(colors: [.white.opacity(theme.night ? 0.03 : 0.08), .clear],
                                                  startPoint: .topLeading, endPoint: UnitPoint(x: 0.5, y: 0.45)))
                    )
                    .overlay(shape.strokeBorder(.white.opacity(0.04), lineWidth: 1))
            }
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(DisplayPressStyle())
        .accessibilityLabel("\(mac.displayName), \(status.lowercased())")
    }

    /// What a tap does, written on the glass.
    @ViewBuilder private var cue: some View {
        if connecting {
            ProgressView().tint(theme.glassText)
        } else if live || (online && !locked) {
            HStack(spacing: 6) {
                Text(live ? "OPEN" : "CONNECT").font(Faces.label(10)).tracking(0.9)
                Image(systemName: live ? "arrow.up.right" : "arrow.right").font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(theme.glassText)
            .padding(.horizontal, 10)
            .frame(height: 30)
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(theme.glassText.opacity(0.18), lineWidth: 1))
        } else if !online && !locked {
            Text("OPEN THE MAC APP")
                .font(Faces.label(9.5))
                .tracking(0.8)
                .foregroundStyle(theme.glassDim)
        }
    }
}

/// A status light and its word, for a shelf's title line.
struct StatusTag: View {
    let text: String
    let color: Color
    var blinking = false
    /// Off for a plain word, where a light would only be decoration (the paywall).
    var light = true
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 7) {
            if light { LED(color: color, blinking: blinking) }
            Text(text)
                .font(Faces.label(10.5))
                .tracking(1)
                .foregroundStyle(theme.secondary)
                .lineLimit(1)
                .contentTransition(.interpolate)
                .animation(Motion.standard, value: text)
        }
        .fixedSize()
    }
}

/// The display presses in a touch, like glass under a thumb.
struct DisplayPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .brightness(configuration.isPressed ? -0.02 : 0)
            .animation(Motion.easeOut(0.14), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { Haptics.keyDown() } else { Haptics.keyUp() }
            }
    }
}

// MARK: Long press preview

/// What lifts out of the list on a long press: the Mac on its own little glass display.
struct MacPreviewCard: View {
    let mac: PairedMac
    let status: String
    let online: Bool

    @Environment(\.theme) private var theme

    private var symbol: String { mac.symbolName }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                theme.glass
                Image(systemName: symbol)
                    .font(.system(size: 46, weight: .light))
                    .foregroundStyle(theme.glassText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                HStack(spacing: 7) {
                    LED(color: online ? theme.good : theme.glassDim)
                    Text(status)
                        .font(Faces.label(9.5))
                        .tracking(0.8)
                        .foregroundStyle(theme.glassDim)
                }
                .padding(14)
            }
            .frame(height: 128)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(8)

            Text(mac.displayName)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(theme.foreground)
                .lineLimit(1)
                .padding(.horizontal, 18)
                .padding(.top, 6)
                .padding(.bottom, 18)
        }
        .frame(width: 300)
        .background(theme.background)
    }
}

// MARK: Forget sheet

/// Asks before forgetting a Mac, with a small picture of what it means: the Mac and this iPhone
/// drift apart and the link between them breaks.
struct ForgetSheet: View {
    let mac: PairedMac
    let confirm: () -> Void
    let cancel: () -> Void

    @Environment(\.theme) private var theme
    /// The sheet is exactly as tall as what's in it.
    @State private var height: CGFloat = 360
    @State private var safeBottom: CGFloat = 0

    /// A height detent counts the home bar's safe area, which an iOS 26 floating sheet doesn't sit
    /// over; take it back out so the gap under the keys matches the gap at their sides.
    private var floatingSafeBottom: CGFloat {
        if #available(iOS 26, *) { return safeBottom } else { return 0 }
    }

    /// One inset for the sides and the bottom, so the key tray sits evenly inside the sheet's
    /// rounded bottom and its corners run parallel to the sheet's (and so the phone's).
    private var inset: CGFloat {
        if #available(iOS 26, *) { return 24 } else { return 20 }
    }

    var body: some View {
        VStack(spacing: 0) {
            UnpairPicture()
                .padding(.top, 40)

            VStack(spacing: 6) {
                Text("Forget \(mac.displayName)?")
                    .font(.title3.bold())
                    .foregroundStyle(theme.foreground)
                Text("To use it again, pair it from the Mac's “Pair New iPhone…” menu.")
                    .font(.subheadline)
                    .foregroundStyle(theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.top, 24)

            KeyCluster {
                HStack(spacing: KeyMetrics.gap) {
                    HomeKey(symbol: "arrow.uturn.backward", title: "Keep it", action: cancel)
                    HomeKey(symbol: "trash", title: "Forget", tint: theme.accent) {
                        Haptics.thunk()
                        confirm()
                    }
                }
            }
            .padding(.top, 28)
        }
        .padding(.horizontal, inset)
        .padding(.bottom, inset)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .frame(maxHeight: .infinity, alignment: .bottom)
        .modifier(FloatingSheetBottom())
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { safeBottom = $0 }
        .presentationDetents([.height(max(200, height - floatingSafeBottom))])
        .presentationDragIndicator(.visible)
        .sheetCorners()
        .presentationBackground(theme.background)
    }
}

/// iOS 26 sheets float clear of the home bar but still report its safe area, which would leave
/// a deeper gap under the content than at its sides. Measure from the sheet's real bottom edge.
private struct FloatingSheetBottom: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.ignoresSafeArea(.container, edges: .bottom)
        } else {
            content
        }
    }
}

/// Mac and iPhone on two keys, joined by a dotted line. On appear they ease apart and the line
/// parts in the middle around a small red break.
private struct UnpairPicture: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var apart = false

    var body: some View {
        HStack(spacing: 0) {
            tile("desktopcomputer")
                .offset(x: apart ? -10 : 0)
            ZStack {
                HStack(spacing: apart ? 26 : 0) {
                    dots.frame(maxWidth: .infinity)
                    dots.frame(maxWidth: .infinity)
                }
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(theme.accent, in: Circle())
                    .scaleEffect(apart ? 1 : 0.5)
                    .opacity(apart ? 1 : 0)
            }
            .frame(width: 96)
            tile("iphone")
                .offset(x: apart ? 10 : 0)
        }
        .onAppear {
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.7, bounce: 0.2).delay(0.25)) { apart = true }
        }
        .accessibilityHidden(true)
    }

    private var dots: some View {
        Line()
            .stroke(theme.secondary.opacity(0.6), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 6]))
            .frame(height: 2)
    }

    private func tile(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 24, weight: .medium))
            .foregroundStyle(theme.foreground)
            .frame(width: 64, height: 64)
            .background(KeyFace(pressed: false, radius: KeyMetrics.keyRadius, outlined: true))
    }

    private struct Line: Shape {
        nonisolated func path(in rect: CGRect) -> Path {
            Path { p in
                p.move(to: CGPoint(x: rect.minX, y: rect.midY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            }
        }
    }
}
