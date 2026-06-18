import AppKit

let args = CommandLine.arguments

// Headless icon generation (used by build.sh; never reached in normal launch).
if let i = args.firstIndex(of: "--export-iconset") {
    _ = NSApplication.shared // init AppKit for offscreen drawing
    SquirrelIcon.exportIconset(to: i + 1 < args.count ? args[i + 1] : ".")
    exit(0)
}
if let i = args.firstIndex(of: "--export-icons") {
    _ = NSApplication.shared
    SquirrelIcon.exportPreviews(to: i + 1 < args.count ? args[i + 1] : ".")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // menu-bar only, no Dock icon
app.run()
