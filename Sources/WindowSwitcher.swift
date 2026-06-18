import AppKit
import ApplicationServices
import CoreGraphics

/// Private AX SPI: map an AX window element to its CGWindowID (used to raise the
/// exact window picked from the CGWindowList enumeration). Same API AltTab uses.
@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ identifier: UnsafeMutablePointer<CGWindowID>) -> AXError

/// Enumerates and raises windows.
///   • iTerm2 → AppleScript: ALL windows across every Space, exact raise.
///   • Every other app → CGWindowList (all Spaces) when Screen Recording is granted
///     (needed for window titles); otherwise falls back to the Accessibility API
///     (current Space only). Raise: activate the app + AX-match the CGWindowID.
final class WindowSwitcher {
    private let ownPID = ProcessInfo.processInfo.processIdentifier
    private let iTermBundleID = "com.googlecode.iterm2"

    private enum AX {
        static let windows = "AXWindows"
        static let title = "AXTitle"
        static let subrole = "AXSubrole"
        static let minimized = "AXMinimized"
        static let main = "AXMain"
        static let standardWindow = "AXStandardWindow"
        static let raise = "AXRaise"
    }

    // MARK: - Permissions

    func isTrusted(prompt: Bool = false) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }
    func hasScreenRecording() -> Bool { CGPreflightScreenCaptureAccess() }
    func requestScreenRecording() { _ = CGRequestScreenCaptureAccess() }

    // MARK: - Enumeration

    func fetchGroups() -> [AppGroup] {
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        var groups: [AppGroup] = []

        // iTerm2 via AppleScript (all Spaces, exact titles + raise).
        let iterm = fetchITermGroup(frontPID: frontPID)
        if let iterm { groups.append(iterm) }
        let iTermHandled = iterm != nil

        // Everything else: CGWindowList (all Spaces) if we can read titles, else AX (current Space).
        if hasScreenRecording() {
            groups.append(contentsOf: fetchCGGroups(iTermHandled: iTermHandled, frontPID: frontPID))
        } else {
            groups.append(contentsOf: fetchAXGroups(iTermHandled: iTermHandled, frontPID: frontPID))
        }
        groups.sort(by: groupOrder)
        return groups
    }

    /// All windows of all apps across every Space, via the window server. Needs Screen Recording for titles.
    private func fetchCGGroups(iTermHandled: Bool, frontPID: pid_t?) -> [AppGroup] {
        let list = (CGWindowListCopyWindowInfo([], kCGNullWindowID) as? [[String: Any]]) ?? []
        var byPID: [pid_t: [AppWindow]] = [:]
        var order: [pid_t] = []
        for w in list {
            guard (w[kCGWindowLayer as String] as? Int) == 0 else { continue }
            guard let pidNum = w[kCGWindowOwnerPID as String] as? Int else { continue }
            let pid = pid_t(pidNum)
            if pid == ownPID { continue }
            guard let app = NSRunningApplication(processIdentifier: pid),
                  app.activationPolicy == .regular, !app.isTerminated else { continue }
            if app.bundleIdentifier == iTermBundleID && iTermHandled { continue }
            let title = (w[kCGWindowName as String] as? String) ?? ""
            guard !title.isEmpty else { continue }                 // skip helper/untitled surfaces
            if let b = w[kCGWindowBounds as String] as? [String: Any],
               let h = b["Height"] as? Double, h < 80 { continue } // skip tooltips/popovers
            guard let num = w[kCGWindowNumber as String] as? Int else { continue }
            let aw = AppWindow(
                id: "cg-\(num)",
                title: title,
                appName: app.localizedName ?? "App",
                bundleID: app.bundleIdentifier,
                pid: pid,
                isMinimized: false,
                isFrontmost: pid == frontPID,
                raise: .cgWindow(CGWindowID(num)))
            if byPID[pid] == nil { order.append(pid) }
            byPID[pid, default: []].append(aw)
        }
        var groups: [AppGroup] = []
        for pid in order {
            guard let app = NSRunningApplication(processIdentifier: pid), let windows = byPID[pid] else { continue }
            groups.append(AppGroup(
                id: app.bundleIdentifier ?? "\(pid)",
                appName: app.localizedName ?? "App",
                icon: app.icon,
                windows: windows.sorted(by: windowOrder),
                isFrontApp: pid == frontPID))
        }
        return groups
    }

    /// Current-Space fallback when Screen Recording isn't granted.
    private func fetchAXGroups(iTermHandled: Bool, frontPID: pid_t?) -> [AppGroup] {
        var groups: [AppGroup] = []
        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular,
                  app.processIdentifier != ownPID,
                  !app.isTerminated else { continue }
            if app.bundleIdentifier == iTermBundleID && iTermHandled { continue }
            let pid = app.processIdentifier
            let axApp = AXUIElementCreateApplication(pid)
            guard let axWindows = copyElements(axApp, AX.windows), !axWindows.isEmpty else { continue }
            var windows: [AppWindow] = []
            for (idx, axWin) in axWindows.enumerated() {
                let subrole = copyString(axWin, AX.subrole)
                let title = copyString(axWin, AX.title) ?? ""
                if let subrole, subrole != AX.standardWindow { continue }
                if subrole == nil && title.isEmpty { continue }
                windows.append(AppWindow(
                    id: "\(pid)-\(idx)",
                    title: title,
                    appName: app.localizedName ?? "App",
                    bundleID: app.bundleIdentifier,
                    pid: pid,
                    isMinimized: copyBool(axWin, AX.minimized),
                    isFrontmost: pid == frontPID && copyBool(axWin, AX.main),
                    raise: .ax(axWin)))
            }
            guard !windows.isEmpty else { continue }
            windows.sort(by: windowOrder)
            groups.append(AppGroup(
                id: app.bundleIdentifier ?? "\(pid)",
                appName: app.localizedName ?? "App",
                icon: app.icon,
                windows: windows,
                isFrontApp: pid == frontPID))
        }
        return groups
    }

    private func fetchITermGroup(frontPID: pid_t?) -> AppGroup? {
        guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == iTermBundleID }),
              !app.isTerminated else { return nil }
        let source = """
        set TB to tab
        set LF to linefeed
        tell application id "com.googlecode.iterm2"
          set curID to -1
          try
            set curID to id of current window
          end try
          set out to ""
          repeat with w in windows
            set wid to id of w
            set isCur to "0"
            if wid = curID then set isCur to "1"
            set sName to ""
            try
              set sName to name of current session of current tab of w
            on error
              try
                set sName to name of w
              end try
            end try
            set out to out & (wid as string) & TB & isCur & TB & sName & LF
          end repeat
          return out
        end tell
        """
        guard let raw = runAppleScript(source) else { return nil }
        let pid = app.processIdentifier
        var windows: [AppWindow] = []
        for line in raw.components(separatedBy: .newlines) {
            if line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            let parts = line.components(separatedBy: "\t")
            guard parts.count >= 3, let wid = Int(parts[0]) else { continue }
            let isCur = parts[1] == "1"
            let title = parts[2...].joined(separator: "\t").trimmingCharacters(in: .whitespaces)
            windows.append(AppWindow(
                id: "iterm-\(wid)",
                title: title,
                appName: app.localizedName ?? "iTerm2",
                bundleID: iTermBundleID,
                pid: pid,
                isMinimized: false,
                isFrontmost: pid == frontPID && isCur,
                raise: .iterm(wid)))
        }
        guard !windows.isEmpty else { return nil }
        windows.sort(by: windowOrder)
        return AppGroup(id: iTermBundleID, appName: app.localizedName ?? "iTerm2",
                        icon: app.icon, windows: windows, isFrontApp: pid == frontPID)
    }

    /// Provoke the "control iTerm2" Automation prompt up front (harmless query).
    func primeITermAutomation() {
        guard NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == iTermBundleID }) else { return }
        _ = runAppleScript("tell application id \"com.googlecode.iterm2\" to count windows")
    }

    private func windowOrder(_ a: AppWindow, _ b: AppWindow) -> Bool {
        if a.isFrontmost != b.isFrontmost { return a.isFrontmost }
        if a.isMinimized != b.isMinimized { return !a.isMinimized }
        return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
    }
    private func groupOrder(_ a: AppGroup, _ b: AppGroup) -> Bool {
        if a.isFrontApp != b.isFrontApp { return a.isFrontApp }
        if a.windows.count != b.windows.count { return a.windows.count > b.windows.count }
        return a.appName.localizedCaseInsensitiveCompare(b.appName) == .orderedAscending
    }

    // MARK: - Activation

    func activate(_ window: AppWindow) {
        switch window.raise {
        case .ax(let ax):
            if window.isMinimized {
                AXUIElementSetAttributeValue(ax, AX.minimized as CFString, kCFBooleanFalse)
            }
            AXUIElementSetAttributeValue(ax, AX.main as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(ax, AX.raise as CFString)
            NSRunningApplication(processIdentifier: window.pid)?
                .activate(options: [.activateIgnoringOtherApps])

        case .iterm(let wid):
            _ = runAppleScript("""
            tell application id "com.googlecode.iterm2"
              activate
              try
                tell window id \(wid) to select
              end try
            end tell
            """)

        case .cgWindow(let wid):
            NSRunningApplication(processIdentifier: window.pid)?
                .activate(options: [.activateIgnoringOtherApps])
            // Raise the exact window if it's reachable via AX (current Space after activate).
            let axApp = AXUIElementCreateApplication(window.pid)
            if let axWindows = copyElements(axApp, AX.windows) {
                for axWin in axWindows {
                    var wmid: CGWindowID = 0
                    if _AXUIElementGetWindow(axWin, &wmid) == .success, wmid == wid {
                        AXUIElementSetAttributeValue(axWin, AX.minimized as CFString, kCFBooleanFalse)
                        AXUIElementSetAttributeValue(axWin, AX.main as CFString, kCFBooleanTrue)
                        AXUIElementPerformAction(axWin, AX.raise as CFString)
                        break
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private func runAppleScript(_ source: String) -> String? {
        var err: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let desc = script.executeAndReturnError(&err)
        if err != nil { return nil }
        return desc.stringValue
    }

    private func copyElements(_ el: AXUIElement, _ attr: String) -> [AXUIElement]? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &ref) == .success else { return nil }
        return ref as? [AXUIElement]
    }
    private func copyString(_ el: AXUIElement, _ attr: String) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &ref) == .success else { return nil }
        return ref as? String
    }
    private func copyBool(_ el: AXUIElement, _ attr: String) -> Bool {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &ref) == .success, let v = ref else { return false }
        if CFGetTypeID(v) == CFBooleanGetTypeID() { return CFBooleanGetValue((v as! CFBoolean)) }
        return (v as? NSNumber)?.boolValue ?? false
    }
}
