import RemoteKit
import SwiftUI

/// Every app on the connected Mac: the running ones first, then all of them, with search. Tap one
/// to bring it to the front (opening it if needed); hold it, or swipe a running one, to hide or quit.
struct AppsSheet: View {
    let client: RemoteClient
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var notConnected = false

    private var model: MacAppsModel { client.apps }

    var body: some View {
        NavigationStack {
            List {
                let running = filtered(model.running)
                if !running.isEmpty {
                    Section {
                        ForEach(running) { row($0, running: $0) }
                    } header: {
                        header("Open")
                    }
                }
                Section {
                    if model.hasInstalled {
                        let installed = filtered(model.installed)
                        ForEach(installed) { app in
                            row(app, running: model.running.first { $0.bundleID == app.bundleID })
                        }
                        if installed.isEmpty && running.isEmpty {
                            Text("No app called “\(query)”.")
                                .foregroundStyle(theme.secondary)
                        }
                    } else {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Looking for apps…").foregroundStyle(theme.secondary)
                        }
                    }
                } header: {
                    header("All apps")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(theme.sheetBackground)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search apps")
            .autocorrectionDisabled()
            .navigationTitle(client.activeMac?.displayName ?? "Apps")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(theme.foreground)
        .alert("Not connected", isPresented: $notConnected) {} message: {
            Text("\(client.activeMac?.displayName ?? "Your Mac") isn't answering. Try again in a moment.")
        }
        .onAppear { model.watch() }
        .onDisappear { model.unwatch() }
    }

    private func filtered(_ apps: [MacApp]) -> [MacApp] {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return apps }
        return apps.filter { $0.name.localizedStandardContains(query) }
    }

    private func header(_ title: String) -> some View {
        Text(title.uppercased())
            .font(Faces.label(10.5))
            .tracking(1.2)
            .foregroundStyle(theme.secondary)
    }

    /// False, with an alert, when the Mac isn't answering.
    @discardableResult
    private func perform(_ action: AppAction, _ app: MacApp) -> Bool {
        guard client.isAnswering else {
            notConnected = true
            return false
        }
        model.perform(action, app)
        return true
    }

    /// `running` is the app's running state, if it's open.
    private func row(_ app: MacApp, running: MacApp?) -> some View {
        Button {
            Haptics.keyDown()
            if perform(.open, app) { dismiss() }
        } label: {
            HStack(spacing: 12) {
                AppIconView(image: model.icons[app.bundleID], size: 34)
                Text(app.name)
                    .foregroundStyle(theme.foreground)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if let running {
                    Text(running.isActive ? "IN FRONT" : running.isHidden ? "HIDDEN" : "OPEN")
                        .font(Faces.label(9.5))
                        .tracking(0.8)
                        .foregroundStyle(running.isActive ? theme.accent : theme.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .listRowBackground(theme.surface)
        .onAppear { model.needIcon(app.bundleID) }
        .contextMenu {
            Button("Open", systemImage: "arrow.up.forward.app") { perform(.open, app) }
            if running != nil {
                Button("Hide", systemImage: "eye.slash") { perform(.hide, app) }
                Button("Quit", systemImage: "xmark.circle", role: .destructive) { perform(.quit, app) }
            }
        }
        .swipeActions(edge: .trailing) {
            if running != nil {
                // The sheet's tint would otherwise paint Quit black.
                Button("Quit", role: .destructive) { perform(.quit, app) }
                    .tint(.red)
                Button("Hide") { perform(.hide, app) }
                    .tint(.gray)
            }
        }
        .accessibilityHint(running == nil ? "Opens it on your Mac" : "Brings it to the front on your Mac")
    }
}

/// An app's icon from the Mac, or a plain tile while it loads.
struct AppIconView: View {
    let image: UIImage?
    var size: CGFloat = 34
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
            } else {
                RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                    .fill(theme.secondary.opacity(0.18))
                    .padding(size * 0.08)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
