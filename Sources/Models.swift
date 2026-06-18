import AppKit
import ApplicationServices

/// A single window belonging to some app.
struct AppWindow: Identifiable, Equatable {
    let id: String          // "<pid>-<index>", stable within one snapshot
    let title: String
    let appName: String
    let bundleID: String?
    let pid: pid_t
    let isMinimized: Bool
    let isFrontmost: Bool    // app is frontmost AND this is its main window
    let ax: AXUIElement      // live handle used to raise the window

    static func == (a: AppWindow, b: AppWindow) -> Bool { a.id == b.id }
}

/// All windows of one app, shown as a section in the list.
struct AppGroup: Identifiable {
    let id: String           // bundle id (or pid fallback)
    let appName: String
    let icon: NSImage?
    var windows: [AppWindow]
    let isFrontApp: Bool
}
