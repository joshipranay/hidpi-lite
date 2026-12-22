/// What the user picks from the menu. Every non-native preset is HiDPI (sharp).
/// Sizes scale with each monitor's native resolution, so the same three options
/// make sense on any panel. On a 2560×1440 panel they are exactly
/// 1920×1080, 2048×1152 and 2240×1260.
enum Preset: String, CaseIterable, Codable {
    case large  = "large"    // 75% of native: biggest text
    case medium = "medium"   // 80%
    case small  = "small"    // 87.5%: closest to native size
    case native = "native"

    /// Name shown in the menu.
    var title: String {
        switch self {
        case .large: return "Larger"
        case .medium: return "Medium"
        case .small: return "Smaller"
        case .native: return "Native"
        }
    }

    var fraction: Double? {
        switch self {
        case .large: return 0.75
        case .medium: return 0.80
        case .small: return 0.875
        case .native: return nil
        }
    }

    /// "Looks like" size in points for a panel; the virtual screen renders at 2x this.
    func points(nativeWidth: Int, nativeHeight: Int) -> (w: Int, h: Int)? {
        guard let f = fraction else { return nil }
        func even(_ v: Double) -> Int { Int((v / 2).rounded()) * 2 }
        return (even(Double(nativeWidth) * f), even(Double(nativeHeight) * f))
    }
    func points(for t: PhysicalDisplay) -> (w: Int, h: Int)? {
        points(nativeWidth: t.nativeWidth, nativeHeight: t.nativeHeight)
    }

    /// Reads saved values, including the fixed sizes used by versions before 0.4.0.
    init?(stored: String) {
        switch stored {
        case "1920x1080": self = .large
        case "2048x1152": self = .medium
        case "2240x1260": self = .small
        default: self.init(rawValue: stored)
        }
    }

    /// Widest Retina backing store Apple's M4/M5 external pipeline accepts (smcleod.net, 2026).
    static let maxBackingWidth = 6720
    func isAvailable(for t: PhysicalDisplay) -> Bool {
        guard let pt = points(for: t) else { return true }
        return pt.w * 2 <= Preset.maxBackingWidth
    }

    static let `default`: Preset = .large
}
