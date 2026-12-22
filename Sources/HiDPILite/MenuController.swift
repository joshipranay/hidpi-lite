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
            menu.addItem(header(for: d, engine: engine))
            menu.addItem(.separator())
            menu.addItem(.sectionHeader(title: "Text size"))
            let current = engine.preset(for: d)
            for p in Preset.allCases {
                let size = p.points(for: d).map { "Looks like \($0.w)×\($0.h)" } ?? "\(d.nativeWidth)×\(d.nativeHeight), monitor default"
                let mi = action(p.title, #selector(pickPreset(_:)))
                mi.representedObject = [d.key, p.rawValue]
                mi.state = (p == current) ? .on : .off
                let ok = p.isAvailable(for: d)
                describe(mi, ok ? size : "Too large for this Mac")
                show(MenuIcons.textSize(p), on: mi)
                if !ok { mi.isEnabled = false; mi.action = nil }
                menu.addItem(mi)
            }
            menu.addItem(.separator())
            let hz = engine.refresh(for: d)
            let rr = NSMenuItem(title: "Refresh rate", action: nil, keyEquivalent: "")
            show(MenuIcons.symbol("speedometer"), on: rr)
            let sub = NSMenu()
            for r in Array(Set([d.nativeRefresh, 60.0])).sorted(by: >) where d.refreshRates.contains(r) {
                let mi = action("\(Int(r))Hz", #selector(pickRefresh(_:)))
                describe(mi, r == d.nativeRefresh ? "Smoothest" : "Runs cooler")
                mi.representedObject = [d.key, String(r)]
                mi.state = abs(r - hz) < 1 ? .on : .off
                sub.addItem(mi)
            }
            rr.submenu = sub
            menu.addItem(rr)
        }
        let back = action("Back to native now", #selector(backToNative))
        show(MenuIcons.symbol("arrow.uturn.backward"), on: back)
        back.keyEquivalent = "0"; back.keyEquivalentModifierMask = [.control, .option, .command]
        menu.addItem(back)

        let settings = NSMenuItem(title: "Settings", action: nil, keyEquivalent: "")
        show(MenuIcons.symbol("gearshape"), on: settings)
        let more = NSMenu()
        let login = action("Launch at login", #selector(toggleLogin))
        login.state = LoginItem.isEnabled ? .on : .off
        more.addItem(login)
        more.addItem(action("Open Log…", #selector(openLog)))
        settings.submenu = more
        menu.addItem(settings)
        menu.addItem(.separator())
        let quit = action("Quit HiDPI Lite", #selector(quit)); quit.keyEquivalent = "q"
        menu.addItem(quit)
    }

    /// Top line: what is happening right now, in words, with the monitor's name below.
    private func header(for d: PhysicalDisplay, engine: Engine) -> NSMenuItem {
        let name = d.name.replacingOccurrences(of: " (HiDPI Lite)", with: "")
        let sharp = engine.isSharp(d)
        // A plain disabled item would be greyed out, so this line is a small view of its own.
        let icon = NSImageView(image: MenuIcons.status(on: sharp))
        let title = NSTextField(labelWithString: sharp ? "Sharp text is on" : name)
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        let detail = NSTextField(labelWithString: sharp ? "\(name) · \(Int(engine.refresh(for: d)))Hz" : engine.statusLine(for: d))
        detail.font = .systemFont(ofSize: 11); detail.textColor = .secondaryLabelColor
        [title, detail].forEach { $0.sizeToFit() }
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 56 + max(title.frame.width, detail.frame.width) + 16, height: 44))
        view.autoresizingMask = .width
        icon.frame = NSRect(x: 16, y: 6, width: 32, height: 32)
        title.frame.origin = NSPoint(x: 56, y: 21); detail.frame.origin = NSPoint(x: 56, y: 6)
        [icon, title, detail].forEach(view.addSubview)
        let mi = disabled("\(title.stringValue), \(detail.stringValue)")
        mi.view = view
        return mi
    }

    /// macOS 27 hides menu icons unless asked. Set by name so the project still builds with older Xcode versions.
    private func show(_ image: NSImage?, on mi: NSMenuItem) {
        mi.image = image
        if mi.responds(to: NSSelectorFromString("setPreferredImageVisibility:")) { mi.setValue(1, forKey: "preferredImageVisibility") }
    }

    /// Second line under a menu item. Before macOS 14.4 it goes on the same line.
    private func describe(_ mi: NSMenuItem, _ text: String) {
        if #available(macOS 14.4, *) { mi.subtitle = text } else { mi.title += "  (\(text))" }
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
