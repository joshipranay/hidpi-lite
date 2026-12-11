// Global keyboard shortcut via Carbon's RegisterEventHotKey.
// Adapted from sammcj/force-hidpi HotKey.swift (MIT, Copyright (c) 2026 Sam McLeod).
// This path needs no Accessibility permission; Carbon hotkeys are still supported.
import AppKit
import Carbon.HIToolbox

final class HotKey {
    private static var handlers: [UInt32: () -> Void] = [:]
    private static var installed = false
    private var ref: EventHotKeyRef?
    private let id: UInt32

    /// keyCode: Carbon virtual key (kVK_*); modifiers: Carbon flags (cmdKey | optionKey ...).
    init?(keyCode: Int, modifiers: Int, id: UInt32 = 1, handler: @escaping () -> Void) {
        self.id = id
        Self.installOnce()
        let hkID = EventHotKeyID(signature: 0x4844_4C54 /* 'HDLT' */, id: id)
        guard RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), hkID,
                                  GetEventDispatcherTarget(), 0, &ref) == noErr else { return nil }
        Self.handlers[id] = handler
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        Self.handlers[id] = nil
    }

    private static func installOnce() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            DispatchQueue.main.async { HotKey.handlers[hk.id]?() }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
