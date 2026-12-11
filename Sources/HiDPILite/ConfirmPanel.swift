import AppKit

/// macOS-style "Keep this display setting?" countdown. Shown on the MacBook's own
/// screen (so it's visible even if the external monitor went blank). If nobody
/// clicks Keep within 10 s, the previous setting comes back.
final class ConfirmPanel: NSObject {
    private var window: NSPanel?
    private var timer: Timer?
    private var remaining = 10
    private var label: NSTextField!
    private var onDone: ((Bool) -> Void)?

    func show(title: String, seconds: Int = 10, onDone: @escaping (_ kept: Bool) -> Void) {
        close(result: nil)
        self.onDone = onDone
        remaining = seconds

        let w = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 380, height: 130),
                        styleMask: [.titled], backing: .buffered, defer: false)
        w.title = "HiDPI Lite"
        w.level = .modalPanel
        w.isFloatingPanel = true
        w.becomesKeyOnlyIfNeeded = false
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let v = NSView(frame: w.contentRect(forFrameRect: w.frame))

        let head = NSTextField(labelWithString: title)
        head.font = .boldSystemFont(ofSize: 13)
        head.frame = NSRect(x: 20, y: 86, width: 340, height: 20)
        label = NSTextField(labelWithString: "")
        label.frame = NSRect(x: 20, y: 62, width: 340, height: 18)
        let keep = FirstClickButton(title: "Keep", target: self, action: #selector(keepClicked))
        keep.keyEquivalent = "\r"
        keep.frame = NSRect(x: 270, y: 16, width: 90, height: 30)
        let revert = FirstClickButton(title: "Revert", target: self, action: #selector(revertClicked))
        revert.keyEquivalent = "\u{1b}"
        revert.frame = NSRect(x: 172, y: 16, width: 90, height: 30)
        [head, label, keep, revert].forEach { v.addSubview($0) }
        w.contentView = v

        // Centre on the built-in screen if present, else the main screen.
        let screen = NSScreen.screens.first { s in
            (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)
                .map { CGDisplayIsBuiltin(CGDirectDisplayID($0.uint32Value)) != 0 } ?? false
        } ?? NSScreen.main
        if let f = screen?.visibleFrame {
            w.setFrameOrigin(NSPoint(x: f.midX - 190, y: f.midY - 65))
        }
        window = w
        updateLabel()
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.remaining -= 1
            if self.remaining <= 0 { self.close(result: false) } else { self.updateLabel() }
        }
    }

    /// Dismisses without a decision (e.g. the panic shortcut already reverted).
    func dismiss() { close(result: nil) }

    private func updateLabel() {
        label.stringValue = "Reverting to the previous setting in \(remaining) second\(remaining == 1 ? "" : "s")."
    }
    @objc private func keepClicked() { close(result: true) }
    @objc private func revertClicked() { close(result: false) }

    private func close(result: Bool?) {
        timer?.invalidate(); timer = nil
        window?.orderOut(nil); window = nil
        let cb = onDone; onDone = nil
        if let result { cb?(result) }
    }
}

/// A button that reacts to the very first click even when HiDPI Lite isn't the
/// frontmost app (otherwise macOS spends that click just focusing the window).
final class FirstClickButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
