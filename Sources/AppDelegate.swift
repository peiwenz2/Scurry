import AppKit
import SwiftUI
import Carbon.HIToolbox

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private let model = SwitcherModel()
    private let switcher = WindowSwitcher()
    private let hotkey = Hotkey()

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var showTimer: Timer?
    private var closeTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = SquirrelIcon.menuBarImage()
            button.target = self
            button.action = #selector(iconClicked)
        }

        popover.behavior = .transient
        popover.animates = true
        let view = PopoverView(
            model: model,
            onPick: { [weak self] w in self?.pick(w) },
            onClose: { [weak self] in self?.closePopover() },
            onQuit: { NSApp.terminate(nil) },
            onOpenSettings: { Self.openAccessibilitySettings() },
            onRecheck: { [weak self] in self?.refresh() })
        let host = NSHostingController(rootView: view)
        if #available(macOS 13.0, *) { host.sizingOptions = [.preferredContentSize] }
        popover.contentViewController = host

        installHoverMonitors()

        // Global hotkey: ⌥Space pops the switcher (keyboard-only switching).
        hotkey.register(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey)) { [weak self] in
            self?.toggleFromHotkey()
        }

        _ = switcher.isTrusted(prompt: true) // nudge the Accessibility prompt on first launch
        switcher.requestScreenRecording()    // for all-app, all-Space window titles
        // Provoke the "control iTerm2" prompt up front so all iTerm windows can load.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.switcher.primeITermAutomation()
        }
    }

    // MARK: - Actions

    @objc private func iconClicked() {
        popover.isShown ? closePopover() : showPopover()
    }

    private func toggleFromHotkey() {
        popover.isShown ? closePopover() : showPopover()
    }

    private func pick(_ window: AppWindow) {
        closePopover()
        switcher.activate(window)
    }

    private func refresh() {
        model.trusted = switcher.isTrusted(prompt: false)
        model.groups = model.trusted ? switcher.fetchGroups() : []
        model.clampSelection()
    }

    // MARK: - Popover

    private func showPopover() {
        guard let button = statusItem.button else { return }
        model.query = ""
        model.selection = 0
        refresh()
        guard !popover.isShown else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func closePopover() {
        showTimer?.invalidate(); showTimer = nil
        if popover.isShown { popover.performClose(nil) }
    }

    // MARK: - Hover (open on brush, close when the cursor leaves icon + popover)

    private func installHoverMonitors() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            self?.evaluateHover()
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            self?.evaluateHover(); return event
        }
    }

    private func iconScreenFrame() -> NSRect? {
        guard let button = statusItem.button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }
    private func popoverScreenFrame() -> NSRect? {
        popover.contentViewController?.view.window?.frame
    }

    private func evaluateHover() {
        guard model.hoverEnabled else { return }
        let mouse = NSEvent.mouseLocation
        guard let icon = iconScreenFrame() else { return }
        let overIcon = icon.insetBy(dx: -4, dy: -4).contains(mouse)
        let overPopover = popoverScreenFrame()?.contains(mouse) ?? false

        if overIcon {
            closeTimer?.invalidate(); closeTimer = nil
            if !popover.isShown, showTimer == nil {
                showTimer = Timer.scheduledTimer(withTimeInterval: 0.16, repeats: false) { [weak self] _ in
                    self?.showTimer = nil
                    guard let self,
                          let f = self.iconScreenFrame(),
                          f.insetBy(dx: -4, dy: -4).contains(NSEvent.mouseLocation) else { return }
                    self.showPopover()
                }
            }
        } else {
            showTimer?.invalidate(); showTimer = nil
            if popover.isShown, !overPopover, closeTimer == nil {
                closeTimer = Timer.scheduledTimer(withTimeInterval: 0.28, repeats: false) { [weak self] _ in
                    self?.closeTimer = nil
                    guard let self else { return }
                    let m = NSEvent.mouseLocation
                    let overI = self.iconScreenFrame()?.insetBy(dx: -4, dy: -4).contains(m) ?? false
                    let overP = self.popoverScreenFrame()?.contains(m) ?? false
                    if !overI && !overP { self.closePopover() }
                }
            }
        }
    }

    // MARK: - Settings

    static func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }
}
