import AppIntents

/// Ready-made shortcuts: they show in Spotlight and the Shortcuts app, and Siri knows their phrases,
/// without anyone building a shortcut first.
nonisolated struct CouchRemoteShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RunMacCommandIntent(),
            phrases: [
                "\(\.$command) my Mac with \(.applicationName)",
                "Control my Mac with \(.applicationName)",
            ],
            shortTitle: "Control Mac",
            systemImageName: "macbook"
        )
        AppShortcut(
            intent: RunMacCommandIntent(command: .playPause),
            phrases: ["Play or pause my Mac with \(.applicationName)"],
            shortTitle: "Play/Pause Mac",
            systemImageName: "playpause.fill"
        )
        AppShortcut(
            intent: RunMacCommandIntent(command: .sleep),
            phrases: ["Put my Mac to sleep with \(.applicationName)"],
            shortTitle: "Sleep Mac",
            systemImageName: "moon.zzz.fill"
        )
        AppShortcut(
            intent: RunMacCommandIntent(command: .lockScreen),
            phrases: ["Lock my Mac with \(.applicationName)"],
            shortTitle: "Lock Mac",
            systemImageName: "lock.fill"
        )
        AppShortcut(
            intent: OpenAppOnMacIntent(),
            phrases: ["Open an app on my Mac with \(.applicationName)"],
            shortTitle: "Open App on Mac",
            systemImageName: "square.grid.2x2.fill"
        )
        AppShortcut(
            intent: CopyToMacIntent(),
            phrases: ["Copy to my Mac with \(.applicationName)"],
            shortTitle: "Copy to Mac",
            systemImageName: "doc.on.clipboard"
        )
    }
}
