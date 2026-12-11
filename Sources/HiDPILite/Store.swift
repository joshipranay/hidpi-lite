import Foundation

/// Remembers choices per monitor (keyed by vendor-model-serial) in the app's own
/// preferences domain (local.hidpilite). Removed by the uninstall script.
enum Store {
    private static let d = UserDefaults.standard

    static func preset(_ key: String) -> Preset? {
        d.string(forKey: "preset.\(key)").flatMap(Preset.init(stored:))
    }
    static func setPreset(_ p: Preset, _ key: String) { d.set(p.rawValue, forKey: "preset.\(key)") }

    static func refresh(_ key: String) -> Double? {
        let v = d.double(forKey: "refresh.\(key)"); return v > 0 ? v : nil
    }
    static func setRefresh(_ hz: Double, _ key: String) { d.set(hz, forKey: "refresh.\(key)") }

    static func arrangement(_ key: String) -> Arrangement? {
        guard let data = d.data(forKey: "arrangement.\(key)") else { return nil }
        return try? JSONDecoder().decode(Arrangement.self, from: data)
    }
    static func setArrangement(_ a: Arrangement, _ key: String) {
        d.set(try? JSONEncoder().encode(a), forKey: "arrangement.\(key)")
    }
}
