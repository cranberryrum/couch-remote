import RemoteKit
import SwiftUI

/// The remote itself, shown while connected (or while reconnecting after a drop).
///
/// Laid out like a field recorder: a dark glass display on top that is also the trackpad, a strip
/// of tape that picks a page of keys (Media, Video, Display), and the key tray. Pull down from the
/// grabber at the top to go back to My Macs; the Mac stays connected.
struct RemoteScreen: View {
    let client: RemoteClient
    let idle: IdleManager
    @Binding var night: Bool
    let home: HomePull

    @Environment(\.theme) private var theme
    @State private var keyboardActive = false
    @State private var progress: CGFloat = 0
    @State private var echo: String?
    @State private var echoTask: Task<Void, Never>?

    private var mode: Int { Int(progress.rounded()) }

    var body: some View {
        VStack(spacing: 10) {
            Grabber(home: home)

            GlassDisplay(client: client, home: home)

            // Typing swaps the tape and keys for one strip of glass above the keyboard; putting the
            // keyboard away brings them back where they were.
            if keyboardActive {
                KeyboardInputView(client: client, isActive: $keyboardActive, onActivity: idle.noteActivity)
                    .frame(height: 50)
                    .padding(.horizontal, 2)
                    .transition(.opacity)
            } else {
                VStack(spacing: 10) {
                    ModeTape(progress: $progress, echo: echo)
                        .padding(.horizontal, 2)
                    DeckPages(client: client, progress: progress, keyboardActive: $keyboardActive, night: $night)
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .animation(Motion.quick, value: keyboardActive)
        .environment(\.keyEcho, say)
        .onChange(of: mode) { _, _ in clearEcho() }
        .onAppear { Haptics.prepare() }
    }

    /// Shows what a key just did on the tape, then the mode's name again.
    private func say(_ text: String) {
        echo = text
        echoTask?.cancel()
        echoTask = Task {
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            echo = nil
        }
    }

    private func clearEcho() {
        echoTask?.cancel()
        echo = nil
    }
}

/// The handle at the top: pull down to put the remote back in its row on My Macs. It resists at
/// first; past the catch point it lets go and bends into a chevron.
private struct Grabber: View {
    let home: HomePull
    @Environment(\.theme) private var theme

    var body: some View {
        let angle: Double = home.armed ? 22 : 0
        ZStack {
            HStack(spacing: -1) {
                Capsule()
                    .frame(width: 16, height: 5)
                    .rotationEffect(.degrees(angle), anchor: .trailing)
                Capsule()
                    .frame(width: 16, height: 5)
                    .rotationEffect(.degrees(-angle), anchor: .leading)
            }
            .foregroundStyle(home.armed ? theme.foreground : theme.secondary.opacity(0.55))
            .animation(Motion.easeOut(0.16), value: home.armed)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 18)
        .contentShape(Rectangle().inset(by: -14))
        .gesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .global)
                .onChanged { home.pullChanged($0.translation.height) }
                .onEnded { home.pullEnded(translation: $0.translation.height, predicted: $0.predictedEndTranslation.height) }
        )
        .accessibilityElement()
        .accessibilityLabel("My Macs")
        .accessibilityHint("Goes back to your Macs. The Mac stays connected.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { home.goHome() }
    }
}

// MARK: Display

/// Dark glass with faint scan lines. The whole thing is the trackpad; the readouts float on top
/// and only the Mac name takes taps.
private struct GlassDisplay: View {
    let client: RemoteClient
    let home: HomePull

    @Environment(\.theme) private var theme

    private var isReconnecting: Bool {
        if case .reconnecting = client.phase { return true }
        return false
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        ZStack {
            theme.glass
            ScanLines()
            TrackpadView(client: client, traceColor: theme.traceUIColor)
        }
        .overlay(alignment: .top) {
            DisplayHeader(client: client, home: home)
                .padding(.horizontal, 16)
                .padding(.top, 12)
        }
        .overlay(alignment: .bottomLeading) {
            DisplayClock(client: client)
                .padding(.leading, 18)
                .padding(.bottom, 14)
                .allowsHitTesting(false)
        }
        .overlay {
            if isReconnecting {
                ReconnectingOverlay(client: client)
                    .transition(.opacity)
            }
        }
        .animation(Motion.standard, value: isReconnecting)
        .clipShape(shape)
        .overlay(shape.strokeBorder(theme.line, lineWidth: 1))
    }
}

/// Horizontal lines every 3 points, barely there: the texture of an old LCD.
private struct ScanLines: View {
    var body: some View {
        Canvas { context, size in
            var y: CGFloat = 0
            while y < size.height {
                context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.white.opacity(0.03)))
                y += 3
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// "STUDIO IMAC ⌄ ........ 9 MS". The name is a menu: My Macs, switch Mac, or disconnect.
private struct DisplayHeader: View {
    let client: RemoteClient
    let home: HomePull

    @Environment(\.theme) private var theme
    @Environment(ProStore.self) private var store
    @Environment(\.presentPro) private var presentPro

    @Environment(\.keyEcho) private var keyEcho

    /// The iPhone's clipboard onto the Mac's, then ⌘V. iOS may ask once to allow pasting.
    private func pasteOnMac() {
        guard let text = UIPasteboard.general.string, !text.isEmpty else { return keyEcho("NOTHING COPIED") }
        guard client.sendToMacClipboard(text) else { return keyEcho("TOO LONG TO PASTE") }
        client.send(.key(.v, modifiers: .command))
        keyEcho("PASTED")
    }

    /// A copied web link opens in the Mac's default browser.
    private func openCopiedLink() {
        let pasteboard = UIPasteboard.general
        let url = pasteboard.url ?? pasteboard.string.flatMap { URL(string: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        guard let url, let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host != nil else {
            return keyEcho("NO LINK COPIED")
        }
        guard url.absoluteString.utf8.count <= Message.maxURLBytes else { return keyEcho("LINK TOO LONG") }
        client.send(.openURL(url.absoluteString))
        keyEcho("OPENED ON MAC")
    }

    private var macName: String {
        if case .reconnecting = client.phase { return "RECONNECTING…" }
        return (client.activeMac?.displayName ?? "Mac").uppercased()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Menu {
                Button("My Macs", systemImage: "chevron.down") { home.goHome() }
                Divider()
                let others = client.pairedMacs.filter { $0.macID != client.activeMac?.macID }
                ForEach(others) { mac in
                    if store.isLocked(mac.macID, among: client.pairedMacs) {
                        Button {
                            presentPro(.paywall(.locked(.macs)))
                        } label: {
                            Label("\(mac.displayName) (Pro)", systemImage: "lock.fill")
                        }
                    } else {
                        Button("Switch to \(mac.displayName)") { client.connect(mac.macID) }
                            .disabled(!client.isOnline(mac.macID))
                    }
                }
                if !others.isEmpty { Divider() }
                if client.macHasActions {
                    Button("Paste on Mac", systemImage: "doc.on.clipboard") { pasteOnMac() }
                    Button("Open Copied Link on Mac", systemImage: "safari") { openCopiedLink() }
                    Divider()
                }
                Button("Disconnect", role: .destructive) { client.disconnect() }
            } label: {
                HStack(spacing: 7) {
                    TextMorph(macName)
                        .font(Faces.readout(11.5))
                        .tracking(0.5)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(theme.glassDim)
                }
                .foregroundStyle(theme.glassText)
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            .simultaneousGesture(TapGesture().onEnded { Haptics.toggle() })

            Spacer(minLength: 8)

            if let rtt = client.rttMs {
                TextMorph("\(Int(rtt.rounded())) MS", config: .init(timing: .curve(0.2), fadeEdge: 2))
                    .font(Faces.readout(11.5))
                    .monospacedDigit()
                    .foregroundStyle(theme.glassDim)
            }
        }
    }
}

/// A small light. Blinks slowly while the link is coming up.
struct LED: View {
    let color: Color
    var blinking = false
    @State private var dim = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .shadow(color: color.opacity(0.8), radius: 4)
            .opacity(blinking && dim ? 0.25 : 1)
            .onAppear { dim = true }
            .animation(blinking ? .easeInOut(duration: 0.8).repeatForever() : .default, value: dim)
    }
}

/// Bottom of the display: the sleep timer as a big thin clock while one is running. Otherwise the
/// glass is empty.
private struct DisplayClock: View {
    let client: RemoteClient

    @Environment(\.theme) private var theme

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            if let remaining = client.sleepTimerRemaining(at: context.date) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("MAC SLEEPS IN")
                        .font(Faces.label(10))
                        .tracking(0.8)
                        .foregroundStyle(theme.glassDim)
                    TextMorph(Self.clock(remaining), config: .init(timing: .curve(0.25), fadeEdge: 6))
                        .font(Faces.clock(46))
                        .foregroundStyle(theme.glassText)
                }
                .transition(.opacity)
            }
        }
    }

    static func clock(_ seconds: Int) -> String {
        String(format: "%02d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
    }
}

private struct ReconnectingOverlay: View {
    let client: RemoteClient
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 16) {
            ProgressView().tint(theme.glassText)
            Text("RECONNECTING")
                .font(Faces.label(11))
                .tracking(1.2)
                .foregroundStyle(theme.glassText)
            Button {
                client.disconnect()
            } label: {
                Text("STOP")
                    .font(Faces.label(11))
                    .tracking(1)
                    .foregroundStyle(theme.foreground)
                    .frame(width: 96, height: 40)
            }
            .buttonStyle(TapStyle(radius: 12))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.glass.opacity(0.85))
    }
}
