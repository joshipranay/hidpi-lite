import AppKit

/// Builds the menu bar icon and menu. It only displays state and forwards clicks
/// to the Engine; it never touches displays itself.
final class MenuController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    weak var engine: Engine?

    override init() {
        super.init()
        menu.delegate = self
        item.menu = menu
        refreshIcon(active: false)
    }

    /// Filled icon = sharp scaling on; outline = native.
    func refreshIcon(active: Bool) {
        let img = NSImage(systemSymbolName: active ? "sparkles.tv.fill" : "tv", accessibilityDescription: "HiDPI Lite")
        img?.isTemplate = true
        item.button?.image = img
        if img == nil { item.button?.title = active ? "HD●" : "HD" }
    }

    // Rebuilt every time the menu opens, so it always shows live state.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let engine else { return }
        let displays = engine.targets
        if displays.isEmpty { menu.addItem(disabled("No external display needs HiDPI")) }
        for d in displays {
            let name = d.name.replacingOccurrences(of: " (HiDPI Lite)", with: "")
            menu.addItem(disabled("\(name) · \(engine.statusLine(for: d))"))
            menu.addItem(.separator())
            menu.addItem(disabled("Text size"))
            let current = engine.preset(for: d)
            for p in Preset.allCases {
                let label: String
                let size = p.points(for: d).map { "Looks like \($0.w)×\($0.h)" } ?? ""
                switch p {
                case .large:  label = "Larger        \(size)"
                case .medium: label = "                   \(size)"
                case .small:  label = "                   \(size)"
                case .native: label = "Native        \(d.nativeWidth)×\(d.nativeHeight) (monitor default)"
                }
                let mi = action(label, #selector(pickPreset(_:)))
                mi.representedObject = [d.key, p.rawValue]
                mi.state = (p == current) ? .on : .off
                if !p.isAvailable(for: d) { mi.title += "  (too large for this Mac)"; mi.isEnabled = false; mi.action = nil }
                menu.addItem(mi)
            }
            menu.addItem(.separator())
            let rr = NSMenuItem(title: "Refresh rate", action: nil, keyEquivalent: "")
            let sub = NSMenu()
            let hz = engine.refresh(for: d)
            for r in Array(Set([d.nativeRefresh, 60.0])).sorted(by: >) where d.refreshRates.contains(r) {
                let title = r == d.nativeRefresh ? "\(Int(r))Hz (native)" : "\(Int(r))Hz (cooler)"
                let mi = action(title, #selector(pickRefresh(_:)))
                mi.representedObject = [d.key, String(r)]
                mi.state = abs(r - hz) < 1 ? .on : .off
                sub.addItem(mi)
            }
            rr.submenu = sub
            menu.addItem(rr)
            menu.addItem(.separator())
        }
        let back = action("Back to native now", #selector(backToNative))
        back.keyEquivalent = "0"; back.keyEquivalentModifierMask = [.control, .option, .command]
        menu.addItem(back)
        let login = action("Launch at login", #selector(toggleLogin))
        login.state = LoginItem.isEnabled ? .on : .off
        menu.addItem(login)
        menu.addItem(action("Open Log…", #selector(openLog)))
        let quit = action("Quit HiDPI Lite", #selector(quit)); quit.keyEquivalent = "q"
        menu.addItem(quit)
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let mi = NSMenuItem(title: title, action: nil, keyEquivalent: ""); mi.isEnabled = false; return mi
    }
    private func action(_ title: String, _ sel: Selector) -> NSMenuItem {
        let mi = NSMenuItem(title: title, action: sel, keyEquivalent: ""); mi.target = self; return mi
    }

    @objc private func pickPreset(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? [String], let p = Preset(rawValue: pair[1]) else { return }
        engine?.userPicked(preset: p, forKey: pair[0])
    }
    @objc private func pickRefresh(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? [String], let hz = Double(pair[1]) else { return }
        engine?.userPicked(refresh: hz, forKey: pair[0])
    }
    @objc private func backToNative() { engine?.backToNativeNow(reason: "menu") }
    @objc private func toggleLogin() { LoginItem.set(!LoginItem.isEnabled) }
    @objc private func openLog() { NSWorkspace.shared.open(Log.url) }
    @objc private func quit() { NSApp.terminate(nil) }
}
