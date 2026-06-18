import SwiftUI

/// Observable state backing the popover: window groups, live search, keyboard selection.
final class SwitcherModel: ObservableObject {
    @Published var groups: [AppGroup] = []
    @Published var query: String = ""
    @Published var selection: Int = 0
    @Published var trusted: Bool = true
    @Published var hoverEnabled: Bool = true

    /// Groups filtered by the search query (matches window title or app name).
    var filteredGroups: [AppGroup] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return groups }
        return groups.compactMap { g in
            let ws = g.windows.filter {
                $0.title.lowercased().contains(q) || g.appName.lowercased().contains(q)
            }
            guard !ws.isEmpty else { return nil }
            return AppGroup(id: g.id, appName: g.appName, icon: g.icon, windows: ws, isFrontApp: g.isFrontApp)
        }
    }

    var flatWindows: [AppWindow] { filteredGroups.flatMap(\.windows) }

    var flatIndexByID: [String: Int] {
        var m: [String: Int] = [:]
        for (i, w) in flatWindows.enumerated() { m[w.id] = i }
        return m
    }

    var selectedWindow: AppWindow? {
        let f = flatWindows
        return f.indices.contains(selection) ? f[selection] : nil
    }

    func clampSelection() {
        let n = flatWindows.count
        selection = n == 0 ? 0 : min(max(0, selection), n - 1)
    }

    func move(_ delta: Int) {
        let n = flatWindows.count
        guard n > 0 else { return }
        selection = (selection + delta + n) % n
    }
}
