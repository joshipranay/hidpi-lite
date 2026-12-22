import AppKit
import CoreGraphics

/// The brain. It knows what the user wants for each monitor and makes the screen
/// match — but only when the actual state differs (apply is idempotent).
///
/// Anti-flicker rules (the fixes for the old build's feedback loop):
///  1. Every change is ONE CGBegin/CGCompleteDisplayConfiguration transaction.
///  2. Display-change callbacks caused by our own transaction are ignored.
///  3. All other callbacks are debounced: we wait until things are quiet for 1.5 s.
///  4. After settling, we compare desired vs actual and do nothing if they match.
///  5. Repeated failures revert to native instead of retrying forever.
/// Everything runs on the main thread.
final class Engine {
    private(set) var targets: [PhysicalDisplay] = []
    private var sessions: [String: VirtualScreen] = [:]
    private var colourMatched: Set<String> = []
    private var forcedNative: [String: String] = [:]      // key -> reason (runtime only)
    private var failures: [String: Int] = [:]
    private var ownChangeUntil = Date.distantPast
    private var debounce: DispatchWorkItem?
    private var wakeWork: DispatchWorkItem?
    static let wakeDelay: TimeInterval = 3
    private var busy = false
    private var sleeping = false
    private var lastTopology: [CGDirectDisplayID] = []
    let menu: MenuController

    let canApply = true
    static let ownChangeWindow: TimeInterval = 2.5
    static let settleDelay: TimeInterval = 1.5

    init(menu: MenuController) { self.menu = menu }

    // MARK: - Startup & events

    func start() {
        Log.info("HiDPI Lite starting (pid \(getpid()), macOS \(ProcessInfo.processInfo.operatingSystemVersionString))")
        CGDisplayRegisterReconfigurationCallback({ id, flags, ctx in
            guard let ctx, !flags.contains(.beginConfigurationFlag) else { return }
            let me = Unmanaged<Engine>.fromOpaque(ctx).takeUnretainedValue()
            DispatchQueue.main.async { me.displayChanged(id: id, flags: flags) }
        }, Unmanaged.passUnretained(self).toOpaque())

        // Mac sleep and screen sleep both pause us; waking triggers ONE clean check.
        // (USB-C monitors often drop off the bus during screen sleep; treating that as an
        // unplug would rebuild everything and shuffle windows.)
        let ws = NSWorkspace.shared.notificationCenter
        for (name, label) in [(NSWorkspace.willSleepNotification, "Mac going to sleep"),
                              (NSWorkspace.screensDidSleepNotification, "screens went to sleep")] {
            ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                guard let self else { return }
                Log.info("power: \(label) — pausing until wake")
                self.sleeping = true
                self.wakeWork?.cancel()
                self.debounce?.cancel()
            }
        }
        for (name, label) in [(NSWorkspace.didWakeNotification, "Mac woke"),
                              (NSWorkspace.screensDidWakeNotification, "screens woke")] {
            ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                guard let self else { return }
                Log.info("power: \(label) — waiting \(Int(Self.wakeDelay)) s for displays to settle")
                self.wakeWork?.cancel()
                let work = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.sleeping = false
                    self.lastTopology = []           // force one clean check
                    self.settled()
                }
                self.wakeWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.wakeDelay, execute: work)
            }
        }
        lastTopology = Self.topology()
        rescanTargets()
        if targets.isEmpty { Log.info("detect: no external display needs HiDPI (waiting for one to be connected)") }
        for t in targets {
            Log.info("detect: \(t.name) key \(t.key) native \(t.nativeWidth)x\(t.nativeHeight) @\(Int(t.nativeRefresh))Hz; sizes " +
                     Preset.allCases.compactMap { p in p.points(for: t).map { "\(p.rawValue) \($0.w)x\($0.h)\(p.isAvailable(for: t) ? "" : " (too large)")" } }.joined(separator: ", "))
        }
        reconcile(reason: "startup", enforceArrangement: true)
    }

    private func displayChanged(id: CGDirectDisplayID, flags: CGDisplayChangeSummaryFlags) {
        let f = Self.describe(flags)
        if sleeping { Log.info("callback ignored (asleep): display \(id) \(f)"); return }
        if Date() < ownChangeUntil { Log.info("callback ignored (own change): display \(id) \(f)"); return }
        Log.info("callback: display \(id) \(f) — debouncing \(Self.settleDelay)s")
        debounce?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.settled() }
        debounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleDelay, execute: work)
    }

    /// Runs once things have been quiet for `settleDelay`.
    private func settled() {
        rescanTargets()
        let topo = Self.topology()
        if topo != lastTopology {
            Log.info("settled: displays added/removed (\(lastTopology) -> \(topo))")
            lastTopology = topo
            reconcile(reason: "topology change", enforceArrangement: true)
        } else {
            Log.info("settled: same displays — checking for user changes")
            captureUserChanges()
            reconcile(reason: "settled", enforceArrangement: false)
        }
    }

    private func markOwnChange() {
        ownChangeUntil = Date().addingTimeInterval(Self.ownChangeWindow)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.ownChangeWindow + 0.1) { [weak self] in
            self?.lastTopology = Self.topology()
        }
    }

    // MARK: - Desired state

    func preset(for t: PhysicalDisplay) -> Preset {
        if forcedNative[t.key] != nil { return .native }
        let p = Store.preset(t.key) ?? .default   // first time: "Larger" (1920×1080 on a 1440p panel)
        return p.isAvailable(for: t) ? p : .native
    }
    func refresh(for t: PhysicalDisplay) -> Double {
        let hz = Store.refresh(t.key) ?? t.nativeRefresh
        return t.refreshRates.contains(hz) ? hz : t.nativeRefresh
    }

    // MARK: - Reconcile

    /// Monitors we already know keep their native info while mirrored (their mode list
    /// changes when mirrored, so they must not be re-detected from it).
    private var known: [String: PhysicalDisplay] = [:]

    private func rescanTargets() {
        var found = Displays.candidates(excluding: Set(sessions.values.map(\.id)))
        let foundKeys = Set(found.map(\.key))
        for (key, k) in known where sessions[key] != nil && !foundKeys.contains(key) {
            if let id = Displays.online().first(where: {
                !Displays.isOurs($0) && "\(CGDisplayVendorNumber($0))-\(CGDisplayModelNumber($0))-\(CGDisplaySerialNumber($0))" == key
            }) {
                found.append(PhysicalDisplay(id: id, vendor: k.vendor, model: k.model, serial: k.serial, name: k.name,
                                             nativeWidth: k.nativeWidth, nativeHeight: k.nativeHeight,
                                             nativeRefresh: k.nativeRefresh, refreshRates: k.refreshRates))
            }
        }
        for t in found where known[t.key] == nil || sessions[t.key] == nil { known[t.key] = t }
        targets = found
    }

    func reconcile(reason: String, enforceArrangement: Bool) {
        guard !busy, !sleeping else { return }
        let present = Set(targets.map(\.key))
        for (key, s) in sessions where !present.contains(key) {
            Log.info("reconcile (\(reason)): monitor \(key) is gone — removing its virtual screen")
            markOwnChange()
            sessions[key] = nil; colourMatched.remove(key)
            _ = s
        }
        for t in targets {
            let want = preset(for: t)
            if want == .native {
                if let s = sessions[t.key] { deactivate(t, s, reason: reason) }
                continue
            }
            if let s = sessions[t.key] {
                if isSatisfied(t, s) {
                    if enforceArrangement { fixArrangement(t, s) }
                } else {
                    Log.info("reconcile (\(reason)): \(t.key) differs from desired \(want.rawValue)@\(Int(refresh(for: t)))Hz — applying")
                    apply(t, s)
                }
            } else {
                Log.info("reconcile (\(reason)): turning on \(want.rawValue)@\(Int(refresh(for: t)))Hz for \(t.key)")
                activate(t)
            }
        }
        menu.refreshIcon(active: sessions.contains { k, s in targets.first { $0.key == k }.map { isSatisfied($0, s) } ?? false })
    }

    private func activate(_ t: PhysicalDisplay) {
        busy = true
        markOwnChange()
        guard let s = VirtualScreen.create(for: t) else {
            busy = false
            fail(t, "could not create the virtual screen")
            return
        }
        sessions[t.key] = s
        let want = preset(for: t), hz = refresh(for: t)
        // macOS publishes the new screen's modes asynchronously; wait (max 4 s).
        waitUntil(timeout: 4, { s.mode(for: want, hz: hz) != nil }) { [weak self] ok in
            guard let self else { return }
            self.busy = false
            guard ok else { self.fail(t, "virtual screen modes never appeared"); return }
            self.apply(t, s)
        }
    }

    /// The single transaction: Acer to native mode, virtual to the preset, Acer mirrors
    /// the virtual screen, virtual screen placed exactly where the user wants it.
    private func apply(_ t: PhysicalDisplay, _ s: VirtualScreen) {
        let want = preset(for: t), hz = refresh(for: t)
        guard let vMode = s.mode(for: want, hz: hz) else { fail(t, "preset mode unavailable"); return }
        let arr = arrangement(for: t, currentRect: CGDisplayMirrorsDisplay(t.id) == s.id ? CGDisplayBounds(s.id) : CGDisplayBounds(t.id),
                              currentIsMain: CGDisplayIsMain(t.id) != 0 || CGDisplayIsMain(s.id) != 0)
        var cfg: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&cfg) == .success else { fail(t, "could not begin configuration"); return }
        markOwnChange()
        // Set the Acer itself to native only before mirroring starts: once mirrored,
        // macOS reports the virtual screen's mode for it, so its mode can't be read.
        if CGDisplayMirrorsDisplay(t.id) != s.id, let native = nativeMode(t, hz),
           !Self.same(CGDisplayCopyDisplayMode(t.id), native) {
            CGConfigureDisplayWithDisplayMode(cfg, t.id, native, nil)
        }
        if !Self.same(CGDisplayCopyDisplayMode(s.id), vMode) {
            CGConfigureDisplayWithDisplayMode(cfg, s.id, vMode, nil)
        }
        if CGDisplayMirrorsDisplay(t.id) != s.id {
            CGConfigureDisplayMirrorOfDisplay(cfg, t.id, s.id)
        }
        let size = CGSize(width: vMode.width, height: vMode.height)
        configureOrigins(cfg, external: s.id, size: size, arr: arr)
        let r = CGCompleteDisplayConfiguration(cfg, .forSession)
        Log.info("apply: \(t.key) -> looks like \(vMode.width)x\(vMode.height) (\(vMode.pixelWidth)x\(vMode.pixelHeight)px) @\(Int(vMode.refreshRate))Hz, mirror \(t.id)->\(s.id), \(arr) — result \(r.rawValue)")
        guard r == .success else { fail(t, "macOS rejected the configuration (CGError \(r.rawValue))"); return }
        // macOS often re-places a screen whose size just changed; correct it right away
        // (origin-only change, no blanking) instead of waiting for the 3 s check.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, self.sessions[t.key] === s else { return }
            self.fixArrangement(t, s)
        }
        if !colourMatched.contains(t.key) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { s.matchColour(to: t.id) }
            colourMatched.insert(t.key)
        }
        verifyLater(t)
    }

    private func deactivate(_ t: PhysicalDisplay, _ s: VirtualScreen, reason: String) {
        let hz = refresh(for: t)
        let arr = Store.arrangement(t.key)
        var cfg: CGDisplayConfigRef?
        if CGBeginDisplayConfiguration(&cfg) == .success {
            markOwnChange()
            CGConfigureDisplayMirrorOfDisplay(cfg, t.id, kCGNullDirectDisplay)
            if let native = nativeMode(t, hz) { CGConfigureDisplayWithDisplayMode(cfg, t.id, native, nil) }
            if let arr {
                configureOrigins(cfg, external: t.id,
                                 size: CGSize(width: t.nativeWidth, height: t.nativeHeight), arr: arr)
            }
            let r = CGCompleteDisplayConfiguration(cfg, .forSession)
            Log.info("deactivate (\(reason)): \(t.key) back to native \(t.nativeWidth)x\(t.nativeHeight)@\(Int(hz))Hz — result \(r.rawValue)")
        }
        sessions[t.key] = nil      // releasing the object removes the virtual screen
        colourMatched.remove(t.key)
        _ = s
        // Removing a screen can make macOS shuffle the layout; put the Acer back once.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, let arr, let cur = Displays.candidates(excluding: []).first(where: { $0.key == t.key }),
                  self.sessions[t.key] == nil, let ref = Self.builtInRect() else { return }
            let now = Arrangement.capture(ext: CGDisplayBounds(cur.id), ref: ref, externalIsMain: CGDisplayIsMain(cur.id) != 0)
            if !now.approximatelyEquals(arr) {
                var cfg: CGDisplayConfigRef?
                guard CGBeginDisplayConfiguration(&cfg) == .success else { return }
                self.markOwnChange()
                self.configureOrigins(cfg, external: cur.id, size: CGDisplayBounds(cur.id).size, arr: arr)
                let r = CGCompleteDisplayConfiguration(cfg, .forSession)
                Log.info("deactivate: restored arrangement (\(arr)) — result \(r.rawValue)")
            }
            self.menu.refreshIcon(active: !self.sessions.isEmpty)
        }
    }

    /// Turns everything off (used on quit). Synchronous.
    func deactivateAll(reason: String) {
        for t in targets { if let s = sessions[t.key] { deactivate(t, s, reason: reason) } }
        sessions.removeAll()
    }

    private func verifyLater(_ t: PhysicalDisplay) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, let s = self.sessions[t.key] else { return }
            if self.isSatisfied(t, s) {
                self.failures[t.key] = 0
                Log.info("verify: \(t.key) OK — \(self.statusLine(for: t))")
                // macOS sometimes re-places a screen whose size changed in the same
                // transaction; put it back where the user wants it (no blanking: origin only).
                self.fixArrangement(t, s)
                self.menu.refreshIcon(active: true)
            } else {
                Log.info("verify: mismatch — \(self.stateDump(t, s))")
                self.fail(t, "screen did not reach the requested state")
            }
        }
    }

    private func fail(_ t: PhysicalDisplay, _ why: String) {
        let n = (failures[t.key] ?? 0) + 1
        failures[t.key] = n
        Log.info("FAIL (\(n)/2) \(t.key): \(why)")
        if n >= 2 {
            Log.info("revert: giving up after 2 failures, going back to native for \(t.key)")
            forcedNative[t.key] = why
            failures[t.key] = 0
            if let s = sessions[t.key] { deactivate(t, s, reason: "failure") }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                self?.rescanTargets()
                self?.reconcile(reason: "retry", enforceArrangement: false)
            }
        }
    }

    // MARK: - Checks

    private func isSatisfied(_ t: PhysicalDisplay, _ s: VirtualScreen) -> Bool {
        guard let pt = preset(for: t).points(for: t), CGDisplayMirrorsDisplay(t.id) == s.id,
              let vm = CGDisplayCopyDisplayMode(s.id) else { return false }
        let hz = refresh(for: t)
        // (The Acer's own mode is not checked: while mirrored macOS reports the virtual
        // screen's mode for it — seen in the log on 2026-12-09.)
        return vm.width == pt.w && vm.height == pt.h && vm.pixelWidth == pt.w * 2
            && abs(vm.refreshRate - hz) < 1
    }

    private func stateDump(_ t: PhysicalDisplay, _ s: VirtualScreen) -> String {
        func m(_ id: CGDirectDisplayID) -> String {
            guard let x = CGDisplayCopyDisplayMode(id) else { return "nil" }
            return "\(x.width)x\(x.height) px \(x.pixelWidth)x\(x.pixelHeight) @\(x.refreshRate)"
        }
        return "want \(preset(for: t).rawValue)@\(refresh(for: t)); acer \(t.id) mirrors \(CGDisplayMirrorsDisplay(t.id)) mode \(m(t.id)); virtual \(s.id) mode \(m(s.id)) bounds \(CGDisplayBounds(s.id))"
    }

    private func nativeMode(_ t: PhysicalDisplay, _ hz: Double) -> CGDisplayMode? {
        Displays.allModes(t.id).first {
            $0.pixelWidth == t.nativeWidth && $0.width == t.nativeWidth && $0.pixelHeight == t.nativeHeight
                && abs($0.refreshRate - hz) < 1
        }
    }

    private static func same(_ a: CGDisplayMode?, _ b: CGDisplayMode) -> Bool {
        guard let a else { return false }
        return a.width == b.width && a.height == b.height && a.pixelWidth == b.pixelWidth
            && abs(a.refreshRate - b.refreshRate) < 1
    }

    // MARK: - Arrangement

    /// The saved arrangement for this monitor, or (first time) the one on screen now.
    private func arrangement(for t: PhysicalDisplay, currentRect: CGRect, currentIsMain: Bool) -> Arrangement {
        if let a = Store.arrangement(t.key) { return a }
        let a = Self.builtInRect().map { Arrangement.capture(ext: currentRect, ref: $0, externalIsMain: currentIsMain) }
            ?? Arrangement(side: .above, offset: 0, externalIsMain: true)
        Store.setArrangement(a, t.key)
        Log.info("arrangement: first capture for \(t.key): \(a)")
        return a
    }

    /// Never forces anything to (0,0) unless the user's own arrangement puts the
    /// menu bar on that screen.
    private func configureOrigins(_ cfg: CGDisplayConfigRef?, external: CGDirectDisplayID, size: CGSize, arr: Arrangement) {
        guard let builtIn = Self.builtInID() else { return }   // lid closed: macOS lays out a single screen itself
        let ref = CGRect(origin: .zero, size: CGDisplayBounds(builtIn).size)
        let p = arr.place(size: size, ref: ref)
        if arr.externalIsMain {
            CGConfigureDisplayOrigin(cfg, external, 0, 0)
            CGConfigureDisplayOrigin(cfg, builtIn, Int32(-p.x), Int32(-p.y))
        } else {
            CGConfigureDisplayOrigin(cfg, builtIn, 0, 0)
            CGConfigureDisplayOrigin(cfg, external, Int32(p.x), Int32(p.y))
        }
    }

    private func fixArrangement(_ t: PhysicalDisplay, _ s: VirtualScreen) {
        guard let arr = Store.arrangement(t.key), let ref = Self.builtInRect() else { return }
        let now = Arrangement.capture(ext: CGDisplayBounds(s.id), ref: ref, externalIsMain: CGDisplayIsMain(s.id) != 0)
        guard !now.approximatelyEquals(arr) else { return }
        var cfg: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&cfg) == .success else { return }
        markOwnChange()
        configureOrigins(cfg, external: s.id, size: CGDisplayBounds(s.id).size, arr: arr)
        let r = CGCompleteDisplayConfiguration(cfg, .forSession)
        Log.info("arrangement: restored saved (\(arr)) after display change; was \(now) — result \(r.rawValue)")
    }

    /// The user changed something in System Settings (same displays connected):
    /// adopt it instead of fighting it.
    private func captureUserChanges() {
        guard let ref = Self.builtInRect() else { return }
        for t in targets {
            let ext: CGDirectDisplayID
            if let s = sessions[t.key] {
                guard CGDisplayMirrorsDisplay(t.id) == s.id else { continue }
                ext = s.id
                // A different HiDPI preset picked in System Settings → remember it.
                if let vm = CGDisplayCopyDisplayMode(s.id), vm.pixelWidth == vm.width * 2,
                   let p = Preset.allCases.first(where: { $0.points(for: t)?.w == vm.width && $0.points(for: t)?.h == vm.height }),
                   p != preset(for: t) {
                    Log.info("user change: picked \(p.rawValue) in System Settings — adopting it")
                    Store.setPreset(p, t.key)
                }
            } else {
                guard CGDisplayMirrorsDisplay(t.id) == kCGNullDirectDisplay else { continue }
                ext = t.id
            }
            let now = Arrangement.capture(ext: CGDisplayBounds(ext), ref: ref, externalIsMain: CGDisplayIsMain(ext) != 0)
            if Store.arrangement(t.key).map({ !$0.approximatelyEquals(now) }) ?? true {
                Store.setArrangement(now, t.key)
                Log.info("user change: arrangement saved for \(t.key): \(now)")
            }
        }
    }

    // MARK: - Menu actions

    let confirm = ConfirmPanel()

    func userPicked(preset p: Preset, forKey key: String) {
        guard let t = targets.first(where: { $0.key == key }) else { return }
        let previous = preset(for: t)
        guard p != previous else { return }
        Log.info("menu: user picked \(p.rawValue) for \(key) (was \(previous.rawValue))")
        Store.setPreset(p, key)
        forcedNative[key] = nil; failures[key] = 0
        rescanTargets()
        reconcile(reason: "menu", enforceArrangement: false)
        confirm.show(title: "Keep this display setting?") { [weak self] kept in
            guard let self else { return }
            if kept { Log.info("countdown: user kept \(p.rawValue)"); return }
            Log.info("countdown: not confirmed — reverting \(key) to \(previous.rawValue)")
            Store.setPreset(previous, key)
            self.rescanTargets()
            self.reconcile(reason: "countdown revert", enforceArrangement: false)
        }
    }

    func userPicked(refresh hz: Double, forKey key: String) {
        guard let t = targets.first(where: { $0.key == key }) else { return }
        let previous = refresh(for: t)
        guard abs(previous - hz) >= 1 else { return }
        Log.info("menu: user picked \(Int(hz))Hz for \(key) (was \(Int(previous))Hz)")
        Store.setRefresh(hz, key)
        rescanTargets()
        reconcile(reason: "menu", enforceArrangement: false)
        confirm.show(title: "Keep this refresh rate?") { [weak self] kept in
            guard let self else { return }
            if kept { Log.info("countdown: user kept \(Int(hz))Hz"); return }
            Log.info("countdown: not confirmed — reverting \(key) to \(Int(previous))Hz")
            Store.setRefresh(previous, key)
            self.rescanTargets()
            self.reconcile(reason: "countdown revert", enforceArrangement: false)
        }
    }

    /// Panic button (⌃⌥⌘0 or menu): everything back to native immediately.
    func backToNativeNow(reason: String) {
        confirm.dismiss()
        Log.info("back to native now (\(reason))")
        for t in targets { Store.setPreset(.native, t.key); forcedNative[t.key] = nil }
        reconcile(reason: reason, enforceArrangement: false)
    }

    /// True when sharp scaling is really in place, not just requested.
    func isSharp(_ t: PhysicalDisplay) -> Bool { sessions[t.key].map { isSatisfied(t, $0) } ?? false }

    func statusLine(for t: PhysicalDisplay) -> String {
        let hz = Int(refresh(for: t))
        if let s = sessions[t.key], isSatisfied(t, s), let pt = preset(for: t).points(for: t) {
            return "Sharp \(pt.w)×\(pt.h) · \(hz)Hz"
        }
        if let why = forcedNative[t.key] { return "Native (reverted: \(why))" }
        if sessions[t.key] != nil { return "Applying…" }
        return "Native · \(hz)Hz"
    }

    // MARK: - Helpers

    static func builtInID() -> CGDirectDisplayID? {
        Displays.online().first { CGDisplayIsBuiltin($0) != 0 && CGDisplayIsActive($0) != 0 && CGDisplayMirrorsDisplay($0) == kCGNullDirectDisplay }
    }
    static func builtInRect() -> CGRect? { builtInID().map { CGDisplayBounds($0) } }

    /// The set of real screens connected (ignores our virtual ones and mirror state).
    static func topology() -> [CGDirectDisplayID] {
        Displays.online().filter { CGDisplayIsBuiltin($0) != 0 || CGDisplayVendorNumber($0) != 0 && !isOurs($0) }.sorted()
    }
    static func isOurs(_ id: CGDirectDisplayID) -> Bool { Displays.isOurs(id) }

    private func waitUntil(timeout: TimeInterval, _ cond: @escaping () -> Bool, then: @escaping (Bool) -> Void) {
        let deadline = Date().addingTimeInterval(timeout)
        func tick() {
            if cond() { then(true); return }
            if Date() > deadline { then(false); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: tick)
        }
        tick()
    }

    static func describe(_ f: CGDisplayChangeSummaryFlags) -> String {
        var parts: [String] = []
        if f.contains(.addFlag) { parts.append("added") }
        if f.contains(.removeFlag) { parts.append("removed") }
        if f.contains(.movedFlag) { parts.append("moved") }
        if f.contains(.setMainFlag) { parts.append("main") }
        if f.contains(.setModeFlag) { parts.append("mode") }
        if f.contains(.mirrorFlag) { parts.append("mirror") }
        if f.contains(.unMirrorFlag) { parts.append("unmirror") }
        if f.contains(.enabledFlag) { parts.append("enabled") }
        if f.contains(.disabledFlag) { parts.append("disabled") }
        if f.contains(.desktopShapeChangedFlag) { parts.append("shape") }
        return parts.isEmpty ? "(0x\(String(f.rawValue, radix: 16)))" : parts.joined(separator: ",")
    }
}
