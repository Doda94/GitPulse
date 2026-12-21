import Foundation

/// Headless data-layer check: `GitPulse --self-test`. Never prints the token.
enum SelfTest {
    static func run() async -> Int32 {
        Prefs.registerDefaults()
        do {
            let gh = try await GHAuth.shared.locateGH()
            print("gh path:        \(gh)")

            let client = GitHubClient.shared
            let notifs = try await client.fetchNotifications()
            let showCI = Prefs.showCIAndSubscribed
            let filtered = notifs.items
                .filter { $0.unread && NotificationFilter.passes($0, showCIAndSubscribed: showCI) }
                .sorted { $0.updatedDate > $1.updatedDate }
            let gql = try await client.fetchGraphQL()

            print("login:          \(gql.login ?? "(unknown)")")
            print("poll interval:  server X-Poll-Interval = \(await client.serverPollInterval)s")
            print("")
            print("Unread notifications (total):             \(notifs.items.count)")
            print("Unread notifications (after default filter): \(filtered.count)")
            print("Review requests:                          \(gql.reviewRequests.count)")
            print("My open PRs:                              \(gql.myPRs.count)")
            if let w = gql.warning { print("GraphQL warning: \(w)") }

            print("\n-- Inbox (first 5) --")
            for n in filtered.prefix(5) {
                print("* [\(n.reason)] \(n.subject.title)")
                print("    \(n.repository.fullName) · \(n.subject.type) · \(n.updatedAt)")
                print("    \(n.webURL.absoluteString)")
            }

            print("\n-- Review requests (first 5) --")
            for pr in gql.reviewRequests.prefix(5) {
                print("* \(pr.title)\(pr.isDraft ? " [draft]" : "")")
                print("    \(pr.reference) · by \(pr.authorLogin ?? "?") · +\(pr.additions ?? 0) −\(pr.deletions ?? 0)")
                print("    \(pr.url.absoluteString)")
            }

            print("\n-- My PRs (first 5) --")
            for pr in gql.myPRs.prefix(5) {
                let rev = pr.reviewers.map { "\($0.login)=\($0.state)" }.joined(separator: ", ")
                print("* \(pr.title)\(pr.isDraft ? " [draft]" : "")")
                print("    \(pr.reference) · decision: \(pr.reviewDecision ?? "none") · CI: \(pr.ci.map { "\($0)" } ?? "none") · +\(pr.additions ?? 0) −\(pr.deletions ?? 0) · reviewers: \(rev.isEmpty ? "-" : rev)")
                print("    \(pr.url.absoluteString)")
            }
            return 0
        } catch let e as GHError {
            FileHandle.standardError.write(Data("self-test failed: \(e.errorDescription ?? "\(e)")\n".utf8))
            return 1
        } catch {
            FileHandle.standardError.write(Data("self-test failed: \(error.localizedDescription)\n".utf8))
            return 2
        }
    }
}
