import AppKit
import ApplicationServices
import CoreGraphics

/// How a given window gets raised to the front.
enum WindowRaise {
    case ax(AXUIElement)        // generic apps, current Space, via Accessibility
    case iterm(Int)             // iTerm2 window id, via AppleScript (all Spaces)
    case cgWindow(CGWindowID)   // any app, any Space, via CGWindowList + AX match
}

/// A single window belonging to some app.
struct AppWindow: Identifiable, Equatable {
    let id: String
    let title: String
    let appName: String
    let bundleID: String?
    let pid: pid_t
    let isMinimized: Bool
    let isFrontmost: Bool
    let raise: WindowRaise

    static func == (a: AppWindow, b: AppWindow) -> Bool { a.id == b.id }
}

/// All windows of one app, shown as a section in the list.
struct AppGroup: Identifiable {
    let id: String
    let appName: String
    let icon: NSImage?
    var windows: [AppWindow]
    let isFrontApp: Bool
}
