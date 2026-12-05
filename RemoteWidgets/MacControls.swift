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

/// What a control shows: its settings, and whether Pro is on (checked each time it's shown).
struct ProControlValue<Configuration: Sendable>: Sendable {
    let configuration: Configuration
    let isPro: Bool
}

struct MacCommandControlProvider: AppIntentControlValueProvider {
    func previewValue(configuration: MacControlConfiguration) -> ProControlValue<MacControlConfiguration> {
        ProControlValue(configuration: configuration, isPro: true)
    }

    func currentValue(configuration: MacControlConfiguration) async throws -> ProControlValue<MacControlConfiguration> {
        ProControlValue(configuration: configuration, isPro: SharedPairings.proUntil() > .now)
    }
}

/// One button for Control Center, the Lock Screen or the Action button: play/pause, volume, sleep,
/// lock… on a paired Mac, without opening the app. Part of Pro.
struct MacCommandControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "com.adityakolte.couchremote.ios.mac-command", provider: MacCommandControlProvider()) { value in
            // After the trial without Pro it reads "Get Pro"; the action checks Pro itself.
            ControlWidgetButton(action: ControlMacCommandIntent(command: value.configuration.command, mac: value.configuration.mac)) {
                Label(value.isPro ? value.configuration.command.title : "Get Pro",
                      systemImage: value.isPro ? value.configuration.command.symbol : "lock.fill")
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

struct MacAppControlProvider: AppIntentControlValueProvider {
    func previewValue(configuration: MacAppControlConfiguration) -> ProControlValue<MacAppControlConfiguration> {
        ProControlValue(configuration: configuration, isPro: true)
    }

    func currentValue(configuration: MacAppControlConfiguration) async throws -> ProControlValue<MacAppControlConfiguration> {
        ProControlValue(configuration: configuration, isPro: SharedPairings.proUntil() > .now)
    }
}

/// Brings one app to the front on the Mac (Music, a browser, a video player…). Part of Pro.
struct MacAppControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "com.adityakolte.couchremote.ios.mac-app", provider: MacAppControlProvider()) { value in
            // Unconfigured: asks for an app when used. After the trial without Pro: "Get Pro".
            ControlWidgetButton(action: ControlOpenAppIntent(app: value.configuration.app, mac: value.configuration.mac)) {
                Label(value.isPro ? value.configuration.app?.name ?? "Choose an App" : "Get Pro",
                      systemImage: value.isPro ? "macwindow" : "lock.fill")
            }
        }
        .displayName("Mac App")
        .description("Bring an app to the front on your Mac.")
        .promptsForUserConfiguration()
    }
}
