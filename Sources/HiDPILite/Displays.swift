import CoreGraphics
import Foundation

/// A real (physical) external display that lacks useful HiDPI modes.
struct PhysicalDisplay: Equatable {
    let id: CGDirectDisplayID
    let vendor: UInt32
    let model: UInt32
    let serial: UInt32
    let name: String
    /// Panel's native resolution in pixels — read from its mode list, never its current mode.
    let nativeWidth: Int
    let nativeHeight: Int
    /// Highest refresh rate the panel offers at native resolution (e.g. 120).
    let nativeRefresh: Double
    let refreshRates: [Double]

    /// Stable key for remembering settings per monitor across restarts and replugs.
    var key: String { "\(vendor)-\(model)-\(serial)" }
}

enum Displays {
    /// IOKit flag marking a display's native (panel) mode.
    private static let kDisplayModeNativeFlag: UInt32 = 0x0200_0000

    static func online() -> [CGDirectDisplayID] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 32); var n: UInt32 = 0
        guard CGGetOnlineDisplayList(32, &ids, &n) == .success else { return [] }
        return Array(ids.prefix(Int(n)))
    }

    static func allModes(_ id: CGDirectDisplayID) -> [CGDisplayMode] {
        let opts = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        return (CGDisplayCopyAllDisplayModes(id, opts) as? [CGDisplayMode]) ?? []
    }

    /// Finds external displays that would benefit from HiDPI Lite.
    /// `excluding` = our own virtual display(s), which must never be treated as targets.
    static func candidates(excluding: Set<CGDirectDisplayID>) -> [PhysicalDisplay] {
        online().compactMap { id in
            guard !excluding.contains(id), !isOurs(id), CGDisplayIsBuiltin(id) == 0 else { return nil }
            let modes = allModes(id)
            guard !modes.isEmpty else { return nil }
            // Native size: the mode IOKit flags as native; otherwise the largest 1x mode.
            let oneX = modes.filter { $0.pixelWidth == $0.width }
            let native = modes.first { $0.ioFlags & kDisplayModeNativeFlag != 0 }
                ?? oneX.max { $0.pixelWidth * $0.pixelHeight < $1.pixelWidth * $1.pixelHeight }
            guard let native else { return nil }
            let nw = native.pixelWidth, nh = native.pixelHeight
            // "Lacks HiDPI": its largest Retina mode looks no bigger than ~half the panel
            // (the Acer's biggest is "looks like 1280×720" on a 2560×1440 panel).
            let maxHiDPIWidth = modes.filter { $0.pixelWidth > $0.width }.map(\.width).max() ?? 0
            guard Double(maxHiDPIWidth) <= Double(nw) * 0.55, nw >= 1920 else { return nil }
            let rates = Set(modes.filter { $0.pixelWidth == nw && $0.pixelHeight == nh }
                .map { $0.refreshRate.rounded() }).filter { $0 > 0 }
            return PhysicalDisplay(
                id: id, vendor: CGDisplayVendorNumber(id), model: CGDisplayModelNumber(id),
                serial: CGDisplaySerialNumber(id), name: displayName(id),
                nativeWidth: nw, nativeHeight: nh,
                nativeRefresh: rates.max() ?? 60, refreshRates: rates.sorted(by: >))
        }
    }

    /// Our own virtual screens carry serial 0x4844xxxx ("HD").
    static func isOurs(_ id: CGDirectDisplayID) -> Bool {
        CGDisplaySerialNumber(id) & 0xFFFF_0000 == 0x4844_0000
    }

    static func displayName(_ id: CGDirectDisplayID) -> String {
        for screen in NSScreenShim.screens where screen.id == id { return screen.name }
        return "Display \(id)"
    }
}
