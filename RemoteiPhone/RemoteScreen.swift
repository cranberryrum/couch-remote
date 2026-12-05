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
    @Environment(\.scenePhase) private var scenePhase
    @Environment(ProStore.self) private var store
    @AppStorage(VolumeButtonsSetting.key) private var volumeButtons = true
    @State private var keyboardActive = false
    @State private var progress: CGFloat = 0
    @State private var echo: String?
    @State private var echoTask: Task<Void, Never>?

    @Environment(\.horizontalSizeClass) private var sizeClass
    /// The size of the app's window, which the keyboard doesn't change.
    /// Seeded from the window so the first frame already has the right layout.
    @State private var space: CGSize = RemoteScreen.windowSize ?? .zero

    private static var windowSize: CGSize? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?
            .keyWindow?.bounds.size
    }

    private var mode: Int { Int(progress.rounded()) }

    /// How the remote is laid out for the space it has.
    private enum Layout {
        /// iPhone, or a narrow iPad window: display on top, keys below.
        case phone
        /// iPad upright: the same, with room for taller keys.
        case tall
        /// iPad sideways: display and keys side by side.
        case wide

        static let columnWidth: CGFloat = 340

        init(size: CGSize, sizeClass: UserInterfaceSizeClass?) {
            if sizeClass != .regular { self = .phone }
            else if size.width > size.height, size.width >= 700 { self = .wide }
            else { self = .tall }
        }
    }

    /// The tape and the keys, or while typing one strip of glass above the keyboard; putting the
    /// keyboard away brings them back where they were.
    @ViewBuilder
    private func controls(deckHeight: CGFloat) -> some View {
        if keyboardActive {
            KeyboardInputView(client: client, isActive: $keyboardActive, onActivity: idle.noteActivity)
                .frame(height: 50)
                .padding(.horizontal, 2)
                .transition(.opacity)
        } else {
            VStack(spacing: 10) {
                ModeTape(progress: $progress, echo: echo)
                    .padding(.horizontal, 2)
                DeckPages(client: client, progress: progress, keyboardActive: $keyboardActive, night: $night, height: deckHeight)
            }
            .transition(.opacity)
        }
    }

    var body: some View {
        let layout = Layout(size: space, sizeClass: sizeClass)
        Group {
            switch layout {
            case .phone:
                VStack(spacing: 10) {
                    Grabber(home: home)
                    GlassDisplay(client: client, home: home)
                    controls(deckHeight: 136)
                }
                .padding(.horizontal, 12)
            case .tall:
                // iPad upright: the same stack, with taller keys.
                VStack(spacing: 12) {
                    Grabber(home: home)
                    GlassDisplay(client: client, home: home)
                    controls(deckHeight: 184)
                }
                .padding(.horizontal, 20)
            case .wide:
                // iPad sideways: like a laptop, the trackpad on the left and the keys beside it,
                // low down where the thumbs are.
                VStack(spacing: 10) {
                    Grabber(home: home)
                    HStack(alignment: .bottom, spacing: 14) {
                        GlassDisplay(client: client, home: home)
                        controls(deckHeight: 220)
                            .frame(width: Layout.columnWidth)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .padding(.bottom, layout == .phone ? 8 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The layout follows the window, not the space the keyboard leaves: otherwise bringing up
        // the keyboard on an upright iPad would flip the remote sideways mid-sentence. The window
        // keeps its size when the keyboard rises, and tracks rotation, Split View and Stage Manager.
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
            space = Self.windowSize ?? size
        }
        .animation(Motion.quick, value: keyboardActive)
        .environment(\.keyEcho, say)
        .background {
            if catchesVolumeButtons {
                VolumeButtonCatcher { up in
                    idle.noteActivity()
                    client.send(.media(up ? .volumeUp : .volumeDown))
                    say(up ? "VOL +" : "VOL −")
                }
                .frame(width: 1, height: 1)
            }
        }
        .onChange(of: mode) { _, _ in clearEcho() }
        .onAppear { Haptics.prepare() }
        // A bigger pointer is Pro: back to the Mac's own size once the trial is over.
        .onChange(of: store.isUnlocked, initial: true) { _, unlocked in
            if !unlocked, client.pointerSize != Message.pointerSizeRange.lowerBound {
                client.setPointerSize(Message.pointerSizeRange.lowerBound)
            }
        }
    }

    /// Only while the remote is up, connected and in front, and only with Pro: otherwise the
    /// buttons are the iPhone's.
    private var catchesVolumeButtons: Bool {
        volumeButtons && store.isUnlocked && home.isPresented && client.isConnected && scenePhase == .active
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
    @Environment(ProStore.self) private var store
    @AppStorage(AirMouseSetting.key) private var airMouse = false
    @State private var pointing = false

    /// Air Mouse is Pro: after the trial the setting is kept but the trackpad comes back.
    private var airMouseOn: Bool { airMouse && store.isUnlocked }

    private var isReconnecting: Bool {
        if case .reconnecting = client.phase { return true }
        return false
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        ZStack {
            theme.glass
            ScanLines()
            if airMouseOn {
                AirPadView(client: client) { pointing = $0 }
                    .onDisappear { pointing = false }
                AimingReticle(pointing: pointing)
                    .transition(.opacity)
            } else {
                TrackpadView(client: client, traceColor: theme.traceUIColor)
            }
        }
        .animation(Motion.standard, value: airMouseOn)
        .overlay(alignment: .bottomTrailing) {
            AirSwitch(setting: $airMouse)
                .padding(.trailing, 8)
                .padding(.bottom, 6)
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

/// The air mouse's face: a thin ring in the middle of the glass. Waiting, it's wide, dim and
/// dashed; while you point it tightens, brightens and closes, with a dot at its centre.
private struct AimingReticle: View {
    let pointing: Bool

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .strokeBorder(pointing ? theme.glassText : theme.glassDim.opacity(0.7),
                                  style: StrokeStyle(lineWidth: 1, dash: pointing ? [] : [3, 5]))
                    .frame(width: 96, height: 96)
                    .scaleEffect(pointing || reduceMotion ? 1 : 1.25)
                Circle()
                    .fill(theme.glassText)
                    .frame(width: 5, height: 5)
                    .opacity(pointing ? 1 : 0)
                    .scaleEffect(pointing || reduceMotion ? 1 : 0.4)
            }
            .frame(width: 120, height: 120)
            Text(pointing ? "POINTING" : "HOLD TO POINT")
                .font(Faces.label(10.5))
                .tracking(1)
                .foregroundStyle(pointing ? theme.glassText : theme.glassDim)
                .contentTransition(.opacity)
        }
        // Tightens fast as you press; eases back out a touch slower when you let go.
        .animation(pointing ? .spring(duration: 0.22, bounce: 0) : .easeOut(duration: 0.3), value: pointing)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// "● AIR" in the glass's corner: turns the air mouse on and off. The light is lit while it's on.
private struct AirSwitch: View {
    @Binding var setting: Bool

    @Environment(\.theme) private var theme
    @Environment(ProStore.self) private var store
    @Environment(\.presentPro) private var presentPro

    private var isOn: Bool { setting && store.isUnlocked }

    var body: some View {
        Button {
            guard store.isUnlocked else { return presentPro(.paywall(.locked(.airMouse))) }
            Haptics.toggle()
            setting.toggle()
        } label: {
            HStack(spacing: 6) {
                if store.isUnlocked {
                    Circle()
                        .fill(isOn ? theme.accent : theme.glassDim.opacity(0.35))
                        .frame(width: 6, height: 6)
                        .shadow(color: isOn ? theme.accent.opacity(0.7) : .clear, radius: 3)
                } else {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(theme.glassDim)
                }
                Text("AIR")
                    .font(Faces.label(10.5))
                    .tracking(1)
                    .foregroundStyle(isOn ? theme.glassText : theme.glassDim)
            }
            .padding(.horizontal, 10)
            .frame(height: 26)
            .overlay(Capsule().strokeBorder(isOn ? theme.glassText.opacity(0.35) : theme.glassDim.opacity(0.35), lineWidth: 1))
            .animation(Motion.quick, value: isOn)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(store.isUnlocked ? "Air mouse" : "Air mouse, Pro")
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
        .accessibilityHint("Point by moving your iPhone instead of sliding on the glass")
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
    @AppStorage(VolumeButtonsSetting.key) private var volumeButtons = true
    @AppStorage(AirMouseSetting.key) private var airMouse = false

    static func symbol(_ kind: SoundOutput.Kind) -> String {
        switch kind {
        case .builtIn: "speaker.wave.2"
        case .headphones: "headphones"
        case .bluetooth: "airpods"
        case .display: "tv"
        case .airPlay: "airplayaudio"
        case .usb: "hifispeaker"
        case .other: "speaker"
        }
    }

    /// Pointer sizes offered, in tenths.
    private static let pointerSizes: [UInt8] = [10, 15, 20, 30, 40]

    // Reads the clipboard through the system's Paste button, so iOS doesn't ask "Allow Paste?"
    // each time: pressing it is the permission.

    /// The iPhone's clipboard onto the Mac's, then ⌘V.
    private func pasteOnMac(_ text: String?) {
        guard let text, !text.isEmpty else { return keyEcho("NOTHING COPIED") }
        if let link = Self.webLink(text) { return openLink(link) }
        guard client.sendToMacClipboard(text) else { return keyEcho("TOO LONG TO PASTE") }
        client.send(.key(.v, modifiers: .command))
        keyEcho("PASTED")
    }

    /// Copied text that is only a web link (no spaces, http or https).
    private static func webLink(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(where: \.isWhitespace), let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host != nil,
              url.absoluteString.utf8.count <= Message.maxURLBytes else { return nil }
        return url
    }

    /// A copied web link opens in the Mac's default browser.
    private func openLink(_ url: URL) {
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
                    // One button: a copied web link opens on the Mac, anything else is pasted.
                    Section("Paste on Mac") {
                        PasteButton(payloadType: String.self) { strings in
                            Task { @MainActor in pasteOnMac(strings.first) }
                        }
                    }
                    Button("Find Pointer", systemImage: "cursorarrow.rays") {
                        client.findPointer()
                        keyEcho("FINDING POINTER")
                    }
                    if store.isUnlocked {
                        Picker(selection: Binding(get: { client.pointerSize }, set: { client.setPointerSize($0) })) {
                            ForEach(Self.pointerSizes, id: \.self) { tenths in
                                Text(tenths == 10 ? "As on the Mac" : "\(tenths / 10)\(tenths % 10 == 0 ? "" : ".\(tenths % 10)")×").tag(tenths)
                            }
                        } label: {
                            Label("Pointer Size", systemImage: "cursorarrow")
                        }
                        .pickerStyle(.menu)
                    } else {
                        Button("Pointer Size (Pro)", systemImage: "lock.fill") { presentPro(.paywall(.locked(.pointer))) }
                    }
                    if !client.soundOutputs.isEmpty, !store.isUnlocked {
                        Button("Sound Output (Pro)", systemImage: "lock.fill") { presentPro(.paywall(.locked(.soundOutput))) }
                    } else if !client.soundOutputs.isEmpty {
                        Picker(selection: Binding(
                            get: { client.soundOutputs.first(where: \.isCurrent)?.id ?? 0 },
                            set: { id in
                                guard let output = client.soundOutputs.first(where: { $0.id == id }) else { return }
                                client.selectSoundOutput(output)
                                keyEcho("SOUND: \(output.name.uppercased())")
                            }
                        )) {
                            ForEach(client.soundOutputs) { output in
                                Label(output.name, systemImage: Self.symbol(output.kind)).tag(output.id)
                            }
                        } label: {
                            Label("Sound Output", systemImage: "hifispeaker")
                        }
                        .pickerStyle(.menu)
                    }
                    Divider()
                }
                if store.isUnlocked {
                    Toggle("Air Mouse", systemImage: "gyroscope", isOn: $airMouse)
                    Toggle("Volume Buttons Control Mac", systemImage: "speaker.wave.2", isOn: $volumeButtons)
                } else {
                    Button("Air Mouse (Pro)", systemImage: "lock.fill") { presentPro(.paywall(.locked(.airMouse))) }
                    Button("Volume Buttons Control Mac (Pro)", systemImage: "lock.fill") { presentPro(.paywall(.locked(.volumeButtons))) }
                }
                Divider()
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
