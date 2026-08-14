import AppKit
import Foundation

public enum PermissionSettingsLink {
    @discardableResult
    public static func openNotifications() -> Bool {
        openNotifications(
            open: { NSWorkspace.shared.open($0) },
            openSystemSettings: openSystemSettings
        )
    }

    @discardableResult
    static func openNotifications(
        open: (URL) -> Bool,
        openSystemSettings: () -> Bool
    ) -> Bool {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") else { return false }
        return open(url) || openSystemSettings()
    }

    /// Opens Privacy & Security, the stable System Settings pane applicable to
    /// Automation. It intentionally does not claim to select an undocumented
    /// per-application Automation row.
    @discardableResult
    public static func openPrivacyAndSecurity() -> Bool {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security") else { return false }
        return NSWorkspace.shared.open(url)
    }

    /// Opens System Settings as a truthful fallback for sources without a stable pane URL.
    @discardableResult
    public static func openSystemSettings() -> Bool {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/System Settings.app"))
    }
}
