import CoreGraphics
import Foundation
import PrivateShim

/// One virtual screen standing in for one physical monitor. It is created once
/// and kept alive; switching presets or refresh rate only changes its mode.
/// (The old build destroyed and recreated it repeatedly, which caused blanking
/// and the "CGVirtualDisplay creation failed" errors.)
final class VirtualScreen {
    let display: CGVirtualDisplay
    let id: CGDirectDisplayID
    let targetKey: String
    let nativeWidth: Int
    let nativeHeight: Int

    private init(display: CGVirtualDisplay, target t: PhysicalDisplay) {
        self.display = display; self.id = display.displayID; self.targetKey = t.key
        self.nativeWidth = t.nativeWidth; self.nativeHeight = t.nativeHeight
    }

    /// Creates a virtual screen offering every preset at the panel's native rate and 60Hz.
    static func create(for t: PhysicalDisplay) -> VirtualScreen? {
        let rates = Array(Set([t.nativeRefresh, 60.0])).sorted(by: >)
        var modes: [CGVirtualDisplayMode] = []
        for p in Preset.allCases where p.isAvailable(for: t) { if let pt = p.points(for: t) {
            for hz in rates { modes.append(CGVirtualDisplayMode(width: UInt32(pt.w), height: UInt32(pt.h), refreshRate: hz)) }
        } }
        let maxW = Preset.allCases.filter { $0.isAvailable(for: t) }.compactMap { $0.points(for: t)?.w }.max()! * 2   // 4480 px on a 2560 panel; M4/M5 limit is 6720
        let maxH = Preset.allCases.filter { $0.isAvailable(for: t) }.compactMap { $0.points(for: t)?.h }.max()! * 2

        let desc = CGVirtualDisplayDescriptor()
        desc.vendorID = t.vendor
        desc.productID = t.model
        // Fixed serial per monitor so macOS sees the *same* virtual screen every time
        // (stable identity = macOS remembers its settings, no new "monitor" each launch).
        desc.serialNumber = 0x4844_0000 | (t.serial & 0xFFFF)
        desc.name = "\(t.name.replacingOccurrences(of: " (HiDPI Lite)", with: "")) (HiDPI)"
        let mm = CGDisplayScreenSize(t.id)
        desc.sizeInMillimeters = mm.width > 0 ? mm : CGSize(width: 597, height: 336)
        desc.maxPixelsWide = UInt32(maxW)
        desc.maxPixelsHigh = UInt32(maxH)
        // Display P3 primaries; the Acer's own colour profile is applied right after creation.
        desc.redPrimary = CGPoint(x: 0.680, y: 0.320)
        desc.greenPrimary = CGPoint(x: 0.265, y: 0.690)
        desc.bluePrimary = CGPoint(x: 0.150, y: 0.060)
        desc.whitePoint = CGPoint(x: 0.3127, y: 0.3290)
        desc.queue = DispatchQueue.main

        guard let vd = CGVirtualDisplay(descriptor: desc) else {
            Log.info("virtual: creation FAILED for \(t.key)")
            return nil
        }
        let settings = CGVirtualDisplaySettings()
        settings.modes = modes
        settings.hiDPI = 1
        if !vd.apply(settings) { Log.info("virtual: applySettings failed (continuing with defaults)") }
        Log.info("virtual: created id \(vd.displayID) for \(t.key), \(modes.count) modes, max \(maxW)x\(maxH)px")
        return VirtualScreen(display: vd, target: t)
    }

    /// The Retina (2x) mode for a preset at a refresh rate, once macOS has published it.
    func mode(for p: Preset, hz: Double) -> CGDisplayMode? {
        guard let pt = p.points(nativeWidth: nativeWidth, nativeHeight: nativeHeight) else { return nil }
        let all = Displays.allModes(id).filter {
            $0.width == pt.w && $0.height == pt.h && $0.pixelWidth == pt.w * 2
        }
        return all.first { abs($0.refreshRate - hz) < 1 } ?? all.max { $0.refreshRate < $1.refreshRate }
    }

    func matchColour(to physical: CGDirectDisplayID) {
        let cs = CGDisplayCopyColorSpace(physical)
        let r = HDLSetDisplayColorSpace(id, cs)
        Log.info("virtual: colour profile copied from Acer (\(r == 0 ? "ok" : "failed \(r)"))")
    }
}
