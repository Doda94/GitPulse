import Foundation

// MARK: - Errors

enum GHError: Error, Equatable {
    case ghNotFound
    case notLoggedIn
    case ssoRequired(url: String?)
    case rateLimited(resetAt: Date?)
    case offline
    case unauthorized
    case http(status: Int, message: String)
    case decoding(String)
}

extension GHError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .ghNotFound:
            return "The GitHub CLI (gh) was not found. Install it from https://cli.github.com."
        case .notLoggedIn:
            return "Not logged in to GitHub. Run `gh auth login` in Terminal."
        case .ssoRequired:
            return "An organization requires SSO authorization for your token."
        case .rateLimited(let reset):
            if let reset {
                return "Rate limited until \(reset.formatted(date: .omitted, time: .shortened))."
            }
            return "Rate limited by GitHub."
        case .offline:
            return "Offline. Will retry."
        case .unauthorized:
            return "GitHub rejected the token (401)."
        case .http(let status, let message):
            return "GitHub error \(status): \(message)"
        case .decoding(let m):
            return "Could not read GitHub's response: \(m)"
        }
    }
}

// MARK: - Process runner

enum ProcessRunner {
    /// Runs an executable without a shell, off the main thread. Returns nil if it could not be launched.
    /// stderr is discarded so nothing sensitive can leak through it.
    static func run(_ path: String, _ args: [String], timeout: TimeInterval = 15) async -> (status: Int32, stdout: String)? {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .utility).async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: path)
                p.arguments = args
                var env = ProcessInfo.processInfo.environment
                env["GH_PROMPT_DISABLED"] = "1"
                env["NO_COLOR"] = "1"
                p.environment = env
                let out = Pipe()
                p.standardOutput = out
                p.standardError = FileHandle.nullDevice
                p.standardInput = FileHandle.nullDevice
                do {
                    try p.run()
                } catch {
                    cont.resume(returning: nil)
                    return
                }
                // A hung gh (e.g. a locked keychain prompt) must not block polling forever.
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [weak p] in
                    if let p, p.isRunning { p.terminate() }
                }
                let data = out.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                cont.resume(returning: (p.terminationStatus, String(decoding: data, as: UTF8.self)))
            }
        }
    }
}

// MARK: - gh locator + token provider

/// Finds the gh binary and fetches the token from it. The token only lives in memory.
actor GHAuth {
    static let shared = GHAuth()

    private var ghPath: String?
    private var cachedToken: String?

    func locateGH() async throws -> String {
        if let p = ghPath, FileManager.default.isExecutableFile(atPath: p) { return p }

        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            "/opt/homebrew/bin/gh",
            "/usr/local/bin/gh",
            "\(home)/.homebrew/bin/gh",
        ]
        for c in candidates where FileManager.default.isExecutableFile(atPath: c) {
            ghPath = c
            return c
        }

        if let r = await ProcessRunner.run("/bin/zsh", ["-lc", "command -v gh"]), r.status == 0 {
            let line = r.stdout
                .split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .last { !$0.isEmpty }
            if let line, line.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: line) {
                ghPath = line
                return line
            }
        }
        throw GHError.ghNotFound
    }

    /// Returns the cached token, or asks gh for one (always when `forceRefresh`).
    func token(forceRefresh: Bool = false) async throws -> String {
        if !forceRefresh, let t = cachedToken { return t }
        let path = try await locateGH()
        guard let r = await ProcessRunner.run(path, ["auth", "token"]) else {
            ghPath = nil
            throw GHError.ghNotFound
        }
        let t = r.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        guard r.status == 0, !t.isEmpty else {
            cachedToken = nil
            throw GHError.notLoggedIn
        }
        cachedToken = t
        return t
    }

    func invalidate() { cachedToken = nil }
}
