import AppKit
import ApplicationServices

/// Enumerates and raises windows across every regular app, via the Accessibility API.
/// One permission (Accessibility) covers all apps — iTerm2, VSCode, browsers, anything.
final class WindowSwitcher {
    private let ownPID = ProcessInfo.processInfo.processIdentifier

    // AX attribute / action names (stable public strings).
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

    /// Is this process trusted for Accessibility? Pass prompt:true to show the system prompt.
    func isTrusted(prompt: Bool = false) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    // MARK: - Enumeration

    func fetchGroups() -> [AppGroup] {
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        var groups: [AppGroup] = []

        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular,
                  app.processIdentifier != ownPID,
                  !app.isTerminated else { continue }

            let pid = app.processIdentifier
            let axApp = AXUIElementCreateApplication(pid)
            guard let axWindows = copyElements(axApp, AX.windows), !axWindows.isEmpty else { continue }

            var windows: [AppWindow] = []
            for (idx, axWin) in axWindows.enumerated() {
                let subrole = copyString(axWin, AX.subrole)
                let title = copyString(axWin, AX.title) ?? ""
                if let subrole, subrole != AX.standardWindow { continue }   // skip sheets/dialogs/panels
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
                    ax: axWin))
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
        if window.isMinimized {
            AXUIElementSetAttributeValue(window.ax, AX.minimized as CFString, kCFBooleanFalse)
        }
        AXUIElementSetAttributeValue(window.ax, AX.main as CFString, kCFBooleanTrue)
        AXUIElementPerformAction(window.ax, AX.raise as CFString)
        NSRunningApplication(processIdentifier: window.pid)?
            .activate(options: [.activateIgnoringOtherApps])
    }

    // MARK: - AX value helpers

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
