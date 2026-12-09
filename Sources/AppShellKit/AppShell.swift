import Foundation

/// What the rest of the kit needs to know about this run of the app.
public enum AppShell {
    /// True when `APP_STORE` is set: a self-test, snapshots or a test copy. The kit then never changes a real
    /// setting, never relaunches the app, and never starts Sparkle. Same rule as AppTestKit's `TestRun.isTestRun`.
    public static func isTestRun(env: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        !(env["APP_STORE"] ?? "").isEmpty
    }

    /// True when `APP_SNAPSHOT` names a folder: a snapshot run. An empty value is no snapshot run, as in AppTestKit's
    /// `SnapshotRequest`.
    public static func isSnapshotRun(env: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        !(env["APP_SNAPSHOT"] ?? "").isEmpty
    }

    /// The app's version from its Info.plist ("1.4.2"), or "?" when there is none (a test run of the package).
    public static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }
}
