import Foundation

/// "Launch at login" via a per-user LaunchAgent (works for a locally built,
/// unsigned app). It only starts the app at login: no KeepAlive, so a crash can
/// never turn into a restart loop like the old force-hidpi login item did.
enum LoginItem {
    static let label = "local.hidpilite"
    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }
    static var isEnabled: Bool { FileManager.default.fileExists(atPath: plistURL.path) }

    /// First launch turns it on; after that the user's menu choice is respected.
    static func enableOnFirstRun() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: "loginConfigured") else {
            if isEnabled { set(true) }   // refresh path in case the app moved
            return
        }
        d.set(true, forKey: "loginConfigured")
        set(true)
    }

    static func set(_ on: Bool) {
        UserDefaults.standard.set(true, forKey: "loginConfigured")
        if on {
            // Launch by bundle ID, not a fixed path: survives the app moving or the
            // home folder being renamed (a fixed path broke after a rename on 2026-12-10).
            let plist: [String: Any] = [
                "Label": label,
                "ProgramArguments": ["/usr/bin/open", "-b", Bundle.main.bundleIdentifier ?? "local.hidpilite"],
                "RunAtLoad": true,
                "LimitLoadToSessionType": "Aqua",
                "ProcessType": "Interactive",
            ]
            try? FileManager.default.createDirectory(at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
                try? data.write(to: plistURL)
            }
        } else {
            try? FileManager.default.removeItem(at: plistURL)
        }
        Log.info("login item: \(on ? "enabled" : "disabled")")
    }
}
