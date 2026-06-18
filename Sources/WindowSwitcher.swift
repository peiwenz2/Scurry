import AppKit
import ApplicationServices

/// Enumerates and raises windows.
///   • iTerm2 → AppleScript: sees ALL its windows across every Space/display, and
///     `select` jumps to any of them (the Accessibility API only sees the current Space).
///   • Every other regular app → the Accessibility API.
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

    // MARK: - Permission

    func isTrusted(prompt: Bool = false) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    // MARK: - Enumeration

    func fetchGroups() -> [AppGroup] {
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        var groups: [AppGroup] = []

        // iTerm2 first, via AppleScript (sees all Spaces). Falls back to AX if denied.
        let itermViaAppleScript = fetchITermGroup(frontPID: frontPID)
        if let itermViaAppleScript { groups.append(itermViaAppleScript) }

        // Everything else via the Accessibility API
        // (iTerm2 included here only if its AppleScript path failed — e.g. Automation not granted).
        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular,
                  app.processIdentifier != ownPID,
                  !app.isTerminated else { continue }
            if app.bundleIdentifier == iTermBundleID && itermViaAppleScript != nil { continue }

            let pid = app.processIdentifier
            let axApp = AXUIElementCreateApplication(pid)
            guard let axWindows = copyElements(axApp, AX.windows), !axWindows.isEmpty else { continue }

            var windows: [AppWindow] = []
            for (idx, axWin) in axWindows.enumerated() {
                let subrole = copyString(axWin, AX.subrole)
                let title = copyString(axWin, AX.title) ?? ""
                if let subrole, subrole != AX.standardWindow { continue }
                if subrole == nil && title.isEmpty { continue }
                let minimized = copyBool(axWin, AX.minimized)
                let isMain = copyBool(axWin, AX.main)
                windows.append(AppWindow(
                    id: "\(pid)-\(idx)",
                    title: title,
                    appName: app.localizedName ?? "App",
                    bundleID: app.bundleIdentifier,
                    pid: pid,
                    isMinimized: minimized,
                    isFrontmost: pid == frontPID && isMain,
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
        groups.sort(by: groupOrder)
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
