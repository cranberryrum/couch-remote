import AppIntents
import RemoteKit

// Actions for Shortcuts, Siri, Spotlight and the Control Center / Lock Screen controls. Compiled
// into the app and the widget extension; each sends through `MacLink`.

nonisolated enum MacCommand: String, AppEnum {
    case playPause, nextTrack, previousTrack, volumeUp, volumeDown, mute, sleep, lockScreen, displayOff

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Mac Command" }

    // A literal, so the App Intents metadata can be read at build time.
    static var caseDisplayRepresentations: [MacCommand: DisplayRepresentation] {
        [
            .playPause: DisplayRepresentation(title: "Play/Pause", image: .init(systemName: "playpause.fill")),
            .nextTrack: DisplayRepresentation(title: "Next Track", image: .init(systemName: "forward.fill")),
            .previousTrack: DisplayRepresentation(title: "Previous Track", image: .init(systemName: "backward.fill")),
            .volumeUp: DisplayRepresentation(title: "Volume Up", image: .init(systemName: "speaker.wave.3.fill")),
            .volumeDown: DisplayRepresentation(title: "Volume Down", image: .init(systemName: "speaker.wave.1.fill")),
            .mute: DisplayRepresentation(title: "Mute", image: .init(systemName: "speaker.slash.fill")),
            .sleep: DisplayRepresentation(title: "Sleep", image: .init(systemName: "moon.zzz.fill")),
            .lockScreen: DisplayRepresentation(title: "Lock", image: .init(systemName: "lock.fill")),
            .displayOff: DisplayRepresentation(title: "Screen Off", image: .init(systemName: "display")),
        ]
    }

    var title: String {
        switch self {
        case .playPause: "Play/Pause"
        case .nextTrack: "Next Track"
        case .previousTrack: "Previous Track"
        case .volumeUp: "Volume Up"
        case .volumeDown: "Volume Down"
        case .mute: "Mute"
        case .sleep: "Sleep"
        case .lockScreen: "Lock"
        case .displayOff: "Screen Off"
        }
    }

    var symbol: String {
        switch self {
        case .playPause: "playpause.fill"
        case .nextTrack: "forward.fill"
        case .previousTrack: "backward.fill"
        case .volumeUp: "speaker.wave.3.fill"
        case .volumeDown: "speaker.wave.1.fill"
        case .mute: "speaker.slash.fill"
        case .sleep: "moon.zzz.fill"
        case .lockScreen: "lock.fill"
        case .displayOff: "display"
        }
    }

    var message: Message {
        switch self {
        case .playPause: .media(.playPause)
        case .nextTrack: .media(.next)
        case .previousTrack: .media(.previous)
        case .volumeUp: .media(.volumeUp)
        case .volumeDown: .media(.volumeDown)
        case .mute: .media(.mute)
        case .sleep: .system(.sleep)
        case .lockScreen: .system(.lockScreen)
        case .displayOff: .system(.displayOff)
        }
    }

    /// Needs a Mac app that knows `system` (0.4.0 and later).
    var needsMacActions: Bool {
        switch self {
        case .sleep, .lockScreen, .displayOff: true
        default: false
        }
    }
}

nonisolated struct MacEntity: AppEntity {
    let id: UUID
    let name: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Mac" }
    static var defaultQuery: MacQuery { MacQuery() }
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)", image: .init(systemName: "macbook")) }

    init(_ mac: PairedMac) {
        id = mac.macID
        name = mac.displayName
    }
}

nonisolated struct MacQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [MacEntity] {
        SharedPairings.pairedMacs().filter { identifiers.contains($0.macID) }.map(MacEntity.init)
    }

    func suggestedEntities() async throws -> [MacEntity] {
        SharedPairings.pairedMacs().map(MacEntity.init)
    }

    func defaultResult() async -> MacEntity? {
        SharedPairings.defaultMac().map(MacEntity.init)
    }
}

struct RunMacCommandIntent: AppIntent {
    static var title: LocalizedStringResource { "Control Mac" }
    // App Store Connect rejects uploads whose intent descriptions contain "Mac" (error 90626), so every
    // IntentDescription and parameter description, here and in RemoteWidgets, avoids the word.
    static var description: IntentDescription {
        IntentDescription("Plays, pauses or skips what's playing on your paired computer, changes its volume, or puts it to sleep, locks it or turns its screen off.")
    }

    @Parameter(title: "Command") var command: MacCommand
    @Parameter(title: "Mac", description: "Leave empty for the one used last.") var mac: MacEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$command) on \(\.$mac)")
    }

    init() {}

    init(command: MacCommand, mac: MacEntity? = nil) {
        self.command = command
        self.mac = mac
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let target = try await MacLink.send([command.message], to: mac?.id, needsActions: command.needsMacActions)
        return .result(dialog: "\(command.title): sent to \(target.displayName).")
    }
}

struct OpenLinkOnMacIntent: AppIntent {
    static var title: LocalizedStringResource { "Open Link on Mac" }
    static var description: IntentDescription {
        IntentDescription("Opens a web link in the default browser of your paired computer.")
    }

    @Parameter(title: "Link") var url: URL
    @Parameter(title: "Mac", description: "Leave empty for the one used last.") var mac: MacEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$url) on \(\.$mac)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) else {
            throw $url.needsValueError("Only web links (http or https) can be opened on the Mac.")
        }
        guard url.absoluteString.utf8.count <= Message.maxURLBytes else { throw MacLinkError.tooLong }
        let target = try await MacLink.send([.openURL(url.absoluteString)], to: mac?.id, needsActions: true)
        return .result(dialog: "Opened on \(target.displayName).")
    }
}

struct CopyToMacIntent: AppIntent {
    static var title: LocalizedStringResource { "Copy to Mac" }
    static var description: IntentDescription {
        IntentDescription("Puts text on the clipboard of your paired computer, and can paste it there too.")
    }

    @Parameter(title: "Text") var text: String
    @Parameter(title: "Paste It", default: false) var paste: Bool
    @Parameter(title: "Mac", description: "Leave empty for the one used last.") var mac: MacEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Copy \(\.$text) to \(\.$mac)") {
            \.$paste
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard var messages = Message.clipboardMessages(for: text, transferID: .random(in: .min ... .max)) else {
            throw MacLinkError.tooLong
        }
        if paste { messages.append(.key(.v, modifiers: .command)) }
        let target = try await MacLink.send(messages, to: mac?.id, needsActions: true)
        return .result(dialog: paste ? "Pasted on \(target.displayName)." : "Copied to \(target.displayName).")
    }
}

// MARK: Apps

nonisolated struct MacAppEntity: AppEntity {
    /// The bundle ID.
    let id: String
    let name: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Mac App" }
    static var defaultQuery: MacAppQuery { MacAppQuery() }
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// Lists the apps on the Mac used last (connecting to it), for Shortcuts' and the controls' app picker.
nonisolated struct MacAppQuery: EntityStringQuery {
    private static let namesKey = "macAppNames"

    func entities(for identifiers: [String]) async throws -> [MacAppEntity] {
        let names = UserDefaults.standard.dictionary(forKey: Self.namesKey) as? [String: String] ?? [:]
        return identifiers.map { MacAppEntity(id: $0, name: names[$0] ?? $0) }
    }

    func suggestedEntities() async throws -> [MacAppEntity] {
        let apps = try await MacLink.installedApps(on: nil)
        // Remember the names, so a saved shortcut shows "Music", not "com.apple.Music".
        var names = UserDefaults.standard.dictionary(forKey: Self.namesKey) as? [String: String] ?? [:]
        for app in apps { names[app.bundleID] = app.name }
        UserDefaults.standard.set(names, forKey: Self.namesKey)
        return apps.map { MacAppEntity(id: $0.bundleID, name: $0.name) }
    }

    func entities(matching string: String) async throws -> [MacAppEntity] {
        try await suggestedEntities().filter { $0.name.localizedStandardContains(string) }
    }
}

struct OpenAppOnMacIntent: AppIntent {
    static var title: LocalizedStringResource { "Open App on Mac" }
    static var description: IntentDescription {
        IntentDescription("Brings an app to the front on your paired computer, opening it if it isn't running.")
    }

    @Parameter(title: "App") var app: MacAppEntity
    @Parameter(title: "Mac", description: "Leave empty for the one used last.") var mac: MacEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$app) on \(\.$mac)")
    }

    init() {}

    init(app: MacAppEntity, mac: MacEntity? = nil) {
        self.app = app
        self.mac = mac
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard !app.id.isEmpty else { throw $app.needsValueError("Which app?") }
        let target = try await MacLink.send([.appAction(.open, bundleID: app.id)], to: mac?.id, needsActions: true)
        return .result(dialog: "Opened \(app.name) on \(target.displayName).")
    }
}

struct QuitAppOnMacIntent: AppIntent {
    static var title: LocalizedStringResource { "Quit App on Mac" }
    static var description: IntentDescription {
        IntentDescription("Asks an app on your paired computer to quit, as ⌘Q would: it can still ask to save.")
    }

    @Parameter(title: "App") var app: MacAppEntity
    @Parameter(title: "Mac", description: "Leave empty for the one used last.") var mac: MacEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Quit \(\.$app) on \(\.$mac)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let target = try await MacLink.send([.appAction(.quit, bundleID: app.id)], to: mac?.id, needsActions: true)
        return .result(dialog: "Asked \(app.name) to quit on \(target.displayName).")
    }
}

// MARK: Control Center (Pro)

/// What a locked control says when tapped. Control Center can't open the paywall from a button
/// that sometimes runs in the background, so it points the way instead.
private nonisolated var controlNeedsPro: IntentDialog { "Controls are part of Couch Remote Pro. Open Couch Remote to get Pro." }

/// The Control Center button for a command: runs it with Pro, otherwise says Pro is needed.
/// Not offered in Shortcuts, which has "Control Mac".
struct ControlMacCommandIntent: AppIntent {
    static var title: LocalizedStringResource { "Control Mac (Control Center)" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Command") var command: MacCommand
    @Parameter(title: "Mac") var mac: MacEntity?

    init() {}

    init(command: MacCommand, mac: MacEntity?) {
        self.command = command
        self.mac = mac
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard SharedPairings.proUntil() > .now else { return .result(dialog: controlNeedsPro) }
        let target = try await MacLink.send([command.message], to: mac?.id, needsActions: command.needsMacActions)
        return .result(dialog: "\(command.title): sent to \(target.displayName).")
    }
}

/// The Control Center button for an app: brings it to the front with Pro.
struct ControlOpenAppIntent: AppIntent {
    static var title: LocalizedStringResource { "Open App on Mac (Control Center)" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "App") var app: MacAppEntity?
    @Parameter(title: "Mac") var mac: MacEntity?

    init() {}

    init(app: MacAppEntity?, mac: MacEntity?) {
        self.app = app
        self.mac = mac
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard SharedPairings.proUntil() > .now else { return .result(dialog: controlNeedsPro) }
        guard let app, !app.id.isEmpty else { throw $app.needsValueError("Which app?") }
        let target = try await MacLink.send([.appAction(.open, bundleID: app.id)], to: mac?.id, needsActions: true)
        return .result(dialog: "Opened \(app.name) on \(target.displayName).")
    }
}
