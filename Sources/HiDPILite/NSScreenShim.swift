import AppKit

/// Small helper to read human-readable display names from AppKit.
enum NSScreenShim {
    struct Info { let id: CGDirectDisplayID; let name: String }
    static var screens: [Info] {
        NSScreen.screens.compactMap { s in
            guard let n = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            else { return nil }
            return Info(id: CGDirectDisplayID(n.uint32Value), name: s.localizedName)
        }
    }
}
