import AppIntents
import RemoteKit
import SwiftUI
import WidgetKit

// Home Screen and Lock Screen widgets. Every button runs one of the Shortcuts actions in
// RemoteShared/MacIntents.swift, which reaches the Mac without opening the app. A widget can't
// know what the Mac is doing, so they hold one-tap keys, not live readouts. Tapping outside the
// keys opens the remote (`couchremote://remote`).

// MARK: Looks

/// The remote's shell, keys and glass, for a widget. Follows the system's light and dark look.
private struct WidgetPalette {
    let dark: Bool

    var shell: Color { dark ? Color(hex: 0x161617) : Color(hex: 0xECECEA) }
    /// The key's face, top to bottom, and its light top edge (Theme.keyTop / keyBottom / keyHighlight).
    var keyTop: Color { dark ? Color(hex: 0x29292B) : Color(hex: 0xF4F4F1) }
    var keyBottom: Color { dark ? Color(hex: 0x1F1F21) : Color(hex: 0xE2E2DE) }
    var keyHighlight: Color { dark ? Color.white.opacity(0.05) : Color.white.opacity(0.9) }
    /// The frame the keys sit in (Theme.line, as KeyCluster uses it).
    var tray: Color { dark ? Color(hex: 0x0B0B0C) : Color(hex: 0xC6C6C1).opacity(0.55) }
    var key: Color { keyTop }
    var glyph: Color { dark ? Color(hex: 0xEDEDEA) : Color(hex: 0x1A1A1A) }
    var dim: Color { dark ? Color(hex: 0x86868A) : Color(hex: 0x7A7A76) }
    var accent: Color { Color(hex: 0xE23B2E) }
    var glass: Color { dark ? Color(hex: 0x0C0C0D) : Color(hex: 0x1B1B1D) }
    var glassText: Color { Color(hex: 0xE9E9E5) }
}

private extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

enum WidgetLinks {
    static func remote(_ macID: UUID?) -> URL {
        var components = URLComponents()
        components.scheme = "couchremote"
        components.host = "remote"
        if let macID { components.queryItems = [URLQueryItem(name: "mac", value: macID.uuidString)] }
        return components.url!
    }

    static let pro = URL(string: "couchremote://pro")!
}

/// The Mac a widget means: the one picked in its settings, else the one used last.
private func resolvedMac(_ entity: MacEntity?) -> PairedMac? {
    let macs = SharedPairings.pairedMacs()
    return entity.flatMap { picked in macs.first { $0.macID == picked.id } } ?? SharedPairings.defaultMac()
}

/// The entry now and, during the trial, one more at its end, so the widget locks itself on time.
/// The app reloads every widget whenever Pro changes (bought, restored, trial started).
private func proTimeline<Entry: TimelineEntry>(_ make: (Date, Bool) -> Entry) -> Timeline<Entry> {
    let now = Date.now
    let until = SharedPairings.proUntil()
    let isPro = until > now
    var entries = [make(now, isPro)]
    if isPro, until < now.addingTimeInterval(60 * 60 * 24 * 365) { entries.append(make(until, false)) }
    return Timeline(entries: entries, policy: .never)
}

/// The gold button a widget wears once the trial is over. The whole widget opens the paywall.
private struct GetProButton: View {
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "lock.fill")
                .font(.system(size: 10, weight: .bold))
            Text("GET PRO")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .tracking(0.8)
        }
        .foregroundStyle(Color(red: 0.16, green: 0.10, blue: 0.02))
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(
            Capsule().fill(LinearGradient(colors: [Color(red: 1.0, green: 0.80, blue: 0.42), Color(red: 1.0, green: 0.58, blue: 0.30)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .shadow(color: .black.opacity(0.2), radius: 5, y: 2)
        .widgetAccentable()
        .accessibilityLabel("Get Pro to use this widget")
    }
}

/// "WORK LAPTOP" on a strip of the remote's dark glass, with a small light when a Mac is paired.
private struct GlassLabel: View {
    let name: String?
    let palette: WidgetPalette
    var trailing: String? = nil

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(name == nil ? palette.dim : palette.accent)
                .frame(width: 5, height: 5)
                .widgetAccentable()
            Text((name ?? "No Mac paired").uppercased())
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .tracking(0.8)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            if let trailing {
                Text(trailing)
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(palette.dim)
            }
        }
        .foregroundStyle(palette.glassText)
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(renderingMode == .fullColor ? palette.glass : Color.white.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

/// The widget's key sizes: the app's (KeyMetrics), a step smaller to suit a widget.
private enum WidgetKeyMetrics {
    static let gap: CGFloat = 3
    static let keyRadius: CGFloat = 12
    /// Concentric with the keys inside it.
    static let trayRadius: CGFloat = keyRadius + gap
}

/// A key cap as on the remote (KeyFace): a face a touch lighter at the top, with a thin highlight
/// along its top edge. In tinted and clear Home Screens, a plain translucent face instead.
private struct WidgetKeyFace: View {
    let palette: WidgetPalette

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: WidgetKeyMetrics.keyRadius, style: .continuous)
        if renderingMode == .fullColor {
            shape
                .fill(LinearGradient(colors: [palette.keyTop, palette.keyBottom], startPoint: .top, endPoint: .bottom))
                .overlay(
                    shape.strokeBorder(LinearGradient(colors: [palette.keyHighlight, .clear], startPoint: .top, endPoint: .center),
                                       lineWidth: 1)
                )
        } else {
            shape.fill(Color.white.opacity(0.14))
        }
    }
}

/// The darker frame a group of keys sits in, one gap outside them (KeyCluster).
private struct WidgetKeyTray<Content: View>: View {
    let palette: WidgetPalette
    @ViewBuilder var content: Content

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        content
            .padding(WidgetKeyMetrics.gap)
            .background(renderingMode == .fullColor ? palette.tray : Color.white.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: WidgetKeyMetrics.trayRadius, style: .continuous))
    }
}

/// The red play triangle and the pause bars, as on the remote's play key.
private struct WidgetPlayPauseIcon: View {
    let palette: WidgetPalette
    var size: CGFloat = 17

    var body: some View {
        HStack(spacing: 2.5) {
            Image(systemName: "play.fill")
                .foregroundStyle(palette.accent)
                .widgetAccentable()
            Image(systemName: "pause.fill")
                .foregroundStyle(palette.glyph)
        }
        .font(.system(size: size, weight: .semibold))
    }
}

/// One key: runs `command` on the Mac.
private struct CommandKey: View {
    let command: MacCommand
    let mac: MacEntity?
    let palette: WidgetPalette
    let widget: String
    /// After the trial without Pro: drawn dimmed, and does nothing.
    var locked = false

    var body: some View {
        if locked {
            face.opacity(0.4).accessibilityHidden(true)
        } else {
            Button(intent: WidgetMacCommandIntent(command: command, mac: mac, widget: widget)) { face }
                .buttonStyle(.plain)
                .accessibilityLabel(command.title)
        }
    }

    private var face: some View {
            Group {
                if command == .playPause {
                    WidgetPlayPauseIcon(palette: palette)
                } else {
                    Image(systemName: Self.glyph(command))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(palette.glyph)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(WidgetKeyFace(palette: palette))
    }

    /// The remote's own glyphs.
    static func glyph(_ command: MacCommand) -> String {
        switch command {
        case .playPause: "playpause.fill"
        case .nextTrack: "forward.end.fill"
        case .previousTrack: "backward.end.fill"
        case .volumeUp: "speaker.wave.3.fill"
        case .volumeDown: "speaker.wave.1.fill"
        case .mute: "speaker.slash.fill"
        case .sleep: "moon.zzz.fill"
        case .lockScreen: "lock.fill"
        case .displayOff: "display"
        }
    }
}

// MARK: Remote (small, medium, Lock Screen rectangle)

struct RemoteWidgetConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Mac Remote" }
    static var description: IntentDescription { "Play, pause and change the volume on your computer." }

    @Parameter(title: "Mac", description: "Leave empty for the one used last.") var mac: MacEntity?
    @Parameter(title: "Extra Key", description: "The last key on the medium widget.", default: .sleep) var extraKey: MacCommand

    init() {}
}

struct RemoteEntry: TimelineEntry {
    let date: Date
    let mac: MacEntity?
    let macName: String?
    let macID: UUID?
    let extraKey: MacCommand
    var isPro = true
}

struct RemoteProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> RemoteEntry {
        RemoteEntry(date: .now, mac: nil, macName: "Living Room Mac", macID: nil, extraKey: .sleep)
    }

    func snapshot(for configuration: RemoteWidgetConfiguration, in context: Context) async -> RemoteEntry {
        // The gallery shows what the widget does, not the lock.
        entry(configuration, at: .now, isPro: context.isPreview || SharedPairings.proUntil() > .now)
    }

    func timeline(for configuration: RemoteWidgetConfiguration, in context: Context) async -> Timeline<RemoteEntry> {
        // Nothing else changes on its own: the app reloads widgets when Macs are paired or renamed.
        proTimeline { date, isPro in entry(configuration, at: date, isPro: isPro) }
    }

    private func entry(_ configuration: RemoteWidgetConfiguration, at date: Date, isPro: Bool) -> RemoteEntry {
        let mac = resolvedMac(configuration.mac)
        return RemoteEntry(date: date, mac: configuration.mac, macName: mac?.displayName, macID: mac?.macID,
                           extraKey: configuration.extraKey, isPro: isPro)
    }
}

struct RemoteWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.adityakolte.couchremote.ios.remote", intent: RemoteWidgetConfiguration.self, provider: RemoteProvider()) { entry in
            RemoteWidgetView(entry: entry)
        }
        .configurationDisplayName("Mac Remote")
        .description("Play, pause, skip and change the volume on your Mac, without opening the app.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct RemoteWidgetView: View {
    let entry: RemoteEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme

    private var palette: WidgetPalette { WidgetPalette(dark: colorScheme == .dark) }

    var body: some View {
        Group {
            switch family {
            case .accessoryRectangular: lockScreen
            case .systemMedium: medium
            default: small
            }
        }
        .widgetURL(entry.isPro ? WidgetLinks.remote(entry.macID) : WidgetLinks.pro)
        .containerBackground(for: .widget) {
            family == .accessoryRectangular ? Color.clear : palette.shell
        }
    }

    private func key(_ command: MacCommand) -> CommandKey {
        CommandKey(command: command, mac: entry.mac, palette: palette, widget: family == .systemMedium ? "remote_medium" : "remote_small", locked: !entry.isPro)
    }

    /// Mac name, then the wide play key over volume down and up, in one tray.
    private var small: some View {
        let gap = WidgetKeyMetrics.gap
        return VStack(spacing: 6) {
            GlassLabel(name: entry.macName, palette: palette)
            WidgetKeyTray(palette: palette) {
                VStack(spacing: gap) {
                    HStack(spacing: gap) {
                        key(.playPause)
                        key(.nextTrack)
                            .frame(maxWidth: 40)
                    }
                    HStack(spacing: gap) {
                        key(.volumeDown)
                        key(.volumeUp)
                    }
                }
            }
            .overlay { if !entry.isPro { GetProButton() } }
        }
    }

    /// The remote's media page: back, a wide play key, forward / mute, volume and the extra key.
    private var medium: some View {
        let gap = WidgetKeyMetrics.gap
        return VStack(spacing: 6) {
            GlassLabel(name: entry.macName, palette: palette, trailing: entry.isPro ? "OPEN REMOTE ›" : nil)
            WidgetKeyTray(palette: palette) {
                Grid(horizontalSpacing: gap, verticalSpacing: gap) {
                    GridRow {
                        key(.previousTrack)
                        key(.playPause).gridCellColumns(2)
                        key(.nextTrack)
                    }
                    GridRow {
                        key(.mute)
                        key(.volumeDown)
                        key(.volumeUp)
                        key(entry.extraKey)
                    }
                }
            }
            .overlay { if !entry.isPro { GetProButton() } }
        }
    }

    /// The Mac's name over back, play/pause and forward.
    private var lockScreen: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.macName ?? "No Mac paired")
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .widgetAccentable()
            if !entry.isPro {
                Label("Get Pro to use", systemImage: "lock.fill")
                    .font(.system(size: 13, weight: .medium))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
            HStack(spacing: 4) {
                ForEach([MacCommand.previousTrack, .playPause, .nextTrack], id: \.self) { command in
                    Button(intent: WidgetMacCommandIntent(command: command, mac: entry.mac, widget: "remote_lock_screen")) {
                        Image(systemName: CommandKey.glyph(command))
                            .font(.system(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(command.title)
                }
            }
            }
        }
    }
}

// MARK: One key (Lock Screen circle)

struct MacKeyWidgetConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Mac Key" }
    static var description: IntentDescription { "One key for your computer." }

    @Parameter(title: "Key", default: .playPause) var command: MacCommand
    @Parameter(title: "Mac", description: "Leave empty for the one used last.") var mac: MacEntity?

    init() {}
}

struct MacKeyEntry: TimelineEntry {
    let date: Date
    let command: MacCommand
    let mac: MacEntity?
    var isPro = true
}

struct MacKeyProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> MacKeyEntry { MacKeyEntry(date: .now, command: .playPause, mac: nil) }

    func snapshot(for configuration: MacKeyWidgetConfiguration, in context: Context) async -> MacKeyEntry {
        MacKeyEntry(date: .now, command: configuration.command, mac: configuration.mac,
                    isPro: context.isPreview || SharedPairings.proUntil() > .now)
    }

    func timeline(for configuration: MacKeyWidgetConfiguration, in context: Context) async -> Timeline<MacKeyEntry> {
        proTimeline { date, isPro in MacKeyEntry(date: date, command: configuration.command, mac: configuration.mac, isPro: isPro) }
    }
}

struct MacKeyWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.adityakolte.couchremote.ios.mac-key", intent: MacKeyWidgetConfiguration.self, provider: MacKeyProvider()) { entry in
            Group {
                if entry.isPro {
                    Button(intent: WidgetMacCommandIntent(command: entry.command, mac: entry.mac, widget: "key")) {
                        ZStack {
                            AccessoryWidgetBackground()
                            Image(systemName: CommandKey.glyph(entry.command))
                                .font(.system(size: 20, weight: .semibold))
                                .widgetAccentable()
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(entry.command.title)
                } else {
                    // After the trial: a lock that opens the paywall.
                    ZStack {
                        AccessoryWidgetBackground()
                        VStack(spacing: 1) {
                            Image(systemName: "lock.fill").font(.system(size: 14, weight: .semibold))
                            Text("PRO").font(.system(size: 9, weight: .bold, design: .monospaced))
                        }
                        .widgetAccentable()
                    }
                    .widgetURL(WidgetLinks.pro)
                    .accessibilityLabel("Get Pro to use this key")
                }
            }
            .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Mac Key")
        .description("Play or pause, change the volume, or sleep or lock your Mac from the Lock Screen.")
        .supportedFamilies([.accessoryCircular])
    }
}

// MARK: Mac Apps (Pro)

struct MacAppsWidgetConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Mac Apps" }
    static var description: IntentDescription { "Four apps to bring to the front on your computer." }

    @Parameter(title: "First App") var app1: MacAppEntity?
    @Parameter(title: "Second App") var app2: MacAppEntity?
    @Parameter(title: "Third App") var app3: MacAppEntity?
    @Parameter(title: "Fourth App") var app4: MacAppEntity?
    @Parameter(title: "Mac", description: "Leave empty for the one used last.") var mac: MacEntity?

    init() {}

    var apps: [MacAppEntity?] { [app1, app2, app3, app4] }
}

struct MacAppsEntry: TimelineEntry {
    struct Slot {
        let app: MacAppEntity?
        let icon: UIImage?
    }

    let date: Date
    let slots: [Slot]
    let mac: MacEntity?
    let macName: String?
    let macID: UUID?
    let isPro: Bool
}

struct MacAppsProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> MacAppsEntry {
        MacAppsEntry(date: .now, slots: Array(repeating: .init(app: nil, icon: nil), count: 4), mac: nil,
                     macName: "Living Room Mac", macID: nil, isPro: true)
    }

    func snapshot(for configuration: MacAppsWidgetConfiguration, in context: Context) async -> MacAppsEntry {
        await entry(configuration, at: .now, fetchMissing: !context.isPreview)
    }

    func timeline(for configuration: MacAppsWidgetConfiguration, in context: Context) async -> Timeline<MacAppsEntry> {
        let now = Date.now
        let entry = await entry(configuration, at: now, fetchMissing: true)
        // During the trial, lock the widget when it ends; the app reloads it if anything changes.
        let until = SharedPairings.proUntil()
        if entry.isPro, until < .now.addingTimeInterval(60 * 60 * 24 * 365) {
            let locked = await self.entry(configuration, at: until, fetchMissing: false)
            return Timeline(entries: [entry, locked], policy: .never)
        }
        return Timeline(entries: [entry], policy: .never)
    }

    private func entry(_ configuration: MacAppsWidgetConfiguration, at date: Date, fetchMissing: Bool) async -> MacAppsEntry {
        let mac = resolvedMac(configuration.mac)
        let ids = configuration.apps.compactMap { $0?.id }.filter { !$0.isEmpty }
        var icons = Dictionary(uniqueKeysWithValues: ids.compactMap { id in IconCache.load(id).map { (id, $0) } })
        let missing = ids.filter { icons[$0] == nil }
        if fetchMissing, !missing.isEmpty, let fetched = try? await MacLink.icons(missing, on: mac?.macID) {
            for (id, png) in fetched {
                IconCache.save(png, id)
                icons[id] = UIImage(data: png, scale: 3)
            }
        }
        return MacAppsEntry(
            date: date,
            slots: configuration.apps.map { app in .init(app: app, icon: app.flatMap { icons[$0.id] }) },
            mac: configuration.mac,
            macName: mac?.displayName,
            macID: mac?.macID,
            isPro: SharedPairings.proUntil() > date
        )
    }
}

/// App icons from the Mac, kept in the extension's caches (the system may clear them; they're
/// fetched again).
private enum IconCache {
    private static let folder: URL? = {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let folder = caches.appendingPathComponent("WidgetAppIcons", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }()

    private static func file(_ bundleID: String) -> URL? {
        let safe = bundleID.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || $0 == "." || $0 == "-" ? String($0) : "_" }.joined()
        return folder?.appendingPathComponent(safe).appendingPathExtension("png")
    }

    static func load(_ bundleID: String) -> UIImage? {
        file(bundleID).flatMap { try? Data(contentsOf: $0) }.flatMap { UIImage(data: $0, scale: 3) }
    }

    static func save(_ png: Data, _ bundleID: String) {
        guard let url = file(bundleID) else { return }
        try? png.write(to: url, options: .atomic)
    }
}

struct MacAppsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.adityakolte.couchremote.ios.mac-apps", intent: MacAppsWidgetConfiguration.self, provider: MacAppsProvider()) { entry in
            MacAppsWidgetView(entry: entry)
        }
        .configurationDisplayName("Mac Apps")
        .description("Four apps to bring to the front on your Mac with one tap. Part of Pro.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct MacAppsWidgetView: View {
    let entry: MacAppsEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme

    private var palette: WidgetPalette { WidgetPalette(dark: colorScheme == .dark) }

    var body: some View {
        VStack(spacing: family == .systemMedium ? 8 : 6) {
            GlassLabel(name: entry.macName, palette: palette)
            WidgetKeyTray(palette: palette) {
                let gap = WidgetKeyMetrics.gap
                if family == .systemMedium {
                    HStack(spacing: gap) {
                        ForEach(0..<4, id: \.self) { tile(entry.slots[$0], named: true) }
                    }
                } else {
                    Grid(horizontalSpacing: gap, verticalSpacing: gap) {
                        GridRow { tile(entry.slots[0]); tile(entry.slots[1]) }
                        GridRow { tile(entry.slots[2]); tile(entry.slots[3]) }
                    }
                }
            }
            .overlay { if !entry.isPro { GetProButton() } }
        }
        .widgetURL(entry.isPro ? WidgetLinks.remote(entry.macID) : WidgetLinks.pro)
        .containerBackground(for: .widget) { palette.shell }
    }

    @ViewBuilder
    private func tile(_ slot: MacAppsEntry.Slot, named: Bool = false) -> some View {
        if let app = slot.app, !app.id.isEmpty, entry.isPro {
            Button(intent: WidgetOpenAppIntent(app: app, mac: entry.mac)) {
                face(slot, named: named)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(app.name) on the Mac")
        } else {
            face(slot, named: named)
                .opacity(entry.isPro ? 1 : 0.4)
        }
    }

    private func face(_ slot: MacAppsEntry.Slot, named: Bool) -> some View {
        VStack(spacing: 5) {
            Group {
                if let icon = slot.icon {
                    Image(uiImage: icon)
                        .resizable()
                        .widgetAccentedRenderingMode(.desaturated)
                        .aspectRatio(contentMode: .fit)
                } else if let app = slot.app {
                    // No icon yet: the app's initial on a tile.
                    Text(String(app.name.prefix(1)).uppercased())
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.glyph)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(WidgetKeyFace(palette: palette))
                } else {
                    // Empty: pick an app in Edit Widget.
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.dim)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(palette.dim.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                }
            }
            .frame(maxWidth: named ? 52 : .infinity, maxHeight: named ? 52 : .infinity)
            if named {
                Text(slot.app?.name ?? "Add App")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(slot.app == nil ? palette.dim : palette.glyph)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
