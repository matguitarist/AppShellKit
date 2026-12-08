import AppShellKit
import SwiftUI

/// Settings > Updates: automatic checks, when Sparkle last looked, the app's version and Check Now.
///
///     Form { UpdatesSection() }
public struct UpdatesSection: View {
    @State private var updater = AppUpdater.shared
    @State private var automatic = AppUpdater.shared.automaticallyChecks

    public init() {}

    public var body: some View {
        Section {
            Toggle(isOn: $automatic) {
                Text("Check for updates automatically", bundle: .module)
                Text(note)
            }
            .disabled(!updater.isAvailable)
            .onChange(of: automatic) { _, new in
                if updater.isAvailable { updater.automaticallyChecks = new }
            }
            LabeledContent {
                Button {
                    updater.checkForUpdates()
                } label: {
                    Text("Check Now", bundle: .module)
                }
                .disabled(!updater.isAvailable || !updater.canCheckForUpdates)
            } label: {
                Text("Version \(AppShell.version)", bundle: .module)
            }
        } header: {
            Text("Automatic Updates", bundle: .module)
        }
    }

    private var note: String {
        guard updater.isAvailable else {
            return String(localized: "Updates are off in this build.", bundle: .module)
        }
        guard let last = updater.lastCheck else {
            return String(localized: "Looks once a day for a new version on GitHub.", bundle: .module)
        }
        let when = last.formatted(.relative(presentation: .named).locale(.app))
        return String(localized: "Looks once a day for a new version on GitHub. Last checked \(when).", bundle: .module)
    }
}

/// "Check for Updates…" for the app menu:
///
///     .commands { CommandGroup(after: .appInfo) { CheckForUpdatesButton() } }
public struct CheckForUpdatesButton: View {
    @State private var updater = AppUpdater.shared

    public init() {}

    public var body: some View {
        Button {
            updater.checkForUpdates()
        } label: {
            Text("Check for Updates…", bundle: .module)
        }
        .disabled(!updater.isAvailable || !updater.canCheckForUpdates)
    }
}
