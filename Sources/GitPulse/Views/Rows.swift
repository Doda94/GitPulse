import SwiftUI

// MARK: - List model

enum PopoverTab: String, CaseIterable, Hashable, Identifiable {
    case inbox, reviews, myPRs
    var id: String { rawValue }

    var title: String {
        switch self {
        case .inbox: return "Inbox"
        case .reviews: return "Reviews"
        case .myPRs: return "My PRs"
        }
    }

    var sectionTitle: String {
        switch self {
        case .inbox: return "Inbox"
        case .reviews: return "Needs your review"
        case .myPRs: return "Your pull requests"
        }
    }

    var symbol: String {
        switch self {
        case .inbox: return "tray"
        case .reviews: return "eye"
        case .myPRs: return "arrow.triangle.pull"
        }
    }
}

enum RowItem: Identifiable {
    case inbox(GHNotification)
    case review(PullRequest)
    case mine(PullRequest)

    var id: String {
        switch self {
        case .inbox(let n): return "n-" + n.id
        case .review(let p): return "r-" + p.id
        case .mine(let p): return "m-" + p.id
        }
    }

    var date: Date {
        switch self {
        case .inbox(let n): return n.updatedDate
        case .review(let p): return p.createdAt
        case .mine(let p): return p.updatedAt
        }
    }

    var repo: String {
        switch self {
        case .inbox(let n): return n.repository.fullName
        case .review(let p), .mine(let p): return p.repo
        }
    }

    var url: URL {
        switch self {
        case .inbox(let n): return n.webURL
        case .review(let p), .mine(let p): return p.url
        }
    }
}

struct RowGroup: Identifiable {
    let id: String
    let title: String?
    let rows: [RowItem]

    static func make(_ rows: [RowItem], by grouping: Grouping, keyPrefix: String) -> [RowGroup] {
        guard grouping != .none, !rows.isEmpty else {
            return rows.isEmpty ? [] : [RowGroup(id: keyPrefix, title: nil, rows: rows)]
        }
        var order: [String] = []
        var buckets: [String: [RowItem]] = [:]
        for r in rows {
            let key = grouping == .repo ? r.repo : dayBucket(r.date)
            if buckets[key] == nil { order.append(key) }
            buckets[key, default: []].append(r)
        }
        if grouping == .date {
            let rank = ["Today", "Yesterday", "This week", "Older"]
            order.sort { (rank.firstIndex(of: $0) ?? 9) < (rank.firstIndex(of: $1) ?? 9) }
        }
        return order.map { RowGroup(id: keyPrefix + "-" + $0, title: $0, rows: buckets[$0]!) }
    }

    private static func dayBucket(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Today" }
        if cal.isDateInYesterday(d) { return "Yesterday" }
        if let days = cal.dateComponents([.day], from: d, to: Date()).day, days < 7 { return "This week" }
        return "Older"
    }
}

/// Dispatches to the row view for each kind of item.
struct ItemRow: View {
    let item: RowItem
    let isSelected: Bool

    var body: some View {
        switch item {
        case .inbox(let n): InboxRow(n: n, isSelected: isSelected)
        case .review(let p): ReviewRow(pr: p, isSelected: isSelected)
        case .mine(let p): MyPRRow(pr: p, isSelected: isSelected)
        }
    }
}

// MARK: - Inbox

struct InboxRow: View {
    @EnvironmentObject var store: AppStore
    @AppStorage(Prefs.densityKey) private var density = RowDensity.comfortable.rawValue
    let n: GHNotification
    let isSelected: Bool

    var body: some View {
        let compact = density == RowDensity.compact.rawValue
        HoverRow(isSelected: isSelected, isNew: store.isNew(n), action: { store.open(n) }) {
            HStack(alignment: compact ? .center : .top, spacing: compact ? 9 : 11) {
                if compact {
                    Image(systemName: n.iconName).foregroundStyle(n.typeColor).frame(width: 18)
                } else {
                    Avatar(url: n.ownerAvatarURL, name: n.ownerName, size: 32, square: true)
                        .overlay(alignment: .bottomTrailing) {
                            CornerBadge(systemImage: n.iconName, color: n.typeColor).offset(x: 6, y: 5)
                        }
                }
                VStack(alignment: .leading, spacing: compact ? 0 : 2) {
                    RowTitle(title: n.subject.title, date: n.updatedDate)
                    RowMeta(text: meta)
                }
            }
        } actions: {
            QuickAction(title: "Mark as read", systemImage: "checkmark", help: "Mark as read (E)") { store.markRead(n) }
            QuickAction(title: "Copy link", systemImage: "link", help: "Copy link") { store.copyLink(n.webURL) }
            QuickAction(title: "Open on GitHub", systemImage: "arrow.up.right", help: "Open on GitHub (↩)") { store.open(n) }
        }
        .contextMenu {
            Button("Open on GitHub") { store.open(n) }
            Button("Open without marking read") { store.openURL(n.webURL) }
            Button("Mark as read") { store.markRead(n) }
            Divider()
            Button("Copy link") { store.copyLink(n.webURL) }
        }
    }

    private var meta: Text {
        let repo = Text(n.repository.fullName + (n.number.map { " #\($0)" } ?? "") + " · ")
        let reason = Text(n.reasonLabel)
        return n.isDirect ? repo + reason.foregroundColor(.accentColor).bold() : repo + reason
    }
}

// MARK: - Reviews

struct ReviewRow: View {
    @EnvironmentObject var store: AppStore
    @AppStorage(Prefs.densityKey) private var density = RowDensity.comfortable.rawValue
    let pr: PullRequest
    let isSelected: Bool

    var body: some View {
        let compact = density == RowDensity.compact.rawValue
        let color: Color = pr.isDraft ? .gray : .green
        HoverRow(isSelected: isSelected, isNew: store.isNew(pr), action: { store.open(pr) }) {
            HStack(alignment: compact ? .center : .top, spacing: compact ? 9 : 11) {
                if compact {
                    Image(systemName: "arrow.triangle.pull").foregroundStyle(color).frame(width: 18)
                } else {
                    Avatar(url: pr.authorAvatarURL, name: pr.authorLogin ?? "?", size: 32)
                        .overlay(alignment: .bottomTrailing) {
                            CornerBadge(systemImage: "arrow.triangle.pull", color: color).offset(x: 6, y: 5)
                        }
                }
                VStack(alignment: .leading, spacing: compact ? 0 : 2) {
                    RowTitle(title: pr.title, date: pr.createdAt)
                    RowMeta(text: Text("\(pr.reference) · by \(pr.authorLogin ?? "?")"))
                    chips.padding(.top, compact ? 2 : 4)
                }
            }
        } actions: {
            QuickAction(title: "Copy link", systemImage: "link", help: "Copy link") { store.copyLink(pr.url) }
            QuickAction(title: "Open on GitHub", systemImage: "arrow.up.right", help: "Open on GitHub (↩)") { store.open(pr) }
        }
        .contextMenu {
            Button("Open on GitHub") { store.open(pr) }
            Divider()
            Button("Copy link") { store.copyLink(pr.url) }
        }
    }

    @ViewBuilder private var chips: some View {
        let waitingDays = Calendar.current.dateComponents([.day], from: pr.createdAt, to: Date()).day ?? 0
        HStack(spacing: 5) {
            if pr.isDraft { Chip(text: "Draft", color: .gray) }
            if waitingDays >= 2 { Chip(text: "Waiting \(waitingDays)d", color: .orange, systemImage: "clock") }
            if let a = pr.additions, let d = pr.deletions {
                (Text("+\(a)").foregroundColor(.green) + Text(" −\(d)").foregroundColor(.red))
                    .font(.system(size: 11.5, weight: .semibold))
                    .monospacedDigit()
                    .padding(.horizontal, 3)
            }
        }
    }
}

// MARK: - My PRs

struct MyPRRow: View {
    @EnvironmentObject var store: AppStore
    @AppStorage(Prefs.densityKey) private var density = RowDensity.comfortable.rawValue
    let pr: PullRequest
    let isSelected: Bool

    var body: some View {
        let compact = density == RowDensity.compact.rawValue
        let color: Color = pr.isDraft ? .gray : .green
        HoverRow(isSelected: isSelected, action: { store.open(pr) }) {
            HStack(alignment: compact ? .center : .top, spacing: compact ? 9 : 11) {
                Image(systemName: "arrow.triangle.pull")
                    .font(.system(size: compact ? 13 : 15, weight: .semibold))
                    .foregroundStyle(color)
                    .frame(width: compact ? 18 : 32, height: compact ? 18 : 32)
                    .background(Circle().fill(color.opacity(compact ? 0 : 0.15)))
                VStack(alignment: .leading, spacing: compact ? 0 : 2) {
                    RowTitle(title: pr.title, date: pr.updatedAt)
                    RowMeta(text: Text(pr.reference))
                    HStack(spacing: 5) {
                        if pr.isDraft { Chip(text: "Draft", color: .gray) }
                        ciChip
                        decisionChip
                        Spacer(minLength: 6)
                        reviewers
                    }
                    .padding(.top, compact ? 2 : 4)
                }
            }
        } actions: {
            QuickAction(title: "Copy link", systemImage: "link", help: "Copy link") { store.copyLink(pr.url) }
            QuickAction(title: "Open on GitHub", systemImage: "arrow.up.right", help: "Open on GitHub (↩)") { store.open(pr) }
        }
        .contextMenu {
            Button("Open on GitHub") { store.open(pr) }
            Divider()
            Button("Copy link") { store.copyLink(pr.url) }
        }
    }

    @ViewBuilder private var ciChip: some View {
        switch pr.ci {
        case .success: Chip(text: "Checks passed", color: .green, systemImage: "checkmark.circle")
        case .failure: Chip(text: "Checks failing", color: .red, systemImage: "xmark.circle")
        case .pending: Chip(text: "Checks running", color: .orange, spinning: true)
        case nil: EmptyView()
        }
    }

    @ViewBuilder private var decisionChip: some View {
        switch pr.reviewDecision {
        case "APPROVED": Chip(text: "Approved", color: .green)
        case "CHANGES_REQUESTED": Chip(text: "Changes requested", color: .red)
        case "REVIEW_REQUIRED": Chip(text: "Review required", color: .gray)
        default: EmptyView()
        }
    }

    private var reviewers: some View {
        HStack(spacing: 5) {
            ForEach(pr.reviewers) { r in
                Avatar(url: r.avatarURL, name: r.login, size: 20)
                    .overlay(alignment: .bottomTrailing) {
                        CornerBadge(systemImage: symbol(r.state), color: color(r.state), size: 11).offset(x: 3, y: 3)
                    }
                    .help("\(r.login): \(label(r.state))")
            }
        }
    }

    private func symbol(_ s: ReviewerState) -> String {
        switch s {
        case .approved: return "checkmark"
        case .changesRequested: return "xmark"
        case .commented: return "ellipsis"
        case .dismissed: return "minus"
        case .pending: return "clock"
        }
    }

    private func color(_ s: ReviewerState) -> Color {
        switch s {
        case .approved: return .green
        case .changesRequested: return .red
        case .commented: return .blue
        case .dismissed, .pending: return .gray
        }
    }

    private func label(_ s: ReviewerState) -> String {
        switch s {
        case .approved: return "approved"
        case .changesRequested: return "changes requested"
        case .commented: return "commented"
        case .dismissed: return "review dismissed"
        case .pending: return "review pending"
        }
    }
}
