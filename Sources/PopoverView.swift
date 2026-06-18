import SwiftUI

/// The popover: a search box + window list grouped by app, with keyboard + click switching.
struct PopoverView: View {
    @ObservedObject var model: SwitcherModel
    let onPick: (AppWindow) -> Void
    let onClose: () -> Void
    let onQuit: () -> Void
    let onOpenSettings: () -> Void
    let onRecheck: () -> Void

    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            if !model.trusted {
                onboarding
            } else {
                searchBar
                Divider()
                content
                Divider()
                footer
            }
        }
        .frame(width: 380)
    }

    // MARK: search

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.secondary)
            TextField("Search windows…", text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($searchFocused)
                .onKeyPress(.downArrow) { model.move(1); return .handled }
                .onKeyPress(.upArrow) { model.move(-1); return .handled }
                .onKeyPress(.return) { if let w = model.selectedWindow { onPick(w) }; return .handled }
                .onKeyPress(.escape) { onClose(); return .handled }
            if !model.query.isEmpty {
                Button { model.query = ""; model.clampSelection() } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .onAppear { searchFocused = true }
        .onChange(of: model.query) { model.clampSelection() }
    }

    // MARK: list

    private var content: some View {
        Group {
            if model.flatWindows.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(model.filteredGroups) { group in section(group) }
                    }
                    .padding(.horizontal, 8).padding(.vertical, 8)
                }
                .frame(height: contentHeight)
            }
        }
    }

    private var contentHeight: CGFloat {
        var h: CGFloat = 16
        for g in model.filteredGroups { h += 26 + CGFloat(g.windows.count) * 32 }
        return min(h, 460)
    }

    private func section(_ group: AppGroup) -> some View {
        let idx = model.flatIndexByID
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 7) {
                if let icon = group.icon {
                    Image(nsImage: icon).resizable().frame(width: 16, height: 16)
                }
                Text(group.appName)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                if group.isFrontApp {
                    Text("active")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Color.accentColor.opacity(0.15))
                        .foregroundStyle(Color.accentColor)
                        .clipShape(Capsule())
                }
                Spacer()
                Text("\(group.windows.count)")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 6)
            ForEach(group.windows) { w in
                WindowRow(window: w, selected: idx[w.id] == model.selection) { onPick(w) }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 22)).foregroundStyle(.tertiary)
            Text(model.query.isEmpty ? "No windows found" : "No matches for “\(model.query)”")
                .font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 40)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Text("↩ switch   ·   ↑↓ move")
                .font(.system(size: 10)).foregroundStyle(.tertiary)
            Spacer()
            Button { model.hoverEnabled.toggle() } label: {
                Label(model.hoverEnabled ? "Hover On" : "Hover Off",
                      systemImage: model.hoverEnabled ? "cursorarrow.rays" : "cursorarrow")
                    .font(.system(size: 10, weight: .medium))
            }
            .buttonStyle(.plain)
            .foregroundStyle(model.hoverEnabled ? Color.accentColor : .secondary)
            Button(action: onQuit) {
                Label("Quit", systemImage: "power").font(.system(size: 10, weight: .medium))
            }
            .buttonStyle(.plain).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    // MARK: onboarding (no Accessibility permission yet)

    private var onboarding: some View {
        VStack(spacing: 12) {
            Image(nsImage: SquirrelIcon.image(size: 46, color: .controlAccentColor))
            Text("Scurry needs Accessibility access")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
            Text("It reads window titles and switches to the one\nyou pick. Nothing ever leaves your Mac.")
                .font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button(action: onOpenSettings) {
                Text("Open Accessibility Settings").font(.system(size: 12, weight: .medium))
            }.buttonStyle(.borderedProminent)
            Button(action: onRecheck) {
                Text("I’ve enabled it — recheck").font(.system(size: 11))
            }.buttonStyle(.plain).foregroundStyle(.secondary)
            Button(action: onQuit) {
                Text("Quit Scurry").font(.system(size: 11))
            }.buttonStyle(.plain).foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 24).padding(.horizontal, 20)
    }
}

/// One window row: icon + title + state chips, with hover + keyboard-selection highlight.
private struct WindowRow: View {
    let window: AppWindow
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: window.isMinimized ? "minus.rectangle" : "macwindow")
                    .font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 16)
                Text(window.title.isEmpty ? "Untitled" : window.title)
                    .font(.system(size: 12.5, weight: window.isFrontmost ? .semibold : .regular))
                    .lineLimit(1).truncationMode(.middle)
                    .foregroundStyle(.primary)
                Spacer(minLength: 6)
                if window.isMinimized { tag("min") }
                if window.isFrontmost { tag("current", accent: true) }
            }
            .padding(.vertical, 6).padding(.horizontal, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }

    private var background: Color {
        if selected { return Color.accentColor.opacity(0.22) }
        if hovering { return Color.primary.opacity(0.08) }
        return .clear
    }

    private func tag(_ t: String, accent: Bool = false) -> some View {
        Text(t)
            .font(.system(size: 9, weight: .medium, design: .rounded))
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background((accent ? Color.accentColor : Color.secondary).opacity(0.16))
            .foregroundStyle(accent ? Color.accentColor : Color.secondary)
            .clipShape(Capsule())
    }
}
