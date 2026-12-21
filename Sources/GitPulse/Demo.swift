import AppKit
import SwiftUI

#if DEMO
/// Demo builds only (`DEMO=1 ./build.sh`, which scripts/screenshots.sh uses); release builds
/// compile this out and keep only the stub at the bottom.
///
/// `--demo`: fills the store with made-up data and never talks to GitHub. Used for README
/// screenshots (see scripts/screenshots.sh). Put `--demo` last on the command line: the
/// `-key value` pairs before it go to the UserDefaults argument domain, which overrides
/// settings for this run only (e.g. `-appearance dark -layout unified`).
///
/// Extra keys: `-demoTab inbox|reviews|myPRs`, `-demoSettings YES`, `-demoSelect <row index>`.
/// `--showcase` shows the popover in a plain window over a gradient instead of the menu bar,
/// `--banner` shows the README banner and `--social` the 1280x640 link-preview card. All three
/// print `WINDOW <number>` for `screencapture -l`. `--export-icon <path>` writes the app mark as a
/// 512px PNG and exits.
enum Demo {
    static let isOn = CommandLine.arguments.contains("--demo")
    static let showcase = CommandLine.arguments.contains("--showcase")
    static let social = CommandLine.arguments.contains("--social")
    /// `-demoTransparent YES`: no wallpaper, so the capture has an alpha channel (landing page hero).
    static var transparent: Bool { isOn && UserDefaults.standard.bool(forKey: "demoTransparent") }
    static let banner = social || CommandLine.arguments.contains("--banner")

    static var exportIconPath: String? {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--export-icon"), i + 1 < a.count else { return nil }
        return a[i + 1]
    }

    /// Writes the app mark (transparent corners) as a 512px PNG.
    @MainActor static func exportIcon(to path: String) -> Bool {
        let r = ImageRenderer(content: AppMark(size: 232, shadow: false).frame(width: 256, height: 256))
        r.scale = 2
        guard let cg = r.cgImage,
              let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { return false }
        return (try? png.write(to: URL(fileURLWithPath: path))) != nil
    }

    static var initialTab: PopoverTab {
        guard isOn else { return .inbox }
        return PopoverTab(rawValue: UserDefaults.standard.string(forKey: "demoTab") ?? "") ?? .inbox
    }

    static var startInSettings: Bool { isOn && UserDefaults.standard.bool(forKey: "demoSettings") }

    static var selectIndex: Int? {
        guard isOn, UserDefaults.standard.object(forKey: "demoSelect") != nil else { return nil }
        return UserDefaults.standard.integer(forKey: "demoSelect")
    }

    static let login = "Doda94"

    /// Items newer than this get the blue "new" dot.
    static var newSince: Date { Date().addingTimeInterval(-25 * 60) }

    // MARK: Data

    private static func ago(_ minutes: Double) -> Date { Date().addingTimeInterval(-minutes * 60) }

    /// Set by the store before it reads `notifications`.
    nonisolated(unsafe) static var orgAvatar: String?

    private static func note(_ id: String, _ repo: String, _ kind: String, _ number: Int?, _ title: String,
                             type: String, reason: String, minutes: Double) -> GHNotification {
        let api = number.map { "https://api.github.com/repos/\(repo)/\(kind)/\($0)" }
        return GHNotification(
            id: id, unread: true, reason: reason, updatedAt: ISO.string(ago(minutes)), lastReadAt: nil,
            subject: .init(title: title, url: api, latestCommentUrl: nil, type: type),
            repository: .init(fullName: repo, htmlUrl: "https://github.com/\(repo)", owner: .init(avatarUrl: orgAvatar)))
    }

    static var notifications: [GHNotification] {
        [
            note("1", "gitpulse/gitpulse", "pulls", 142, "Add Liquid Glass tab bar",
                 type: "PullRequest", reason: "mention", minutes: 4),
            note("2", "gitpulse/gitpulse", "issues", 139, "Badge count doesn't update after Mark all read",
                 type: "Issue", reason: "assign", minutes: 18),
            note("3", "gitpulse/gitpulse", "pulls", 144, "Cache avatars on disk",
                 type: "PullRequest", reason: "review_requested", minutes: 52),
            note("4", "gitpulse/gitpulse", "discussions", nil, "Snooze until tomorrow?",
                 type: "Discussion", reason: "comment", minutes: 130),
            note("5", "gitpulse/gitpulse", "pulls", 137, "Retry gh auth token when the keychain is locked",
                 type: "PullRequest", reason: "author", minutes: 200),
            note("6", "gitpulse/gitpulse", "issues", 135, "Popover opens on the wrong screen with two displays",
                 type: "Issue", reason: "team_mention", minutes: 320),
            note("7", "gitpulse/homebrew-tap", "pulls", 12, "gitpulse 1.0",
                 type: "PullRequest", reason: "comment", minutes: 60 * 26),
            note("8", "gitpulse/website", "issues", 8, "Add dark mode screenshots",
                 type: "Issue", reason: "state_change", minutes: 60 * 50),
            note("9", "gitpulse/website", "", nil, "Path traversal in markdown-it",
                 type: "RepositoryVulnerabilityAlert", reason: "security_alert", minutes: 60 * 75),
        ]
    }

    private static func pr(_ id: String, _ repo: String, _ number: Int, _ title: String, author: String,
                           created: Double, updated: Double? = nil, draft: Bool = false,
                           decision: String? = nil, reviewers: [ReviewerStatus] = [],
                           plus: Int? = nil, minus: Int? = nil, ci: CIState? = nil) -> PullRequest {
        PullRequest(
            id: id, number: number, title: title,
            url: URL(string: "https://github.com/\(repo)/pull/\(number)")!,
            isDraft: draft, createdAt: ago(created), updatedAt: ago(updated ?? created),
            authorLogin: author, repo: repo, reviewDecision: decision, reviews: [], reviewers: reviewers,
            additions: plus, deletions: minus, ci: ci)
    }

    static var reviewRequests: [PullRequest] {
        [
            pr("r1", "gitpulse/gitpulse", 146, "Group the inbox by repository",
               author: "priya-r", created: 12, plus: 214, minus: 38),
            pr("r2", "gitpulse/gitpulse", 144, "Cache avatars on disk",
               author: "mkowalski", created: 52, plus: 188, minus: 24),
            pr("r3", "gitpulse/website", 9, "Landing page with a download button",
               author: "sam-okafor", created: 60 * 22, draft: true, plus: 1204, minus: 310),
            pr("r4", "gitpulse/gitpulse", 131, "Keyboard shortcuts for every tab",
               author: "jlee", created: 60 * 24 * 3 + 30, plus: 532, minus: 120),
        ]
    }

    static var myPRs: [PullRequest] {
        [
            pr("m1", "gitpulse/gitpulse", 142, "Add Liquid Glass tab bar", author: login,
               created: 60 * 30, updated: 4, decision: "APPROVED",
               reviewers: [.init(login: "sarah-chen", state: .approved), .init(login: "devon-w", state: .commented)],
               ci: .success),
            pr("m2", "gitpulse/gitpulse", 145, "Back off when GitHub rate-limits us", author: login,
               created: 60 * 5, updated: 40, decision: "REVIEW_REQUIRED",
               reviewers: [.init(login: "priya-r", state: .pending), .init(login: "tomasz-n", state: .pending)],
               ci: .pending),
            pr("m3", "gitpulse/gitpulse", 137, "Retry gh auth token when the keychain is locked", author: login,
               created: 60 * 28, updated: 200, decision: "CHANGES_REQUESTED",
               reviewers: [.init(login: "priya-r", state: .changesRequested), .init(login: "sarah-chen", state: .commented)],
               ci: .failure),
            pr("m4", "gitpulse/gitpulse", 147, "Spike: notarized builds in GitHub Actions", author: login,
               created: 60 * 50, draft: true),
        ]
    }

    /// The org avatar for the mock `gitpulse` org: the app mark, rendered to a temporary PNG.
    @MainActor static func orgAvatarURL() -> URL? {
        let r = ImageRenderer(content: AppMark(size: 64, shadow: false))
        r.scale = 2
        guard let cg = r.cgImage,
              let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("gitpulse-demo-org.png")
        do { try png.write(to: url) } catch { return nil }
        return url
    }
}

// MARK: - Showcase windows

/// Borderless window that can still become key, so controls draw in their active state.
private final class ShowcaseWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

enum Showcase {
    @MainActor private static var window: NSWindow?

    @MainActor
    static func open(store: AppStore) {
        let root: AnyView = Demo.banner
            ? AnyView(BannerView(height: Demo.social ? 640 : 520).environmentObject(store))
            : AnyView(PopoverShowcase().environmentObject(store))
        let host = NSHostingView(rootView: root)
        let size = host.fittingSize
        let w = ShowcaseWindow(contentRect: NSRect(origin: .zero, size: size),
                               styleMask: [.borderless], backing: .buffered, defer: false)
        w.contentView = host
        w.hasShadow = false
        if Demo.transparent {
            w.isOpaque = false
            w.backgroundColor = .clear
        }
        w.isReleasedWhenClosed = false
        w.center()
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        window = w
        print("WINDOW \(w.windowNumber)")
        fflush(stdout)
    }
}

/// Soft gradient "desktop" for screenshots, in the colours of the design mock-up.
struct Wallpaper: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        ZStack {
            LinearGradient(
                stops: dark
                    ? [.init(color: Color(hex: 0x071131), location: 0), .init(color: Color(hex: 0x10215A), location: 0.42),
                       .init(color: Color(hex: 0x1A3B95), location: 0.66), .init(color: Color(hex: 0x6A2913), location: 1)]
                    : [.init(color: Color(hex: 0xACD9FF), location: 0), .init(color: Color(hex: 0x5EA4F2), location: 0.38),
                       .init(color: Color(hex: 0x3F70DB), location: 0.62), .init(color: Color(hex: 0xF2A26B), location: 1)],
                startPoint: UnitPoint(x: 0.3, y: 0), endPoint: UnitPoint(x: 0.7, y: 1))
            Circle()
                .fill((dark ? Color(hex: 0x6EA0FF) : Color(hex: 0xFFF4D6)).opacity(dark ? 0.35 : 0.8))
                .frame(width: 420).blur(radius: 120).offset(x: -180, y: -220)
            Circle()
                .fill((dark ? Color(hex: 0xD66838) : Color(hex: 0xFFA86C)).opacity(0.55))
                .frame(width: 380).blur(radius: 130).offset(x: 220, y: 260)
        }
    }
}

/// The popover's own background: the popover material, blended with the wallpaper in the same window.
struct PopoverMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .popover
        v.blendingMode = .withinWindow
        v.state = .active
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct PopoverPanel: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        PopoverView()
            .background(PopoverMaterial())
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.28), radius: 30, y: 16)
            .shadow(color: .black.opacity(0.12), radius: 4, y: 1)
    }
}

/// Popover over the wallpaper with a strip of menu bar above it.
struct PopoverShowcase: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        VStack(spacing: 8) {
            MenuBarStrip(count: store.badgeCount)
            PopoverPanel()
        }
        .padding(.horizontal, 48)
        .padding(.top, 0)
        .padding(.bottom, 56)
        .background { if !Demo.transparent { Wallpaper() } }
    }
}

/// A few menu bar items, with GitPulse's bell highlighted as when the popover is open.
struct MenuBarStrip: View {
    let count: Int

    var body: some View {
        HStack(spacing: 18) {
            Spacer()
            HStack(spacing: 3) {
                Image(systemName: "bell.badge")
                Text("\(count)")
            }
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(Capsule().fill(Color.white.opacity(0.22)))
            Image(systemName: "wifi")
            Image(systemName: "battery.75percent")
            Image(systemName: "magnifyingglass")
            Text("Mon 9:41")
        }
        .font(.system(size: 13.5, weight: .semibold))
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
        .padding(.horizontal, 4)
        .frame(height: 34)
    }
}

/// README banner: the wordmark on the left, the popover on the right running off the bottom edge.
struct BannerView: View {
    var height: CGFloat = 520

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(hex: 0x1D46C9), Color(hex: 0x3A74E6), Color(hex: 0x6E8FE8), Color(hex: 0xF0A06C)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(Color(hex: 0x8EC5FF).opacity(0.55)).frame(width: 520).blur(radius: 140).offset(x: 900, y: -120)
            Circle().fill(Color(hex: 0xFFB27A).opacity(0.5)).frame(width: 420).blur(radius: 140).offset(x: 700, y: 380)
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(spacing: 18) {
                        AppMark(size: 84)
                        Text("GitPulse")
                            .font(.system(size: 64, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    Text("Your GitHub inbox, review requests\nand pull requests, in the menu bar.")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineSpacing(4)
                    HStack(spacing: 10) {
                        BannerPill(symbol: "tray", text: "Inbox")
                        BannerPill(symbol: "eye", text: "Reviews")
                        BannerPill(symbol: "arrow.triangle.pull", text: "My PRs")
                        BannerPill(symbol: "bell.badge", text: "Banners")
                    }
                    .padding(.top, 6)
                }
                .padding(.top, 118 + (height - 520) / 2)
                .padding(.leading, 84)
                Spacer(minLength: 0)
                PopoverPanel()
                    .padding(.top, 60)
                    .padding(.trailing, 90)
            }
            .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
        }
        .frame(width: 1280, height: height, alignment: .top)
        .clipped()
    }
}

struct BannerPill: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
            Text(text)
        }
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 15)
        .frame(height: 38)
        .background(Capsule().fill(Color.white.opacity(0.18)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
    }
}

/// App-icon-style mark: a bell with a badge on a blue squircle.
struct AppMark: View {
    var size: CGFloat = 84
    var shadow = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.235, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [Color(hex: 0x4FA3FF), Color(hex: 0x1F5BE0)],
                                      startPoint: .top, endPoint: .bottom))
            shape.fill(LinearGradient(colors: [.white.opacity(0.35), .clear],
                                      startPoint: .top, endPoint: .center))
            Image(systemName: "bell.fill")
                .font(.system(size: size * 0.5, weight: .semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.18), radius: size * 0.04, y: size * 0.02)
            Circle()
                .fill(Color(hex: 0xFF5A4F))
                .frame(width: size * 0.26, height: size * 0.26)
                .overlay(Circle().strokeBorder(.white, lineWidth: size * 0.03))
                .offset(x: size * 0.17, y: -size * 0.17)
        }
        .frame(width: size, height: size)
        .overlay(shape.strokeBorder(Color.white.opacity(0.4), lineWidth: 1))
        .shadow(color: Color(hex: 0x0A2A80).opacity(shadow ? 0.35 : 0), radius: size * 0.12, y: size * 0.06)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

#else

/// Release builds: demo mode is compiled out. These constants let the call sites fold away.
enum Demo {
    static let isOn = false
    static let showcase = false
    static let banner = false
    static let initialTab = PopoverTab.inbox
    static let startInSettings = false
    static let selectIndex: Int? = nil
}

#endif
