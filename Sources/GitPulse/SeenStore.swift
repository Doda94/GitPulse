import Foundation

/// Persists what we've already notified about, so restarts do not re-notify.
/// Each category is seeded silently on its first successful fetch.
final class SeenStore {
    private let d: UserDefaults

    private enum Key {
        static let threads = "seen.threads"
        static let reviewRequests = "seen.reviewRequests"
        static let reviews = "seen.reviews"
        static let seededNotifications = "seen.seeded.notifications"
        static let seededReviewRequests = "seen.seeded.reviewRequests"
        static let seededMyReviews = "seen.seeded.myReviews"
    }

    init(defaults: UserDefaults = .standard) { d = defaults }

    // MARK: Threads

    /// Returns threads that are new or updated since last seen (only if passing `passes`).
    /// Updates state to exactly the currently-present unread threads.
    func newThreads(from items: [GHNotification], passes: (GHNotification) -> Bool) -> [GHNotification] {
        let seeded = d.bool(forKey: Key.seededNotifications)
        let old = d.dictionary(forKey: Key.threads) as? [String: String] ?? [:]
        var current: [String: String] = [:]
        var fresh: [GHNotification] = []

        for n in items where n.unread {
            current[n.id] = n.updatedAt
            guard seeded, passes(n) else { continue }
            if let prev = old[n.id] {
                if n.updatedDate > (ISO.parse(prev) ?? .distantPast) { fresh.append(n) }
            } else {
                fresh.append(n)
            }
        }
        d.set(current, forKey: Key.threads)
        d.set(true, forKey: Key.seededNotifications)
        return fresh.sorted { $0.updatedDate < $1.updatedDate }
    }

    // MARK: Review requests

    func newReviewRequests(from prs: [PullRequest], prune: Bool) -> [PullRequest] {
        let seeded = d.bool(forKey: Key.seededReviewRequests)
        let old = Set(d.stringArray(forKey: Key.reviewRequests) ?? [])
        let current = Set(prs.map(\.id))
        let fresh = seeded ? prs.filter { !old.contains($0.id) } : []
        d.set(Array(prune ? current : old.union(current)), forKey: Key.reviewRequests)
        d.set(true, forKey: Key.seededReviewRequests)
        return fresh.sorted { $0.updatedAt < $1.updatedAt }
    }

    // MARK: Reviews on my PRs

    struct NewReview {
        let pr: PullRequest
        let review: PRReview
    }

    func newReviews(on prs: [PullRequest], me: String?, prune: Bool) -> [NewReview] {
        guard let me else { return [] }
        let seeded = d.bool(forKey: Key.seededMyReviews)
        let old = Set(d.stringArray(forKey: Key.reviews) ?? [])
        var current = Set<String>()
        var fresh: [NewReview] = []
        let meaningful: Set<String> = ["APPROVED", "CHANGES_REQUESTED", "COMMENTED"]

        for pr in prs {
            for r in pr.reviews {
                current.insert(r.id)
                guard seeded, !old.contains(r.id), meaningful.contains(r.state), !r.authorIsBot,
                      let a = r.authorLogin, a.caseInsensitiveCompare(me) != .orderedSame else { continue }
                fresh.append(NewReview(pr: pr, review: r))
            }
        }
        d.set(Array(prune ? current : old.union(current)), forKey: Key.reviews)
        d.set(true, forKey: Key.seededMyReviews)
        return fresh.sorted { ($0.review.submittedAt ?? .distantPast) < ($1.review.submittedAt ?? .distantPast) }
    }
}
