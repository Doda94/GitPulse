import AppKit
import SwiftUI

struct PopoverView: View {
    @EnvironmentObject var store: AppStore
    @AppStorage(Prefs.layoutKey) private var layoutRaw = ListLayout.tabs.rawValue
    @AppStorage(Prefs.groupingKey) private var groupingRaw = Grouping.date.rawValue

    @State private var tab: PopoverTab = Demo.initialTab
    @State private var showSettings = Demo.startInSettings
    @State private var query = ""
    @State private var repoFilter: Set<String> = []
    @State private var hideDrafts = false
    @State private var collapsed: Set<PopoverTab> = []
    @State private var selection: String?
    @FocusState private var searchFocused: Bool
    @StateObject private var keys = KeyMonitor()

    private var layout: ListLayout { ListLayout(rawValue: layoutRaw) ?? .tabs }
    private var grouping: Grouping { Grouping(rawValue: groupingRaw) ?? .date }

    var body: some View {
        VStack(spacing: 0) {
            header
            if !showSettings {
                if let e = store.error {
                    ErrorBanner(error: e)
                } else if let w = store.graphQLWarning {
                    Text(w)
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 6)
                }
                searchRow
            }
            Divider().opacity(0.6)
            ZStack(alignment: .bottom) {
                if showSettings {
                    SettingsView()
                } else {
                    list
                    if layout == .tabs {
                        GlassTabBar(tab: $tab, counts: counts)
                            .padding(.bottom, 12)
                            .onChange(of: tab) { _ in selection = nil }
                    }
                }
                if let t = store.toast {
                    ToastView(toast: t)
                        .padding(.bottom, layout == .tabs && !showSettings ? 62 : 14)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .id(t.id)
                }
            }
            .frame(maxHeight: .infinity)
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: store.toast)
        }
        .frame(width: 400, height: 584)
        .onAppear {
            store.popoverOpened()
            store.refreshOnOpen()
            keys.start(handleKey)
            if let i = Demo.selectIndex, visibleRows.indices.contains(i) { selection = visibleRows[i].id }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            store.popoverOpened()
            store.refreshOnOpen()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            store.popoverClosed()
            selection = nil
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            if showSettings {
                Button {
                    showSettings = false
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "chevron.left")
                        Text("Done")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .glassCapsule(interactive: true)
                .keyboardShortcut(.cancelAction)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(showSettings ? "Settings" : "GitPulse")
                    .font(.system(size: 15.5, weight: .bold))
                subtitle
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if !showSettings {
                Group {
                    if store.isRefreshing {
                        ProgressView().controlSize(.small).frame(width: 30, height: 30).glassCircle(interactive: false)
                    } else {
                        GlassIconButton(systemImage: "arrow.clockwise", help: "Refresh (⌘R)") { store.refreshNow() }
                    }
                }
                moreMenu
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    @ViewBuilder private var subtitle: some View {
        if showSettings {
            Text("Changes apply right away")
        } else {
            let who = store.login.map { " · @\($0)" } ?? ""
            if let t = store.lastUpdated {
                Text("Updated ") + Text(t, style: .relative) + Text(" ago\(who)")
            } else {
                Text("Loading…")
            }
        }
    }

    private var moreMenu: some View {
        Menu {
            Button("Open GitHub notifications") { store.openGitHubNotifications() }
            Button("Refresh now") { store.refreshNow() }
            Divider()
            Button("Settings…") { showSettings = true }
            Divider()
            Button("Quit GitPulse") { store.quit() }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 30, height: 30)
                .contentShape(Circle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: 30, height: 30)
        .glassCircle()
        .help("More")
    }

    // MARK: Search and filter

    private var searchRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search titles, repos, people", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .focused($searchFocused)
                    .onChange(of: query) { _ in selection = nil }
                if query.isEmpty {
                    Text("⌘F")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 5)
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.primary.opacity(0.15)))
                } else {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                        .buttonStyle(.plain)
                        .help("Clear search")
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, 8)
            .frame(height: 32)
            .glassCapsule()

            filterMenu
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }

    private var allRepos: [String] {
        let repos = store.notifications.map(\.repository.fullName) + store.reviewRequests.map(\.repo) + store.myPRs.map(\.repo)
        return Array(Set(repos)).sorted()
    }

    private var filterActive: Bool { !repoFilter.isEmpty || hideDrafts }

    private var filterMenu: some View {
        Menu {
            Section("Repositories") {
                ForEach(allRepos, id: \.self) { r in
                    Toggle(r, isOn: Binding(
                        get: { repoFilter.contains(r) },
                        set: { on in if on { repoFilter.insert(r) } else { repoFilter.remove(r) } }))
                }
            }
            Divider()
            Toggle("Hide drafts", isOn: $hideDrafts)
            Button("Clear filters") { clearFilters() }.disabled(!filterActive)
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 30, height: 30)
                .contentShape(Circle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: 32, height: 32)
        .glassCircle()
        .overlay(alignment: .topTrailing) {
            if filterActive {
                Circle().fill(Color.accentColor).frame(width: 8, height: 8).offset(x: -3, y: 3)
            }
        }
        .help("Filter")
    }

    private func clearFilters() {
        query = ""
        repoFilter = []
        hideDrafts = false
    }

    private func matches(title: String, repo: String, people: [String?], number: Int?, draft: Bool) -> Bool {
        if !repoFilter.isEmpty && !repoFilter.contains(repo) { return false }
        if hideDrafts && draft { return false }
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return true }
        let hay = ([title, repo, number.map { "#\($0)" }] + people).compactMap { $0 }.joined(separator: " ").lowercased()
        return hay.contains(q)
    }

    // MARK: Rows

    private func rows(_ t: PopoverTab) -> [RowItem] {
        switch t {
        case .inbox:
            return store.notifications
                .filter { matches(title: $0.subject.title, repo: $0.repository.fullName, people: [$0.reasonLabel], number: $0.number, draft: false) }
                .map(RowItem.inbox)
        case .reviews:
            return store.reviewRequests
                .filter { matches(title: $0.title, repo: $0.repo, people: [$0.authorLogin], number: $0.number, draft: $0.isDraft) }
                .sorted { $0.createdAt > $1.createdAt }
                .map(RowItem.review)
        case .myPRs:
            return store.myPRs
                .filter { matches(title: $0.title, repo: $0.repo, people: $0.reviewers.map(\.login), number: $0.number, draft: $0.isDraft) }
                .sorted { $0.updatedAt > $1.updatedAt }
                .map(RowItem.mine)
        }
    }

    private var counts: [PopoverTab: Int] {
        Dictionary(uniqueKeysWithValues: PopoverTab.allCases.map { ($0, rows($0).count) })
    }

    /// Sections in display order, used for both drawing and keyboard navigation.
    private var sections: [(tab: PopoverTab, groups: [RowGroup])] {
        switch layout {
        case .tabs:
            return [(tab, RowGroup.make(rows(tab), by: grouping, keyPrefix: tab.rawValue))]
        case .unified:
            return [PopoverTab.reviews, .myPRs, .inbox].map { t in
                (t, RowGroup.make(rows(t), by: t == .inbox ? grouping : .none, keyPrefix: t.rawValue))
            }
        }
    }

    private var visibleRows: [RowItem] {
        sections.filter { layout == .tabs || !collapsed.contains($0.tab) }
            .flatMap { $0.groups.flatMap(\.rows) }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(sections, id: \.tab) { section in
                        if layout == .unified {
                            unifiedHeader(section.tab, count: section.groups.reduce(0) { $0 + $1.rows.count })
                        }
                        if layout == .tabs || !collapsed.contains(section.tab) {
                            sectionBody(section.tab, groups: section.groups)
                        }
                    }
                }
                .padding(.top, 2)
                .padding(.bottom, layout == .tabs ? 70 : 14)
            }
            .animation(nil, value: tab)
            .onChange(of: selection) { id in
                guard let id else { return }
                withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(id) }
            }
        }
    }

    @ViewBuilder
    private func sectionBody(_ t: PopoverTab, groups: [RowGroup]) -> some View {
        if groups.isEmpty {
            emptyState(t)
        } else {
            ForEach(Array(groups.enumerated()), id: \.element.id) { i, g in
                let inboxTabHeader = layout == .tabs && t == .inbox && i == 0
                if let title = g.title {
                    GroupHeader(title: title) { if inboxTabHeader { MarkAllReadButton() } }
                } else if inboxTabHeader {
                    GroupHeader(title: "\(g.rows.count) unread") { MarkAllReadButton() }
                }
                ForEach(g.rows) { item in
                    ItemRow(item: item, isSelected: selection == item.id).id(item.id)
                }
            }
        }
    }

    private func unifiedHeader(_ t: PopoverTab, count: Int) -> some View {
        let isCollapsed = collapsed.contains(t)
        return HStack(spacing: 6) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if isCollapsed { collapsed.remove(t) } else { collapsed.insert(t) }
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isCollapsed ? 0 : 90))
                    Image(systemName: t.symbol).foregroundStyle(.secondary)
                    Text(t.sectionTitle).font(.system(size: 13.5, weight: .semibold))
                    CountPill(count: count)
                    Spacer()
                }
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if t == .inbox && count > 0 && !isCollapsed { MarkAllReadButton() }
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.top, 8)
    }

    @ViewBuilder
    private func emptyState(_ t: PopoverTab) -> some View {
        let filtered = !query.isEmpty || filterActive
        if layout == .unified {
            Text(filtered ? "No matches" : emptyText(t).title)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .padding(.leading, 40)
                .padding(.vertical, 6)
        } else if filtered {
            EmptyState(icon: "magnifyingglass", title: "No matches",
                       subtitle: "Nothing in \(t.title) matches your search or filters.",
                       actionTitle: "Clear filters", action: clearFilters)
        } else {
            let e = emptyText(t)
            EmptyState(icon: e.icon, title: e.title, subtitle: e.subtitle)
        }
    }

    private func emptyText(_ t: PopoverTab) -> (icon: String, title: String, subtitle: String) {
        switch t {
        case .inbox: return ("checkmark.seal", "All caught up", "New notifications land here and in the menu bar.")
        case .reviews: return ("eye", "No reviews requested", "Requests to you or your teams show up here.")
        case .myPRs: return ("arrow.triangle.pull", "No open pull requests", "Your PRs show up here with CI and review status.")
        }
    }

    // MARK: Keyboard

    private func handleKey(_ event: NSEvent) -> Bool {
        guard event.window != nil, event.window?.isKeyWindow == true else { return false }
        let cmd = event.modifierFlags.contains(.command)
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let editing = event.window?.firstResponder is NSTextView

        if cmd {
            switch chars {
            case "f": showSettings = false; searchFocused = true; return true
            case ",": showSettings = true; return true
            case "r": store.refreshNow(); return true
            case "1", "2", "3":
                guard layout == .tabs, let i = Int(chars) else { return false }
                tab = PopoverTab.allCases[i - 1]
                return true
            default: return false
            }
        }
        if showSettings { return false }

        switch event.keyCode {
        case 125: moveSelection(1); return true   // down
        case 126: moveSelection(-1); return true  // up
        case 36, 76:                              // return
            guard let item = selectedItem else { return false }
            open(item)
            return true
        case 53:                                  // escape
            if selection != nil { selection = nil; return true }
            if !query.isEmpty { query = ""; return true }
            if searchFocused { searchFocused = false; return true }
            return false
        default:
            break
        }
        if chars == "e", !editing, let item = selectedItem, case .inbox(let n) = item {
            let next = neighbour(of: item.id)
            store.markRead(n)
            selection = next
            return true
        }
        return false
    }

    private var selectedItem: RowItem? {
        guard let selection else { return nil }
        return visibleRows.first { $0.id == selection }
    }

    private func moveSelection(_ d: Int) {
        let ids = visibleRows.map(\.id)
        guard !ids.isEmpty else { return }
        if searchFocused { searchFocused = false }
        if let cur = selection, let i = ids.firstIndex(of: cur) {
            selection = ids[max(0, min(ids.count - 1, i + d))]
        } else {
            selection = d > 0 ? ids.first : ids.last
        }
    }

    private func neighbour(of id: String) -> String? {
        let ids = visibleRows.map(\.id)
        guard let i = ids.firstIndex(of: id) else { return nil }
        return i + 1 < ids.count ? ids[i + 1] : (i > 0 ? ids[i - 1] : nil)
    }

    private func open(_ item: RowItem) {
        switch item {
        case .inbox(let n): selection = neighbour(of: item.id); store.open(n)
        case .review(let p), .mine(let p): store.open(p)
        }
    }
}

// MARK: - Tab bar

struct GlassTabBar: View {
    @Binding var tab: PopoverTab
    let counts: [PopoverTab: Int]
    @Namespace private var lens
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 2) {
            ForEach(PopoverTab.allCases) { t in
                let selected = t == tab
                Button {
                    // Only the highlight slides; the list swaps instantly (see `.animation(nil, value: tab)`).
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.9)) { tab = t }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: t.symbol)
                        Text(t.title)
                        CountPill(count: counts[t] ?? 0, highlighted: selected)
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background {
                        if selected {
                            Capsule()
                                .fill(Color.white.opacity(scheme == .dark ? 0.16 : 0.9))
                                .shadow(color: .black.opacity(0.12), radius: 5, y: 1)
                                .matchedGeometryEffect(id: "lens", in: lens)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .glassCapsule()
    }
}

// MARK: - Error banner

struct ErrorBanner: View {
    @EnvironmentObject var store: AppStore
    let error: AppErrorState

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.system(size: 14))
            Text(error.message)
                .font(.system(size: 12.5))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let title = error.actionTitle, let url = error.actionURL {
                Button(title) { store.openURL(url) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
        }
        .padding(10)
        .glassRounded(14, tint: .orange)
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }
}
