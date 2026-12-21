import Foundation

struct NotificationsResult {
    let items: [GHNotification]
    /// False when the server answered 304 and the cached list was returned.
    let changed: Bool
}

struct GraphQLResult {
    let login: String?
    let reviewRequests: [PullRequest]
    let myPRs: [PullRequest]
    /// Non-nil if GraphQL returned partial errors or SSO partial results.
    let warning: String?
    /// False when results may be incomplete (errors present), so callers should not prune state.
    var isComplete: Bool { warning == nil }
}

actor GitHubClient {
    static let shared = GitHubClient()

    private let session: URLSession
    private let auth = GHAuth.shared

    private var lastModified: String?
    private var cachedNotifications: [GHNotification] = []
    /// Latest X-Poll-Interval from the server (seconds).
    private(set) var serverPollInterval: Int = 60

    init() {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.urlCache = nil
        cfg.timeoutIntervalForRequest = 20
        cfg.waitsForConnectivity = false
        session = URLSession(configuration: cfg)
    }

    // MARK: Low-level

    private struct Response {
        let data: Data
        let http: HTTPURLResponse
    }

    private func send(url: URL, method: String = "GET", body: Data? = nil,
                      headers: [String: String] = [:]) async throws -> Response {
        var token = try await auth.token()
        var attempt = 0
        while true {
            var req = URLRequest(url: url)
            req.httpMethod = method
            req.httpBody = body
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
            req.setValue("GitPulse", forHTTPHeaderField: "User-Agent")
            if body != nil { req.setValue("application/json", forHTTPHeaderField: "Content-Type") }
            for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }

            let data: Data
            let resp: URLResponse
            do {
                (data, resp) = try await session.data(for: req)
            } catch let e as URLError {
                throw Self.map(urlError: e)
            }
            guard let http = resp as? HTTPURLResponse else {
                throw GHError.http(status: 0, message: "Invalid response")
            }
            if http.statusCode == 401 {
                if attempt == 0 {
                    attempt += 1
                    token = try await auth.token(forceRefresh: true)
                    continue
                }
                await auth.invalidate()
                throw GHError.notLoggedIn
            }
            return Response(data: data, http: http)
        }
    }

    private static func map(urlError e: URLError) -> GHError {
        switch e.code {
        case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost,
             .cannotConnectToHost, .timedOut, .dnsLookupFailed, .internationalRoamingOff,
             .dataNotAllowed:
            return .offline
        default:
            return .http(status: 0, message: e.localizedDescription)
        }
    }

    /// Throws for error statuses (>= 400). 304 and 2xx pass.
    private func validate(_ r: Response) throws {
        let status = r.http.statusCode
        guard status >= 400 else { return }

        let message = Self.errorMessage(from: r.data)

        if status == 403, let sso = r.http.value(forHTTPHeaderField: "X-GitHub-SSO") {
            throw GHError.ssoRequired(url: Self.ssoURL(from: sso))
        }
        if status == 403 || status == 429 {
            let remaining = r.http.value(forHTTPHeaderField: "x-ratelimit-remaining")
            let lower = message.lowercased()
            if remaining == "0" || lower.contains("rate limit") || lower.contains("abuse")
                || r.http.value(forHTTPHeaderField: "Retry-After") != nil {
                var reset: Date?
                if let s = r.http.value(forHTTPHeaderField: "x-ratelimit-reset"), let t = TimeInterval(s) {
                    reset = Date(timeIntervalSince1970: t)
                } else if let s = r.http.value(forHTTPHeaderField: "Retry-After"), let t = TimeInterval(s) {
                    reset = Date().addingTimeInterval(t)
                }
                throw GHError.rateLimited(resetAt: reset)
            }
        }
        throw GHError.http(status: status, message: message)
    }

    private static func errorMessage(from data: Data) -> String {
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let m = obj["message"] as? String { return m }
        let s = String(decoding: data.prefix(200), as: UTF8.self)
        return s.isEmpty ? "Unknown error" : s
    }

    private static func ssoURL(from header: String) -> String? {
        guard let r = header.range(of: "url=") else { return nil }
        let rest = header[r.upperBound...]
        let end = rest.firstIndex(where: { $0 == ";" || $0 == "," || $0 == " " }) ?? rest.endIndex
        let s = String(rest[..<end])
        return s.isEmpty ? nil : s
    }

    private static func nextLink(_ header: String?) -> URL? {
        guard let header,
              let re = try? NSRegularExpression(pattern: "<([^>]+)>;\\s*rel=\"next\"") else { return nil }
        let ns = header as NSString
        guard let m = re.firstMatch(in: header, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1 else { return nil }
        return URL(string: ns.substring(with: m.range(at: 1)))
    }

    // MARK: Notifications

    /// `conditional: false` skips If-Modified-Since. Used on popover open / manual refresh so threads
    /// read elsewhere (github.com, email) disappear, since that doesn't always bump Last-Modified.
    func fetchNotifications(conditional: Bool = true) async throws -> NotificationsResult {
        var headers: [String: String] = [:]
        if conditional, let lm = lastModified { headers["If-Modified-Since"] = lm }

        let first = URL(string: "https://api.github.com/notifications?all=false&per_page=50")!
        let r = try await send(url: first, headers: headers)

        if let s = r.http.value(forHTTPHeaderField: "X-Poll-Interval"), let v = Int(s) {
            serverPollInterval = v
        }
        if r.http.statusCode == 304 {
            return NotificationsResult(items: cachedNotifications, changed: false)
        }
        try validate(r)

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        var items: [GHNotification]
        do {
            items = try decoder.decode([GHNotification].self, from: r.data)
        } catch {
            throw GHError.decoding("notifications")
        }

        var next = Self.nextLink(r.http.value(forHTTPHeaderField: "Link"))
        var pages = 1
        while let url = next, pages < 5 {
            let page = try await send(url: url)
            try validate(page)
            do {
                items += try decoder.decode([GHNotification].self, from: page.data)
            } catch {
                throw GHError.decoding("notifications page")
            }
            next = Self.nextLink(page.http.value(forHTTPHeaderField: "Link"))
            pages += 1
        }

        lastModified = r.http.value(forHTTPHeaderField: "Last-Modified")
        cachedNotifications = items
        return NotificationsResult(items: items, changed: true)
    }

    /// Update local cache after the user marks threads read, so 304 responses stay correct.
    func forgetThread(_ id: String) {
        cachedNotifications.removeAll { $0.id == id }
    }

    func forgetAllThreads() {
        cachedNotifications = []
    }

    /// Forces the next fetch to be a full (non-conditional) request.
    func invalidateCache() {
        lastModified = nil
        cachedNotifications = []
    }

    func markThreadRead(_ id: String) async throws {
        let url = URL(string: "https://api.github.com/notifications/threads/\(id)")!
        let r = try await send(url: url, method: "PATCH")
        try validate(r)
        forgetThread(id)
    }

    func markAllRead() async throws {
        let url = URL(string: "https://api.github.com/notifications")!
        let body = try JSONSerialization.data(withJSONObject: [
            "last_read_at": ISO.string(Date()),
            "read": true,
        ])
        let r = try await send(url: url, method: "PUT", body: body)
        try validate(r)
        forgetAllThreads()
    }

    // MARK: GraphQL

    private static let query = """
    query {
      viewer { login }
      reviewRequests: search(query: "is:open is:pr review-requested:@me archived:false", type: ISSUE, first: 50) {
        issueCount
        nodes { ... on PullRequest { id number title url isDraft createdAt updatedAt additions deletions author { login avatarUrl } repository { nameWithOwner } } }
      }
      myPRs: search(query: "is:open is:pr author:@me archived:false", type: ISSUE, first: 50) {
        issueCount
        nodes { ... on PullRequest { id number title url isDraft createdAt updatedAt reviewDecision additions deletions repository { nameWithOwner }
          commits(last: 1) { nodes { commit { statusCheckRollup { state } } } }
          reviews(last: 50) { nodes { id state submittedAt url author { __typename login avatarUrl } } }
          reviewRequests(first: 20) { nodes { requestedReviewer { ... on User { login avatarUrl } ... on Team { name slug } } } }
        } }
      }
    }
    """

    func fetchGraphQL() async throws -> GraphQLResult {
        let url = URL(string: "https://api.github.com/graphql")!
        let body = try JSONSerialization.data(withJSONObject: ["query": Self.query])
        let r = try await send(url: url, method: "POST", body: body)
        try validate(r)

        let sso = r.http.value(forHTTPHeaderField: "X-GitHub-SSO")

        let resp: GQLResponse
        do {
            resp = try JSONDecoder().decode(GQLResponse.self, from: r.data)
        } catch {
            throw GHError.decoding("graphql")
        }

        var warning: String?
        if let errs = resp.errors, !errs.isEmpty {
            let joined = errs.map(\.message).joined(separator: "; ")
            let saml = errs.contains { ($0.type ?? "") == "FORBIDDEN" && $0.message.localizedCaseInsensitiveContains("saml") }
            if resp.data == nil {
                if saml || sso != nil { throw GHError.ssoRequired(url: sso.flatMap(Self.ssoURL(from:))) }
                throw GHError.http(status: 200, message: joined)
            }
            warning = joined
        }
        if warning == nil, let sso, sso.contains("partial-results") {
            warning = "Some organizations need SSO authorization; results may be incomplete."
        }
        guard let data = resp.data else { throw GHError.decoding("graphql: no data") }

        let me = data.viewer?.login
        let rr = (data.reviewRequests?.nodes ?? []).compactMap { $0?.toPullRequest(me: me) }
        let mine = (data.myPRs?.nodes ?? []).compactMap { $0?.toPullRequest(me: me) }
        return GraphQLResult(login: me, reviewRequests: rr, myPRs: mine, warning: warning)
    }
}

// MARK: - GraphQL DTOs

private struct GQLResponse: Decodable {
    let data: GQLData?
    let errors: [GQLError]?
}

private struct GQLError: Decodable {
    let message: String
    let type: String?
}

private struct GQLData: Decodable {
    let viewer: GQLUser?
    let reviewRequests: GQLSearch?
    let myPRs: GQLSearch?
}

private struct GQLUser: Decodable {
    let typename: String?
    let login: String?
    let avatarUrl: String?

    enum CodingKeys: String, CodingKey {
        case typename = "__typename", login, avatarUrl
    }
}

private struct GQLSearch: Decodable {
    let issueCount: Int?
    let nodes: [GQLPR?]?
}

private struct GQLPR: Decodable {
    let id: String?
    let number: Int?
    let title: String?
    let url: String?
    let isDraft: Bool?
    let createdAt: String?
    let updatedAt: String?
    let reviewDecision: String?
    let author: GQLUser?
    let repository: Repo?
    let reviews: Connection<GQLReview>?
    let reviewRequests: Connection<GQLRequest>?
    let additions: Int?
    let deletions: Int?
    let commits: Connection<CommitNode>?

    struct CommitNode: Decodable { let commit: Commit? }
    struct Commit: Decodable { let statusCheckRollup: Rollup? }
    struct Rollup: Decodable { let state: String? }

    struct Repo: Decodable { let nameWithOwner: String? }
    struct Connection<T: Decodable>: Decodable { let nodes: [T?]? }
    struct GQLReview: Decodable {
        let id: String?
        let state: String?
        let submittedAt: String?
        let url: String?
        let author: GQLUser?
    }
    struct GQLRequest: Decodable {
        let requestedReviewer: Reviewer?
    }
    struct Reviewer: Decodable {
        let login: String?
        let avatarUrl: String?
        let name: String?
        let slug: String?
    }

    func toPullRequest(me: String?) -> PullRequest? {
        // Non-PR search hits decode as empty objects.
        guard let id, let number, let title, let urlString = url, let url = URL(string: urlString) else { return nil }

        let revs: [PRReview] = (reviews?.nodes ?? []).compactMap { r in
            guard let r, let rid = r.id, let state = r.state else { return nil }
            let login = r.author?.login
            let isBot = r.author?.typename == "Bot" || (login?.hasSuffix("[bot]") ?? false)
            return PRReview(id: rid, state: state, authorLogin: login, authorIsBot: isBot,
                            submittedAt: ISO.parse(r.submittedAt), url: r.url.flatMap(URL.init(string:)))
        }
        let requested: [String] = (reviewRequests?.nodes ?? []).compactMap { n in
            guard let rr = n?.requestedReviewer else { return nil }
            return rr.login ?? rr.slug ?? rr.name
        }
        var avatars: [String: URL] = [:]
        for r in reviews?.nodes ?? [] {
            if let l = r?.author?.login, let u = r?.author?.avatarUrl.flatMap(URL.init(string:)) { avatars[l] = u }
        }
        for n in reviewRequests?.nodes ?? [] {
            if let l = n?.requestedReviewer?.login, let u = n?.requestedReviewer?.avatarUrl.flatMap(URL.init(string:)) { avatars[l] = u }
        }
        let rollup = commits?.nodes?.compactMap { $0 }.last?.commit?.statusCheckRollup?.state
        return PullRequest(
            id: id, number: number, title: title, url: url,
            isDraft: isDraft ?? false,
            createdAt: ISO.parse(createdAt) ?? .distantPast,
            updatedAt: ISO.parse(updatedAt) ?? .distantPast,
            authorLogin: author?.login,
            repo: repository?.nameWithOwner ?? "",
            reviewDecision: reviewDecision,
            reviews: revs,
            reviewers: PullRequest.collapse(reviews: revs, me: me, requested: requested, avatars: avatars),
            authorAvatarURL: author?.avatarUrl.flatMap(URL.init(string:)),
            additions: additions,
            deletions: deletions,
            ci: CIState(rollup: rollup)
        )
    }
}
