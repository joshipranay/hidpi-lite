import AppKit
import Carbon.HIToolbox

var signalSources: [DispatchSourceSignal] = []

final class AppDelegate: NSObject, NSApplicationDelegate {
    var menu: MenuController!
    var engine: Engine!

    func applicationDidFinishLaunching(_ note: Notification) {
        menu = MenuController()
        engine = Engine(menu: menu)
        menu.engine = engine
        engine.start()
        LoginItem.enableOnFirstRun()
        // Panic shortcut: Control-Option-Command-0 → native, from anywhere.
        panicKey = HotKey(keyCode: kVK_ANSI_0, modifiers: controlKey | optionKey | cmdKey) { [weak self] in
            self?.engine.backToNativeNow(reason: "shortcut ⌃⌥⌘0")
        }
        Log.info(panicKey == nil ? "hotkey: ⌃⌥⌘0 could NOT be registered (in use by another app?)" : "hotkey: ⌃⌥⌘0 registered")
    }
    var panicKey: HotKey?

    // Quitting always puts the monitor back to native (the virtual screen dies with us anyway).
    func applicationWillTerminate(_ note: Notification) {
        engine?.deactivateAll(reason: "quit")
        Log.info("HiDPI Lite quit")
    }
}

// Turn kill/logout signals into a clean quit.
for sig in [SIGTERM, SIGINT, SIGHUP] {
    signal(sig, SIG_IGN)
    let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    src.setEventHandler { NSApp.terminate(nil) }
    src.resume()
    signalSources.append(src)
}

// Only one copy may run: two copies would fight over the displays.
let lockPath = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Logs/.HiDPILite.lock").path
let lockFD = open(lockPath, O_CREAT | O_RDWR, 0o644)
if lockFD < 0 || flock(lockFD, LOCK_EX | LOCK_NB) != 0 {
    FileHandle.standardError.write("HiDPI Lite is already running.\n".data(using: .utf8)!)
    exit(0) // exit 0 on purpose: never trigger a restart loop
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // menu bar only, no Dock icon
app.run()
