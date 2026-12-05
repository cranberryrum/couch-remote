import AppIntents
import SwiftUI
import WidgetKit

@main
struct RemoteWidgetsBundle: WidgetBundle {
    var body: some Widget {
        MacCommandControl()
        MacAppControl()
        RemoteWidget()
        MacKeyWidget()
        MacAppsWidget()
    }
}

/// What a control does, chosen when it's added to Control Center or the Lock Screen.
struct MacControlConfiguration: ControlConfigurationIntent {
    static var title: LocalizedStringResource { "Mac Control" }

    @Parameter(title: "Command", default: .playPause) var command: MacCommand
    @Parameter(title: "Mac", description: "Leave empty for the Mac used last.") var mac: MacEntity?

    init() {}
}

/// One button for Control Center, the Lock Screen or the Action button: play/pause, volume, sleep,
/// lock… on a paired Mac, without opening the app.
struct MacCommandControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "com.adityakolte.couchremote.ios.mac-command", intent: MacControlConfiguration.self) { configuration in
            ControlWidgetButton(action: RunMacCommandIntent(command: configuration.command, mac: configuration.mac)) {
                Label(configuration.command.title, systemImage: configuration.command.symbol)
            }
        }
        .displayName("Mac Control")
        .description("Play or pause, change the volume, sleep or lock your Mac.")
        .promptsForUserConfiguration()
    }
}

struct MacAppControlConfiguration: ControlConfigurationIntent {
    static var title: LocalizedStringResource { "Mac App" }

    @Parameter(title: "App") var app: MacAppEntity?
    @Parameter(title: "Mac", description: "Leave empty for the Mac used last.") var mac: MacEntity?

    init() {}
}

/// Brings one app to the front on the Mac (Music, a browser, a video player…).
struct MacAppControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "com.adityakolte.couchremote.ios.mac-app", intent: MacAppControlConfiguration.self) { configuration in
            // Unconfigured: a button that asks for an app when used (an empty ID can't be sent).
            ControlWidgetButton(action: OpenAppOnMacIntent(app: configuration.app ?? MacAppEntity(id: "", name: ""), mac: configuration.mac)) {
                Label(configuration.app?.name ?? "Choose an App", systemImage: "macwindow")
            }
        }
        .displayName("Mac App")
        .description("Bring an app to the front on your Mac.")
        .promptsForUserConfiguration()
    }
}
