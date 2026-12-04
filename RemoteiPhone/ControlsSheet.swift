import RemoteKit
import SwiftUI

/// The second page of controls: everything that isn't needed every minute.
struct ControlsSheet: View {
    let client: RemoteClient
    @Binding var night: Bool

    @Environment(\.theme) private var theme
    @Environment(ProStore.self) private var store
    @State private var showGetMac = false
    @State private var showAbout = false


    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Controls")
                        .font(.title2.bold())
                        .foregroundStyle(theme.foreground)
                    Text((client.activeMac?.displayName ?? "Mac").uppercased())
                        .font(Faces.label(10.5))
                        .tracking(0.8)
                        .foregroundStyle(theme.secondary)
                }
                .padding(.top, 10)

                ProCard()

                section("Video and tabs") {
                    KeyCluster {
                        Grid(horizontalSpacing: KeyMetrics.gap, verticalSpacing: KeyMetrics.gap) {
                        GridRow {
                        ControlTile(symbol: "arrow.up.left.and.arrow.down.right", title: "Fullscreen") { client.send(.key(.f)) }
                        ControlTile(symbol: "speaker.slash.fill", title: "Mute") { client.send(.key(.m)) }
                        ControlTile(symbol: "captions.bubble.fill", title: "Captions", pro: .videoKeys) { client.send(.key(.c)) }
                        }
                        GridRow {
                        ControlTile(glyph: "esc", title: "Escape") { client.send(.key(.escape)) }
                        ControlTile(symbol: "chevron.left.square", title: "Previous tab", pro: .videoKeys) {
                            client.send(.key(.tab, modifiers: [.control, .shift]))
                        }
                        ControlTile(symbol: "chevron.right.square", title: "Next tab", pro: .videoKeys) {
                            client.send(.key(.tab, modifiers: .control))
                        }
                        }
                        }
                    }
                }

                section("Trackpad gestures") {
                    Card {
                        GestureRow(symbol: "cursorarrow.click.2", title: "Right click", hint: "Tap with 2 fingers")
                        RowDivider()
                        GestureRow(symbol: "plus.magnifyingglass", title: "Zoom the page", hint: "Pinch")
                        RowDivider()
                        GestureRow(symbol: "rectangle.3.group", title: "Mission Control", hint: "3 fingers up")
                        RowDivider()
                        GestureRow(symbol: "macwindow.on.rectangle", title: "App windows", hint: "3 fingers down")
                        RowDivider()
                        GestureRow(symbol: "arrow.left.and.right", title: "Switch desktops", hint: "3 fingers sideways")
                    }
                }

                section("Display", pro: true, footnote: "Brightness works on the Mac's built-in or an Apple display.") {
                    Card {
                        StepRow(symbol: "sun.max", title: "Brightness") {
                            StepButton(symbol: "minus", label: "Brightness down") { client.send(.media(.brightnessDown)) }
                            StepButton(symbol: "plus", label: "Brightness up") { client.send(.media(.brightnessUp)) }
                        }
                        RowDivider()
                        StepRow(symbol: "plus.magnifyingglass", title: "Zoom") {
                            StepButton(symbol: "minus", label: "Zoom out") { client.send(.key(.minus, modifiers: .command)) }
                            ResetButton(label: "Reset zoom") { client.send(.key(.zero, modifiers: .command)) }
                            StepButton(symbol: "plus", label: "Zoom in") { client.send(.key(.equal, modifiers: .command)) }
                        }
                    }
                    .proGate(.display)
                }

                section("Sleep", pro: true) {
                    Card {
                        SleepTimerMenu(client: client, showsWhenIdle: true) { remaining in
                            HStack(spacing: 12) {
                                Image(systemName: "moon.zzz")
                                    .frame(width: 24)
                                Text("Sleep timer")
                                Spacer()
                                Text(remaining.map { String(format: "%d:%02d", $0 / 60, $0 % 60) } ?? "Off")
                                    .monospacedDigit()
                                    .foregroundStyle(theme.secondary)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.footnote)
                                    .foregroundStyle(theme.secondary)
                            }
                            .font(.body)
                            .foregroundStyle(theme.foreground)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 56)
                            .contentShape(Rectangle())
                        }
                    }
                    .proGate(.sleepTimer)
                }

                section("Appearance", pro: true) {
                    Card {
                        Toggle(isOn: $night) {
                            HStack(spacing: 12) {
                                Image(systemName: "moon")
                                    .frame(width: 24)
                                Text("Night mode")
                            }
                            .foregroundStyle(theme.foreground)
                        }
                        .tint(theme.accent)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 56)
                    }
                    .proGate(.nightMode)
                }

                section("Mac app and about") {
                    Card {
                        Button { showGetMac = true } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "arrow.down.circle")
                                    .frame(width: 24)
                                Text("Get the Mac app")
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(theme.secondary)
                            }
                            .font(.body)
                            .foregroundStyle(theme.foreground)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 56)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        RowDivider()
                        Button { showAbout = true } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "person.crop.circle")
                                    .frame(width: 24)
                                Text("About the creator")
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(theme.secondary)
                            }
                            .font(.body)
                            .foregroundStyle(theme.foreground)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 56)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                if store.isTestBuild {
                    DebugRow()
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(theme.sheetBackground)
        .getMacAppSheet(isPresented: $showGetMac, theme: theme)
        .aboutSheet(isPresented: $showAbout, theme: theme)
        .proPresenter(client: client)
    }

    private func section<Content: View>(
        _ title: String,
        pro: Bool = false,
        footnote: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if theme.classic {
                HStack(spacing: 8) {
                    Text(title.uppercased())
                        .font(Faces.label(10.5))
                        .tracking(1)
                        .foregroundStyle(theme.secondary)
                    if pro && !store.access.isPaidOrGifted {
                        ProPill(locked: !store.isUnlocked)
                    }
                }
                .padding(.leading, 4)
                content()
            } else {
                Shelf(title: title) {
                    if pro && !store.access.isPaidOrGifted {
                        ProPill(locked: !store.isUnlocked)
                    }
                } content: {
                    content()
                }
            }
            if let footnote {
                Text(footnote)
                    .font(.footnote)
                    .foregroundStyle(theme.secondary)
                    .padding(.horizontal, 4)
            }
        }
    }
}

// MARK: Pieces

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.theme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.classic ? Radius.card : 18, style: .continuous)
        VStack(spacing: 0) { content }
            .background(theme.classic ? theme.controlFill : theme.keyTop, in: shape)
            .overlay {
                if !theme.classic { shape.strokeBorder(theme.keyHighlight, lineWidth: 1) }
            }
    }
}

/// A titled shelf: a label on an outer tray, the content set inside it with an even inset.
/// The tray's corners are the content's plus the inset, so the two curves run parallel.
struct Shelf<Content: View, Trailing: View>: View {
    let title: String
    /// The corner radius of what sits inside.
    var innerRadius: CGFloat = 18
    var inset: CGFloat = 6
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(title.uppercased())
                    .font(Faces.label(10.5))
                    .tracking(1)
                    .foregroundStyle(theme.secondary)
                Spacer(minLength: 8)
                trailing
            }
            .padding(.horizontal, 14 - inset)
            .padding(.top, 13 - inset)
            .padding(.bottom, 11)
            content
        }
        .padding(inset)
        .background(
            theme.line.opacity(theme.night ? 1 : 0.45),
            in: RoundedRectangle(cornerRadius: innerRadius + inset, style: .continuous)
        )
    }
}

extension Shelf where Trailing == EmptyView {
    init(_ title: String, innerRadius: CGFloat = 18, inset: CGFloat = 6, @ViewBuilder content: () -> Content) {
        self.init(title: title, innerRadius: innerRadius, inset: inset, trailing: { EmptyView() }, content: content)
    }
}

struct RowDivider: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Rectangle()
            .fill(theme.border)
            .frame(height: 1)
            .padding(.leading, 52)
    }
}

/// A tile that sends one key on release.
private struct ControlTile: View {
    var symbol: String?
    /// Text shown in place of an icon (for keys that have no good symbol, like "esc").
    var glyph: String?
    let title: String
    /// Part of Pro: shows the PRO tag until Pro is bought, and opens the paywall when locked.
    var pro: ProFeature?
    let action: () -> Void

    @Environment(\.theme) private var theme
    @Environment(ProStore.self) private var store
    @Environment(\.presentPro) private var presentPro

    private var locked: Bool { pro != nil && !store.isUnlocked }

    var body: some View {
        Button {
            if let pro, locked { presentPro(.paywall(.locked(pro))) } else { action() }
        } label: {
            KeyLabel(symbol: symbol, glyph: glyph, title: title, symbolSize: 20)
                .opacity(locked ? 0.4 : 1)
                .frame(maxWidth: .infinity, minHeight: 80)
                .overlay(alignment: .topTrailing) {
                    if pro != nil && !store.access.isPaidOrGifted {
                        ProPill().padding(9)
                    }
                }
        }
        .buttonStyle(TapStyle(radius: KeyMetrics.keyRadius, outlined: false))
    }
}

/// An icon, a title, and the stepper buttons on the right.
private struct StepRow<Buttons: View>: View {
    let symbol: String
    let title: String
    @ViewBuilder var buttons: Buttons

    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .frame(width: 24)
            Text(title)
            Spacer(minLength: 8)
            HStack(spacing: 8) { buttons }
        }
        .font(.body)
        .foregroundStyle(theme.foreground)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(minHeight: 64)
    }
}

/// − / + : fires on touch-down and repeats while held.
private struct StepButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        Button {
            if UIAccessibility.isVoiceOverRunning { action() }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(theme.foreground)
                .frame(width: 52, height: 44)
        }
        .buttonStyle(PressFireStyle(radius: Radius.chip + 2, prominent: true, repeats: true, fire: action))
        .accessibilityLabel(label)
    }
}

private struct ResetButton: View {
    let label: String
    let action: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.counterclockwise")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.foreground)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(TapStyle(radius: Radius.chip + 2, prominent: true))
        .accessibilityLabel(label)
    }
}

/// The sleep-timer picker. Shows a live countdown; `showsWhenIdle` decides whether it is visible
/// while no timer is running (in the sheet) or only while one is (the chip in the top bar).
struct SleepTimerMenu<Label: View>: View {
    let client: RemoteClient
    var showsWhenIdle = false
    @ViewBuilder let label: (Int?) -> Label

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = client.sleepTimerRemaining(at: context.date)
            if remaining != nil || showsWhenIdle {
                Menu {
                    ForEach(Tuning.sleepTimerMinutes, id: \.self) { minutes in
                        Button("Sleep in \(minutes) minutes") { client.setSleepTimer(minutes: minutes) }
                    }
                    if remaining != nil {
                        Divider()
                        Button("Cancel timer", role: .destructive) { client.cancelSleepTimer() }
                    }
                } label: {
                    label(remaining)
                }
                .accessibilityLabel("Sleep timer")
            }
        }
    }
}

/// Test builds only: opens the debug panel.
private struct DebugRow: View {
    @Environment(\.theme) private var theme
    @Environment(\.presentPro) private var presentPro

    var body: some View {
        Button {
            presentPro(.debug)
        } label: {
            Label("Debug: Pro states", systemImage: "ladybug")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(theme.secondary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(IconButtonStyle())
    }
}

/// One line of the gesture cheat sheet: what it does on the left, how to do it on the right.
private struct GestureRow: View {
    let symbol: String
    let title: String
    let hint: String
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .frame(width: 24)
            Text(title)
            Spacer(minLength: 8)
            Text(hint)
                .font(.subheadline)
                .foregroundStyle(theme.secondary)
        }
        .font(.body)
        .foregroundStyle(theme.foreground)
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }
}
