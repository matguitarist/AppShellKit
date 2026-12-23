import AppShellKit
import SwiftUI

/// Settings > Updates: automatic checks, when Sparkle last looked, the app's version and Check Now. The toggle and
/// "Last checked" follow Sparkle while the window is open.
///
///     Form { UpdatesSection() }
///     Form { UpdatesSection(sourceNote: "Checks once a day on example.com.") }
public struct UpdatesSection: View {
    @State private var updater = AppUpdater.shared
    private let sourceNote: String?

    /// - Parameter sourceNote: Optional custom localized description of where updates come from. When `nil`,
    ///   uses the default `"Looks once a day for a new version on GitHub."` (and its French equivalent).
    public init(sourceNote: String? = nil) {
        self.sourceNote = sourceNote
    }

    public var body: some View {
        Section {
            Toggle(isOn: $updater.automaticallyChecks) {
                Text("Check for updates automatically", bundle: .module)
                if updater.isAvailable, let last = updater.lastCheck {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        Text(Self.noteText(isAvailable: true, lastCheck: last, sourceNote: sourceNote, now: context.date))
                    }
                } else {
                    Text(Self.noteText(isAvailable: updater.isAvailable, lastCheck: nil, sourceNote: sourceNote))
                }
            }
            .disabled(!updater.isAvailable)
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

    nonisolated static func noteText(
        isAvailable: Bool,
        lastCheck: Date?,
        sourceNote: String?,
        now: Date = .now,
        locale: Locale = .app
    ) -> String {
        guard isAvailable else {
            return String(localized: "Updates are off in this build.", bundle: .module)
        }
        guard let lastCheck else {
            return sourceNote ?? String(localized: "Looks once a day for a new version on GitHub.", bundle: .module)
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.unitsStyle = .full
        formatter.dateTimeStyle = .named
        let when = formatter.localizedString(for: lastCheck, relativeTo: now)
        if let sourceNote {
            let suffix = String(localized: "Last checked \(when).", bundle: .module)
            return "\(sourceNote) \(suffix)"
        }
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
