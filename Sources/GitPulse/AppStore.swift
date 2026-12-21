import AppKit
import Combine
import Foundation

struct AppErrorState: Equatable {
    let message: String
    var actionTitle: String?
    var actionURL: URL?

    init(_ e: GHError) {
        switch e {
        case .ghNotFound:
            message = "GitHub CLI (gh) not found."
            actionTitle = "Install gh"
            actionURL = URL(string: "https://cli.github.com")
        case .notLoggedIn, .unauthorized:
            message = "Not logged in. Run `gh auth login` in Terminal."
        case .ssoRequired(let url):
            message = "SSO authorization required for an organization."
            actionTitle = "Authorize SSO"
            actionURL = url.flatMap(URL.init(string:)) ?? URL(string: "https://github.com/settings/tokens")
        case .rateLimited(let reset):
            if let reset {
                message = "Rate limited until \(reset.formatted(date: .omitted, time: .shortened))."
            } else {
                message = "Rate limited by GitHub."
            }
        case .offline:
            message = "Offline – will retry."
        case .http, .decoding:
            message = e.errorDescription ?? "Unknown error"
        }
    }

    /// Auth problems: the menu bar icon shows bell.slash.
    var isAuthProblem: Bool {
        message.hasPrefix("GitHub CLI") || message.hasPrefix("Not logged in") || message.hasPrefix("SSO")
    }
}

/// Short message shown at the bottom of the popover, optionally with Undo.
struct Toast: Identifiable, Equatable {
    let id = UUID()
    let message: String
    var undo: (() -> Void)?

    static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}

@MainActor
final class AppStore: ObservableObject {
    static let shared = AppStore()

    @Published private(set) var rawNotifications: [GHNotification] = []
    @Published private(set) var reviewRequests: [PullRequest] = []
    @Published private(set) var myPRs: [PullRequest] = []
    @Published private(set) var login: String?
    @Published private(set) var notifError: AppErrorState?
    @Published private(set) var gqlError: AppErrorState?
    @Published private(set) var graphQLWarning: String?
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var isRefreshing = false
    /// Threads marked read locally; the PATCH is sent after the undo window.
    @Published private(set) var pendingReadIDs: Set<String> = []
    @Published var toast: Toast?
    /// Items newer than this are marked new: the last time the popover closed.
    @Published private(set) var newSince: Date = .distantFuture

    private let client = GitHubClient.shared
    private let seen = SeenStore()
    private let notifier = NotificationManager.shared

    private var fetchingNotifs = false { didSet { updateRefreshing() } }
    private var fetchingGraphQL = false { didSet { updateRefreshing() } }
    private var notifTask: Task<Void, Never>?
    private var gqlTask: Task<Void, Never>?
    private var started = false
    private var lastPollInterval = Prefs.pollInterval
    private var lastOpenRefresh = Date.distantPast
    private var defaultsObserver: AnyCancellable?
    private var pendingReads: [String: Task<Void, Never>] = [:]
    private var toastTask: Task<Void, Never>?
    private let undoSeconds: UInt64 = 5

    private let graphQLInterval: UInt64 = 180

    // MARK: Derived

    var notifications: [GHNotification] {
        let show = Prefs.showCIAndSubscribed
        return rawNotifications
            .filter { $0.unread && !pendingReadIDs.contains($0.id) && NotificationFilter.passes($0, showCIAndSubscribed: show) }
            .sorted { $0.updatedDate > $1.updatedDate }
    }

    var error: AppErrorState? { notifError ?? gqlError }

    var badgeCount: Int { notifications.count + reviewRequests.count }

    /// Everything "Mark all read" would touch on GitHub, hidden CI/subscribed threads included.
    var allUnreadCount: Int { rawNotifications.filter(\.unread).count }

    // MARK: Lifecycle

    private init() {
        Prefs.registerDefaults()
        notifier.onThreadClicked = { [weak self] id in self?.markThreadReadSilently(id) }
        defaultsObserver = NotificationCenter.default
            .publisher(for: UserDefaults.didChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.defaultsChanged() }
    }

    func start() {
        guard !started else { return }
        started = true
        applyAppearance()
        #if DEMO
        if Demo.isOn { loadDemoData(); return }
        #endif
        startLoops()
    }

    #if DEMO
    /// `--demo`: made-up data, no network (see Demo.swift).
    private func loadDemoData() {
        login = Demo.login
        Demo.orgAvatar = Demo.orgAvatarURL()?.absoluteString
        rawNotifications = Demo.notifications
        reviewRequests = Demo.reviewRequests
        myPRs = Demo.myPRs
        lastUpdated = Date().addingTimeInterval(-40)
    }
    #endif

    private func applyAppearance() {
        let a = Prefs.appearance.nsAppearance
        if NSApp.appearance != a { NSApp.appearance = a }
    }

    private func defaultsChanged() {
        objectWillChange.send() // filtered list depends on settings
        applyAppearance()
        let p = Prefs.pollInterval
        if p != lastPollInterval {
            lastPollInterval = p
            notifTask?.cancel()
            notifTask = makeNotifLoop()
        }
    }

    private func startLoops() {
        notifTask?.cancel()
        gqlTask?.cancel()
        notifTask = makeNotifLoop()
        gqlTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.refreshGraphQL()
                let delay = self.graphQLDelay()
                try? await Task.sleep(nanoseconds: delay * 1_000_000_000)
            }
        }
    }

    private func makeNotifLoop() -> Task<Void, Never> {
        Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.refreshNotifications()
                let delay = await self.notificationDelay()
                try? await Task.sleep(nanoseconds: delay * 1_000_000_000)
            }
        }
    }

    private func notificationDelay() async -> UInt64 {
        let server = await client.serverPollInterval
        var delay = max(Prefs.pollInterval, server)
        delay = backoff(for: notifError, base: delay)
        return UInt64(delay)
    }

    private func graphQLDelay() -> UInt64 {
        UInt64(backoff(for: gqlError, base: Int(graphQLInterval)))
    }

    private func backoff(for error: AppErrorState?, base: Int) -> Int {
        guard let error else { return base }
        if error.isAuthProblem { return max(base, 120) }
        if error.message.hasPrefix("Rate limited") { return max(base, 300) }
        return base
    }

    private func updateRefreshing() {
        isRefreshing = fetchingNotifs || fetchingGraphQL
    }

    // MARK: Refresh

    /// Called when the popover opens; throttled so repeated triggers don't hammer the API.
    func refreshOnOpen() {
        guard Date().timeIntervalSince(lastOpenRefresh) > 10 else { return }
        refreshNow()
    }

    func refreshNow() {
        guard !Demo.isOn else { return }
        lastOpenRefresh = Date()
        Task { await self.refreshGraphQL() }
        Task { await self.refreshNotifications(conditional: false) }
    }

    func refreshNotifications(conditional: Bool = true) async {
        guard !fetchingNotifs else { return }
        fetchingNotifs = true
        defer { fetchingNotifs = false }
        do {
            let result = try await client.fetchNotifications(conditional: conditional)
            notifError = nil
            lastUpdated = Date()
            guard result.changed else { return }
            rawNotifications = result.items
            let show = Prefs.showCIAndSubscribed
            let fresh = seen.newThreads(from: result.items) {
                NotificationFilter.passes($0, showCIAndSubscribed: show)
            }
            notify(fresh.map(Self.content(for:)))
        } catch let e as GHError {
            notifError = AppErrorState(e)
        } catch {
            notifError = AppErrorState(.http(status: 0, message: error.localizedDescription))
        }
    }

    func refreshGraphQL() async {
        guard !fetchingGraphQL else { return }
        fetchingGraphQL = true
        defer { fetchingGraphQL = false }
        do {
            let r = try await client.fetchGraphQL()
            gqlError = nil
            graphQLWarning = r.warning
            lastUpdated = Date()
            if let l = r.login { login = l }
            reviewRequests = r.reviewRequests
            myPRs = r.myPRs

            let newRequests = seen.newReviewRequests(from: r.reviewRequests, prune: r.isComplete)
            let newReviews = seen.newReviews(on: r.myPRs, me: r.login, prune: r.isComplete)
            notify(newRequests.map(Self.content(for:)) + newReviews.map(Self.content(for:)))
        } catch let e as GHError {
            gqlError = AppErrorState(e)
        } catch {
            gqlError = AppErrorState(.http(status: 0, message: error.localizedDescription))
        }
    }

    // MARK: Notification content

    private func notify(_ items: [AppNotification]) {
        guard Prefs.showNotifications, !items.isEmpty else { return }
        let cap = 8
        for n in items.prefix(cap) { notifier.post(n) }
        if items.count > cap {
            notifier.post(AppNotification(
                title: "GitPulse",
                body: "\(items.count - cap) more updates on GitHub",
                url: URL(string: "https://github.com/notifications")!,
                threadId: nil,
                threadIdentifier: "gitpulse-summary"))
        }
    }

    private static func content(for n: GHNotification) -> AppNotification {
        AppNotification(
            title: "💬 \(n.repository.fullName)",
            body: "\(n.reasonLabel): \(n.subject.title)",
            url: n.webURL,
            threadId: n.id,
            threadIdentifier: n.repository.fullName)
    }

    private static func content(for pr: PullRequest) -> AppNotification {
        AppNotification(
            title: "Review requested: \(pr.title)",
            body: "\(pr.authorLogin ?? "someone") · \(pr.reference)",
            url: pr.url,
            threadId: nil,
            threadIdentifier: pr.repo)
    }

    private static func content(for nr: SeenStore.NewReview) -> AppNotification {
        let who = nr.review.authorLogin ?? "Someone"
        let verb: String
        switch nr.review.state {
        case "APPROVED": verb = "approved"
        case "CHANGES_REQUESTED": verb = "requested changes on"
        default: verb = "commented on"
        }
        return AppNotification(
            title: "\(who) \(verb) your PR",
            body: nr.pr.title,
            url: nr.review.url ?? nr.pr.url,
            threadId: nil,
            threadIdentifier: nr.pr.repo)
    }

    // MARK: Popover lifecycle

    func popoverOpened() {
        #if DEMO
        if Demo.isOn { newSince = Demo.newSince; return }
        #endif
        newSince = UserDefaults.standard.object(forKey: Prefs.lastClosedKey) as? Date ?? .distantFuture
    }

    func popoverClosed() {
        guard !Demo.isOn else { return }
        UserDefaults.standard.set(Date(), forKey: Prefs.lastClosedKey)
    }

    func isNew(_ n: GHNotification) -> Bool { n.updatedDate > newSince }
    func isNew(_ pr: PullRequest) -> Bool { pr.createdAt > newSince }

    // MARK: Toasts

    func showToast(_ message: String, undo: (() -> Void)? = nil) {
        let t = Toast(message: message, undo: undo)
        toast = t
        toastTask?.cancel()
        let seconds: UInt64 = undo == nil ? 3 : undoSeconds
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
            guard !Task.isCancelled, self?.toast?.id == t.id else { return }
            self?.toast = nil
        }
    }

    func runUndo() {
        let undo = toast?.undo
        toast = nil
        undo?()
    }

    // MARK: Actions

    func open(_ n: GHNotification) {
        NSWorkspace.shared.open(n.webURL)
        markRead(n, message: "Opened and marked read")
    }

    func open(_ pr: PullRequest) {
        NSWorkspace.shared.open(pr.url)
    }

    func copyLink(_ url: URL) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
        showToast("Link copied")
    }

    /// Hides the thread now and tells GitHub after the undo window, since GitHub can't mark it unread again.
    func markRead(_ n: GHNotification, message: String = "Marked as read") {
        let id = n.id
        guard pendingReads[id] == nil else { return }
        pendingReadIDs.insert(id)
        pendingReads[id] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: (self?.undoSeconds ?? 5) * 1_000_000_000)
            guard !Task.isCancelled else { return }
            await self?.commitRead(id)
        }
        showToast(message) { [weak self] in self?.undoRead(id) }
    }

    private func undoRead(_ id: String) {
        pendingReads[id]?.cancel()
        pendingReads[id] = nil
        pendingReadIDs.remove(id)
    }

    private func commitRead(_ id: String) async {
        pendingReads[id] = nil
        rawNotifications.removeAll { $0.id == id }
        pendingReadIDs.remove(id)
        guard !Demo.isOn else { return }
        do {
            try await client.markThreadRead(id)
        } catch {
            await client.invalidateCache()
            await refreshNotifications()
        }
    }

    /// Used when a macOS notification click carries a thread id.
    private func markThreadReadSilently(_ id: String) {
        rawNotifications.removeAll { $0.id == id }
        Task { try? await client.markThreadRead(id) }
    }

    func markAllRead() {
        let n = allUnreadCount
        for t in pendingReads.values { t.cancel() }
        pendingReads = [:]
        pendingReadIDs = []
        rawNotifications = []
        showToast("\(n) threads marked read on GitHub")
        guard !Demo.isOn else { return }
        Task {
            do {
                try await client.markAllRead()
            } catch {
                await client.invalidateCache()
                await refreshNotifications()
            }
        }
    }

    func openGitHubNotifications() {
        NSWorkspace.shared.open(URL(string: "https://github.com/notifications")!)
    }

    func openURL(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    /// Sends reads still waiting in the undo window before quitting.
    func quit() {
        let ids = Array(pendingReads.keys)
        guard !ids.isEmpty else { NSApp.terminate(nil); return }
        Task {
            for id in ids {
                pendingReads[id]?.cancel()
                await commitRead(id)
            }
            NSApp.terminate(nil)
        }
    }
}
