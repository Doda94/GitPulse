import Foundation

// MARK: - Date helpers

enum ISO {
    private static let plain: ISO8601DateFormatter = ISO8601DateFormatter()
    private static let fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func parse(_ s: String?) -> Date? {
        guard let s else { return nil }
        return plain.date(from: s) ?? fractional.date(from: s)
    }

    static func string(_ d: Date) -> String { plain.string(from: d) }
}

extension Date {
    /// Compact relative time such as "now", "5m", "3h", "2d".
    var shortAgo: String {
        let s = max(0, Int(Date().timeIntervalSince(self)))
        if s < 60 { return "now" }
        if s < 3600 { return "\(s / 60)m" }
        if s < 86_400 { return "\(s / 3600)h" }
        if s < 86_400 * 30 { return "\(s / 86_400)d" }
        return "\(s / (86_400 * 30))mo"
    }
}

// MARK: - Notifications (REST)

struct GHNotification: Codable, Identifiable, Equatable {
    let id: String
    let unread: Bool
    let reason: String
    let updatedAt: String
    let lastReadAt: String?
    let subject: Subject
    let repository: Repository

    struct Subject: Codable, Equatable {
        let title: String
        let url: String?
        let latestCommentUrl: String?
        let type: String
    }

    struct Repository: Codable, Equatable {
        let fullName: String
        let htmlUrl: String
        let owner: Owner?
    }

    struct Owner: Codable, Equatable {
        let avatarUrl: String?
    }

    var updatedDate: Date { ISO.parse(updatedAt) ?? .distantPast }

    /// PR or issue number, parsed from the API URL.
    var number: Int? {
        guard let s = subject.url, let api = URL(string: s) else { return nil }
        let parts = api.path.split(separator: "/")
        guard parts.count >= 5, parts[3] == "pulls" || parts[3] == "issues" else { return nil }
        return Int(parts[4])
    }

    var ownerAvatarURL: URL? { repository.owner?.avatarUrl.flatMap(URL.init(string:)) }

    /// Reasons that are aimed at the user personally, highlighted in the list.
    var isDirect: Bool { ["mention", "team_mention", "assign", "review_requested", "security_alert"].contains(reason) }

    var reasonLabel: String {
        switch reason {
        case "mention": return "Mentioned"
        case "team_mention": return "Team mentioned"
        case "comment": return "Comment"
        case "review_requested": return "Review requested"
        case "assign": return "Assigned"
        case "author": return "Activity on yours"
        case "state_change": return "State changed"
        case "ci_activity": return "CI activity"
        case "subscribed": return "Subscribed"
        case "manual": return "Subscribed manually"
        case "security_alert": return "Security alert"
        case "invitation": return "Invitation"
        default: return reason.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    var iconName: String {
        switch subject.type {
        case "PullRequest": return "arrow.triangle.pull"
        case "Issue": return "exclamationmark.circle"
        case "Release": return "tag"
        case "Discussion": return "bubble.left.and.bubble.right"
        case "Commit": return "point.3.connected.trianglepath.dotted"
        case "CheckSuite": return "checkmark.seal"
        default: return "bell"
        }
    }

    /// Browser URL for this thread, mapped from the API URL.
    var webURL: URL {
        let repoHTML = repository.htmlUrl
        let fallback = URL(string: repoHTML) ?? URL(string: "https://github.com/notifications")!

        switch subject.type {
        case "CheckSuite": return URL(string: repoHTML + "/actions") ?? fallback
        case "Discussion": return URL(string: repoHTML + "/discussions") ?? fallback
        default: break
        }

        guard let apiString = subject.url, let api = URL(string: apiString) else { return fallback }
        // Path looks like /repos/{owner}/{repo}/{kind}/{id...}
        let parts = api.path.split(separator: "/").map(String.init)
        guard parts.count >= 5, parts[0] == "repos" else { return fallback }
        let kind = parts[3]
        let rest = parts[4...].joined(separator: "/")

        var web: String
        switch kind {
        case "pulls": web = "\(repoHTML)/pull/\(rest)"
        case "issues": web = "\(repoHTML)/issues/\(rest)"
        case "commits": web = "\(repoHTML)/commit/\(rest)"
        case "releases": web = "\(repoHTML)/releases"
        default: return fallback
        }

        if kind == "pulls" || kind == "issues", let c = subject.latestCommentUrl {
            if let id = Self.trailingID(in: c, after: "/issues/comments/") {
                web += "#issuecomment-\(id)"
            } else if let id = Self.trailingID(in: c, after: "/pulls/comments/") {
                web += "#discussion_r\(id)"
            }
        }
        return URL(string: web) ?? fallback
    }

    private static func trailingID(in s: String, after marker: String) -> String? {
        guard let r = s.range(of: marker) else { return nil }
        let id = s[r.upperBound...].prefix { $0.isNumber }
        return id.isEmpty ? nil : String(id)
    }
}

enum NotificationFilter {
    static let hiddenByDefault: Set<String> = ["ci_activity", "subscribed"]

    static func passes(_ n: GHNotification, showCIAndSubscribed: Bool) -> Bool {
        showCIAndSubscribed || !hiddenByDefault.contains(n.reason)
    }
}

// MARK: - Pull requests (GraphQL)

enum ReviewerState: Equatable {
    case approved, changesRequested, commented, dismissed, pending
}

struct ReviewerStatus: Identifiable, Equatable {
    let login: String
    let state: ReviewerState
    var avatarURL: URL?
    var id: String { login }
}

/// Combined state of the head commit's checks (GraphQL `statusCheckRollup`).
enum CIState: Equatable {
    case success, failure, pending

    init?(rollup: String?) {
        switch rollup {
        case "SUCCESS": self = .success
        case "FAILURE", "ERROR": self = .failure
        case "PENDING", "EXPECTED": self = .pending
        default: return nil
        }
    }
}

struct PRReview: Equatable {
    let id: String
    let state: String
    let authorLogin: String?
    var authorIsBot = false
    let submittedAt: Date?
    let url: URL?
}

struct PullRequest: Identifiable, Equatable {
    let id: String
    let number: Int
    let title: String
    let url: URL
    let isDraft: Bool
    let createdAt: Date
    let updatedAt: Date
    let authorLogin: String?
    let repo: String
    let reviewDecision: String?
    let reviews: [PRReview]
    let reviewers: [ReviewerStatus]
    var authorAvatarURL: URL?
    var additions: Int?
    var deletions: Int?
    var ci: CIState?

    var reference: String { "\(repo)#\(number)" }

    /// Collapse reviews to one state per reviewer; still-requested reviewers become pending.
    static func collapse(reviews: [PRReview], me: String?, requested: [String],
                         avatars: [String: URL] = [:]) -> [ReviewerStatus] {
        func isMe(_ s: String) -> Bool { me != nil && s.caseInsensitiveCompare(me!) == .orderedSame }
        var order: [String] = []
        var states: [String: ReviewerState] = [:]

        let sorted = reviews.sorted { ($0.submittedAt ?? .distantFuture) < ($1.submittedAt ?? .distantFuture) }
        for r in sorted {
            guard let a = r.authorLogin, !isMe(a) else { continue }
            let new: ReviewerState
            switch r.state {
            case "APPROVED": new = .approved
            case "CHANGES_REQUESTED": new = .changesRequested
            case "DISMISSED": new = .dismissed
            case "COMMENTED":
                if let cur = states[a], cur == .approved || cur == .changesRequested { continue }
                new = .commented
            default: continue // PENDING and unknown
            }
            if states[a] == nil { order.append(a) }
            states[a] = new
        }
        for login in requested where !isMe(login) {
            if states[login] == nil { order.append(login) }
            states[login] = .pending
        }
        return order.map { ReviewerStatus(login: $0, state: states[$0]!, avatarURL: avatars[$0]) }
    }
}
